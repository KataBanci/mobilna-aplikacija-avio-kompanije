import 'dart:async';

import 'firebase_connection.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/booking.dart';
import '../models/city.dart';
import 'auth_service.dart';
import 'catalog_service.dart';
import 'data_codec.dart';
import 'demo_flights.dart';

class FirebaseCatalog {
  FirebaseCatalog(this.catalog);
  final CatalogService catalog;
  final db = FirebaseConnection.firestore;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  bool _started = false;
  bool get hasPublicData =>
      _started && (flights.isNotEmpty || cities.isNotEmpty);
  Map<String, dynamic> _cityDocument(City city, String id) => {
    ...cityData(city),
    'id': id,
  };

  Future<void> start() async {
    if (!_started) {
      flights.clear();
      cities.clear();
      _started = true;
    }
    for (final sub in _subscriptions) {
      await sub.cancel();
    }
    _subscriptions.clear();
    await Future.wait([
      _watch('flights', (docs) {
        flights
          ..clear()
          ..addAll(docs.map((doc) => flightFromData(doc.data())));
      }),
      _watch('cities', (docs) {
        cities
          ..clear()
          ..addAll(docs.map((doc) => cityFromData(doc.data())));
      }),
      _watch('reviews', (docs) {
        final names = {for (final city in cities) city.key: city.name};
        catalog.reviews
          ..clear()
          ..addAll(
            docs.map((doc) {
              final data = doc.data();
              return CityReview(
                names[data['cityId']] ?? data['cityId'],
                data['userId'],
                data['name'],
                data['stars'],
                data['comment'],
                id: doc.id,
                cityId: data['cityId'],
              );
            }),
          );
      }),
    ]);
  }

  Future<void> _watch(
    String collection,
    void Function(List<QueryDocumentSnapshot<Map<String, dynamic>>>) apply,
  ) async {
    final ready = Completer<void>();
    _subscriptions.add(
      db
          .collection(collection)
          .snapshots(includeMetadataChanges: true)
          .listen(
            (snapshot) {
              if (snapshot.metadata.isFromCache && snapshot.docs.isEmpty) {
                return;
              }
              try {
                apply(snapshot.docs);
                catalog.changed();
                if (!ready.isCompleted) ready.complete();
              } catch (e, stack) {
                if (!ready.isCompleted) ready.completeError(e, stack);
              }
            },
            onError: (Object error, StackTrace stack) {
              if (!ready.isCompleted) ready.completeError(error, stack);
            },
          ),
    );
    await ready.future.timeout(const Duration(seconds: 20));
  }

  Future<void> saveFlight(Flight flight, Flight? previous) async {
    final ref = db.collection('flights').doc(previous?.key ?? flight.key);
    final updated = firestoreFlight(flight, id: ref.id);
    await db.runTransaction((tx) async {
      final snapshot = await tx.get(ref);
      if (previous == null && snapshot.exists) {
        throw StateError('Broj leta već postoji.');
      }
      if (previous != null) {
        if (mapEquals(snapshot.data(), updated)) return;
        if (!mapEquals(
          snapshot.data(),
          firestoreFlight(previous, id: ref.id),
        )) {
          throw StateError('Let je u međuvremenu izmenjen.');
        }
      }
      tx.set(ref, updated);
    });
  }

  Future<void> saveCity(City city, City? previous) async {
    final ref = db
        .collection('cities')
        .doc(previous?.key ?? Uri.encodeComponent(city.name.toLowerCase()));
    await db.runTransaction((tx) async {
      if ((await tx.get(ref)).exists && previous == null) {
        throw StateError('Grad sa ovim nazivom već postoji.');
      }
      tx.set(ref, _cityDocument(city, ref.id));
    });
  }

  Future<void> deleteCity(City city) async {
    final reviews = await db
        .collection('reviews')
        .where('cityId', isEqualTo: city.key)
        .get();
    final batch = db.batch();
    for (final review in reviews.docs) {
      batch.delete(review.reference);
    }
    batch.delete(db.collection('cities').doc(city.key));
    await batch.commit();
  }

  Future<void> saveReview(City city, int stars, String comment) async {
    final uid = AuthService.uid;
    if (uid == null) {
      throw StateError('Prijavite se da biste ocenili destinaciju.');
    }
    final ref = db.collection('reviews').doc('${city.key}~$uid');
    await db.runTransaction((tx) async {
      final existing = await tx.get(ref);
      tx.set(ref, {
        'cityId': city.key,
        'userId': uid,
        'name': AuthService.currentUser!['name'],
        'stars': stars,
        'comment': comment.trim(),
        'createdAt':
            existing.data()?['createdAt'] ?? FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> deleteReview(CityReview review) =>
      db.collection('reviews').doc(review.id).delete();

  Future<void> seed(
    List<Flight> initialFlights,
    List<City> initialCities,
  ) async {
    _requireAdmin();
    final entries = {
      for (final f in initialFlights)
        db.collection('flights').doc(f.key): firestoreFlight(f),
      for (final c in initialCities)
        db.collection('cities').doc(Uri.encodeComponent(c.name.toLowerCase())):
            _cityDocument(c, Uri.encodeComponent(c.name.toLowerCase())),
    };
    await db.runTransaction((tx) async {
      final missing = <DocumentReference<Map<String, dynamic>>>[];
      for (final ref in entries.keys) {
        if (!(await tx.get(ref)).exists) missing.add(ref);
      }
      for (final ref in missing) {
        tx.set(ref, entries[ref]!);
      }
    });
  }

  Future<DemoFlightPlan> previewDemoFlights() async {
    _requireAdmin();
    final snapshots = await Future.wait([
      db.collection('cities').get(const GetOptions(source: Source.server)),
      db.collection('flights').get(const GetOptions(source: Source.server)),
    ]);
    return DemoFlightPlan.forCatalog(
      snapshots[0].docs.map((doc) => cityFromData(doc.data())).toList(),
      snapshots[1].docs.map((doc) => doc.id).toSet(),
    );
  }

  Future<void> seedDemoFlights(
    DemoFlightPlan plan,
    void Function(int inserted, int skipped, int failed, String? error)
    progress,
  ) async {
    _requireAdmin();
    final pending = plan.pending;
    var inserted = 0;
    var skipped = 0;
    // Keep transactions small and leave daily write capacity for normal use.
    // A fresh preview on a later run includes only work still missing.
    const packSize = 40;
    final limit = pending.length.clamp(0, DemoFlightPlan.maxWritesPerRun);
    for (var start = 0; start < limit; start += packSize) {
      final pack = pending.sublist(start, (start + packSize).clamp(0, limit));
      try {
        _requireAdmin();
        final written = await db.runTransaction((tx) async {
          final missing = <Flight>[];
          for (final flight in pack) {
            final doc = db.collection('flights').doc(flight.key);
            if (!(await tx.get(doc)).exists) missing.add(flight);
          }
          for (final flight in missing) {
            tx.set(
              db.collection('flights').doc(flight.key),
              firestoreFlight(flight),
            );
          }
          return missing.length;
        });
        inserted += written;
        skipped += pack.length - written;
        progress(inserted, skipped, 0, null);
      } catch (error) {
        final message = switch (error) {
          StateError() => error.message,
          FirebaseException(code: 'resource-exhausted') => 'Dostignuto je ograničenje Firestore-a. Nastavite kada se kvota obnovi.',
          _ => AuthService.errorMessage(error),
        };
        progress(inserted, skipped, pack.length, message);
        return;
      }
    }
  }

  void _requireAdmin() {
    if (!AuthService.isAdmin) {
      throw StateError('Potrebna je administratorska uloga.');
    }
  }
}
