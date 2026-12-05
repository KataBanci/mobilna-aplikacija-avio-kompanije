import 'dart:async';

import 'firebase_connection.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/booking.dart';
import '../models/city.dart';
import 'auth_service.dart';
import 'catalog_service.dart';
import 'data_codec.dart';
import 'firebase_reservations.dart';

typedef SavedFlight = ({Flight flight, DateTime date});
typedef _FlightKey = ({String id, DateTime date});

class SessionLists {
  static final instance = SessionLists();

  final _recentByUser = <String?, List<String>>{};
  final _favoritesByUser = <String?, Map<_FlightKey, SavedFlight>>{};

  FirebaseFirestore? _db;
  final _streams = <StreamSubscription<dynamic>>[];
  int _generation = 0;
  String? get _user =>
      _db == null ? (AuthService.currentUser?['email']) : AuthService.uid;
  CollectionReference<Map<String, dynamic>> get _private =>
      _db!.collection('users').doc(_user!).collection('private');
  CollectionReference<Map<String, dynamic>> get _favorites =>
      _db!.collection('users').doc(_user!).collection('favorites');

  void initialize() => _db = FirebaseConnection.firestore;

  Future<void> session() async {
    final generation = ++_generation;
    _recentByUser.removeWhere((uid, _) => uid != null);
    _favoritesByUser.removeWhere((uid, _) => uid != null);
    final streams = _streams.toList();
    _streams.clear();
    await Future.wait(streams.map((s) => s.cancel()));
    final uid = _user;
    if (uid == null || generation != _generation) return;
    _streams.add(
      _private.doc('recent').snapshots().listen((doc) {
        if (generation != _generation) return;
        _recentByUser[uid] = List<String>.from(doc.data()?['items'] ?? []);
        CatalogService.instance.changed();
      }, onError: (Object _) {}),
    );
    _streams.add(
      _favorites.orderBy('createdAt').snapshots().listen((snapshot) {
        if (generation != _generation) return;
        _favoritesByUser[uid] = {
          for (final doc in snapshot.docs)
            _key(
              flightFromData(doc.data()['flight']),
              readDate(doc.data()['date'])!,
            ): (
              flight: flightFromData(doc.data()['flight']),
              date: readDate(doc.data()['date'])!,
            ),
        };
        CatalogService.instance.changed();
      }, onError: (Object _) {}),
    );
  }

  List<City> get recentDestinations {
    final catalog = {for (final city in cities) city.key: city};
    return (_recentByUser[_user] ?? const <String>[])
        .map((key) => catalog[key])
        .nonNulls
        .toList();
  }

  Future<void> recordDestination(City city) async {
    if (_db != null && _user != null) {
      final ref = _private.doc('recent');
      await _db!.runTransaction((tx) async {
        final old = List<String>.from(
          (await tx.get(ref)).data()?['items'] ?? [],
        );
        tx.set(ref, {
          'items': [
            city.key,
            ...old.where((id) => id != city.key),
          ].take(5).toList(),
        });
      });
      return;
    }
    final recent = _recentByUser.putIfAbsent(_user, () => []);
    recent.remove(city.key);
    recent.insert(0, city.key);
    if (recent.length > 5) recent.removeLast();
  }

  List<SavedFlight> get favoriteFlights =>
      (_favoritesByUser[_user]?.values.toList() ?? <SavedFlight>[]).reversed
          .toList();

  bool isFavorite(Flight flight, DateTime date) =>
      _favoritesByUser[_user]?.containsKey(_key(flight, date)) ?? false;

  Future<void> toggleFavorite(Flight flight, DateTime date) async {
    if (_db != null && _user != null) {
      final ref = _favorites.doc(FirebaseReservations.instanceId(flight, date));
      await _db!.runTransaction((tx) async {
        if ((await tx.get(ref)).exists) {
          tx.delete(ref);
        } else {
          tx.set(ref, {
            'flight': firestoreFlight(flight),
            'date': writeDay(date),
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      });
      return;
    }
    final favorites = _favoritesByUser.putIfAbsent(_user, () => {});
    final key = _key(flight, date);
    if (favorites.remove(key) == null) {
      favorites[key] = (flight: flight, date: key.date);
    }
  }

  Future<void> removeFavorite(SavedFlight saved) async {
    if (_db != null && _user != null) {
      await _favorites
          .doc(FirebaseReservations.instanceId(saved.flight, saved.date))
          .delete();
      return;
    }
    _favoritesByUser[_user]?.remove(_key(saved.flight, saved.date));
  }

  _FlightKey _key(Flight flight, DateTime date) =>
      (id: flight.key, date: DateTime(date.year, date.month, date.day));
}
