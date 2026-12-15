import 'payment_service.dart';
import 'dart:async';

import 'firebase_connection.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/booking.dart';
import 'auth_service.dart';
import 'data_codec.dart';
import 'notification_service.dart';

typedef Json = Map<String, dynamic>;

class FirebaseReservations {
  FirebaseReservations(this.service);
  final NotificationService service;
  final db = FirebaseConnection.firestore;
  CollectionReference<Json> get _reservations => db.collection('reservations');
  CollectionReference<Json> get _instances => db.collection('flightInstances');
  CollectionReference<Json> get _notifications =>
      db.collection('notifications');
  final _occupied = <String, Set<String>>{};
  final _private = <StreamSubscription<dynamic>>[];
  StreamSubscription<QuerySnapshot<Json>>? _occupancy;
  Timer? _privateTimeout;
  int _generation = 0;

  static String dayKey(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
  static String instanceId(Flight flight, DateTime day) =>
      '${flight.key}~${dayKey(day)}';

  Set<String> occupied(Flight flight, DateTime day) =>
      _occupied[instanceId(flight, day)] ?? const {};

  void start() {
    _occupancy ??= _instances.snapshots().listen((snapshot) {
      _occupied
        ..clear()
        ..addEntries(
          snapshot.docs.map(
            (doc) => MapEntry(doc.id, Set<String>.from(doc.data()['seats'])),
          ),
        );
      service.changed();
    }, onError: (Object _) {});
  }

  Future<void> session() async {
    final generation = ++_generation;
    _privateTimeout?.cancel();
    final old = _private.toList();
    _private.clear();
    service.privateDataStatus(loading: AuthService.uid != null);
    service.replaceBookings([]);
    service.replaceNotifications([]);
    await Future.wait(old.map((sub) => sub.cancel()));
    final uid = AuthService.uid;
    if (uid == null || generation != _generation) return;
    final admin = AuthService.isAdmin;
    final reservations = admin
        ? _reservations
        : _reservations.where('userId', isEqualTo: uid);
    final notifications = admin
        ? _notifications
        : _notifications.where('userId', isEqualTo: uid);
    final loaded = <String>{};

    void failed(Object error) {
      if (generation != _generation) return;
      _privateTimeout?.cancel();
      service.privateDataStatus(
        loading: false,
        error: AuthService.errorMessage(error),
      );
    }

    void received(String collection, QuerySnapshot<Json> snapshot) {
      if (snapshot.metadata.isFromCache && snapshot.docs.isEmpty) return;
      loaded.add(collection);
      if (loaded.length == 2) {
        _privateTimeout?.cancel();
        service.privateDataStatus(loading: false);
      }
    }

    _privateTimeout = Timer(const Duration(seconds: 20), () {
      if (generation != _generation) return;
      service.privateDataStatus(
        loading: false,
        error: 'Podaci nisu učitani. Proverite internet vezu.',
      );
    });
    _private.add(
      reservations.snapshots(includeMetadataChanges: true).listen((snapshot) {
        if (generation != _generation) return;
        service.replaceBookings(
          snapshot.docs.map((doc) {
            final data = doc.data();
            return (
              data['userId'] as String,
              bookingFromData(data)..reference = doc.id,
            );
          }),
        );
        received('reservations', snapshot);
      }, onError: failed),
    );
    _private.add(
      notifications.snapshots(includeMetadataChanges: true).listen((snapshot) {
        if (generation != _generation) return;
        service.replaceNotifications(
          snapshot.docs.map((doc) {
            final data = doc.data();
            return AppNotification(
              data['userId'],
              data['title'],
              data['body'],
              id: doc.id,
              reference: data['reference'],
              createdAt: readDate(data['createdAt']),
            )..isRead = data['isRead'];
          }),
        );
        received('notifications', snapshot);
      }, onError: failed),
    );
  }

  Future<String?> complete(Booking booking) => PaymentService.pay(booking);

  Json _notice(
    String uid,
    String title,
    String body,
    String type, {
    String? reference,
    String? flightId,
  }) => {
    'userId': uid,
    'title': title,
    'body': body,
    'type': type,
    'reference': reference,
    'flightId': flightId,
    'createdAt': FieldValue.serverTimestamp(),
    'isRead': false,
  };

  Future<void> setStatus(
    Booking booking,
    String status, {
    String? cancelledFlightId,
  }) async {
    final ref = _reservations.doc(booking.reference);
    await db.runTransaction((tx) async {
      final doc = await tx.get(ref);
      final data = doc.data()!;
      if (data['status'] == status) return;
      if (data['status'] == 'Otkazana' ||
          !['Potvrđena', 'Otkazana'].contains(status)) {
        throw StateError('Promena statusa nije dozvoljena.');
      }
      if (status == 'Otkazana') {
        final current = bookingFromData(data);
        if (!service.canCancelBooking(current)) {
          throw StateError('Putovanje više ne može da se otkaže.');
        }
        final locks = [
          await tx.get(_instances.doc(data['outboundInstance'])),
          if (data['returnInstance'] != null)
            await tx.get(_instances.doc(data['returnInstance'])),
        ];
        for (var i = 0; i < locks.length; i++) {
          final lock = locks[i];
          final seats = Set<String>.from(lock.data()!['seats']);
          seats.removeAll(
            List<String>.from(data[i == 0 ? 'outboundSeats' : 'inboundSeats']),
          );
          tx.update(lock.reference, {
            'seats': seats.toList(),
            'lastReservation': ref.id,
          });
        }
      }
      tx.update(ref, {
        'status': status,
        if (cancelledFlightId != null) 'flightStatus': 'Let je otkazan.',
        'history': FieldValue.arrayUnion([
          '${DateTime.now().toIso8601String()} · Rezervacija: $status',
        ]),
      });
      tx.set(
        _notifications.doc('status-$status-${ref.id}'),
        _notice(
          data['userId'],
          cancelledFlightId == null ? 'Rezervacija: $status' : 'Let je otkazan',
          '${booking.reference} · ${booking.route}',
          cancelledFlightId == null ? 'status' : 'flight',
          reference: ref.id,
          flightId: cancelledFlightId,
        ),
      );
    });
  }

  Future<void> updateFlight(Flight previous, Flight next) async {
    final changed =
        previous.departure != next.departure ||
        previous.arrival != next.arrival ||
        previous.status != next.status ||
        (previous.date == null
            ? next.date != null
            : next.date == null ||
                  !service.sameDay(previous.date!, next.date!)) ||
        previous.origin != next.origin ||
        previous.destination != next.destination;
    if (!changed) return;
    final matches = await Future.wait([
      for (final field in ['flight.id', 'returnFlight.id'])
        _reservations
            .where(field, isEqualTo: previous.key)
            .get(const GetOptions(source: Source.server)),
    ]);
    final reservations = {
      for (final result in matches)
        for (final doc in result.docs) doc.id: doc,
    };
    for (final entry in reservations.values) {
      final booking = bookingFromData(entry.data());
      if (booking.status == 'Otkazana') continue;
      if (next.status == 'Otkazan' && service.canCancelBooking(booking)) {
        await setStatus(booking, 'Otkazana', cancelledFlightId: previous.key);
        continue;
      }
      final status = next.status == 'Otkazan'
          ? 'Let je otkazan.'
          : '${next.status} · ${next.departure}–${next.arrival}';
      await db.runTransaction((tx) async {
        final record = (await tx.get(entry.reference)).data();
        if (record == null ||
            record['status'] == 'Otkazana' ||
            record['flightStatus'] == status) {
          return;
        }
        tx.update(entry.reference, {
          'flightStatus': status,
          'history': FieldValue.arrayUnion([status]),
        });
        tx.set(
          _notifications.doc(),
          _notice(
            record['userId'],
            next.status == 'Otkazan'
                ? 'Let je otkazan'
                : 'Promena podataka leta',
            '${booking.route} · $status',
            'flight',
            reference: booking.reference,
            flightId: previous.key,
          ),
        );
      });
    }
  }

  Future<void> markRead(Iterable<AppNotification> notifications) async {
    final unread = notifications
        .where((n) => !n.isRead && n.id != null)
        .toList();
    for (var offset = 0; offset < unread.length; offset += 400) {
      final batch = db.batch();
      for (final n in unread.skip(offset).take(400)) {
        batch.update(_notifications.doc(n.id), {'isRead': true});
      }
      await batch.commit();
    }
  }

  Future<void> reminders() async {
    final uid = AuthService.uid;
    if (uid == null) return;
    final tomorrow = dayKey(
      DateTime.now().toUtc().add(const Duration(days: 1)),
    );
    for (final booking in service.myBookings) {
      if (booking.status == 'Otkazana' || dayKey(booking.date) != tomorrow) {
        continue;
      }
      final ref = _notifications.doc('reminder-${booking.reference}');
      await db.runTransaction((tx) async {
        if ((await tx.get(ref)).exists) return;
        tx.set(
          ref,
          _notice(
            uid,
            'Podsetnik za putovanje',
            'Vaš let ${booking.route} je sutra.',
            'reminder',
            reference: booking.reference,
          ),
        );
      });
    }
  }

  Future<int> send(
    String title,
    String body,
    String? number,
    String? departure,
    bool cancelled,
    String? recipientEmail,
  ) async {
    if (!AuthService.isAdmin) return 0;
    final notices = <Json>[];
    if (number == null) {
      for (final user in AuthService.users.where(
        (u) =>
            u['role'] == 'user' &&
            u['status'] == 'Aktivan' &&
            (recipientEmail == null || u['email'] == recipientEmail),
      )) {
        notices.add(_notice(user['uid']!, title, body, 'admin'));
      }
    } else {
      for (final entry in service.bookings) {
        final booking = entry.$2;
        final flight = booking.segments
            .where((s) => s.flight.number == number)
            .firstOrNull
            ?.flight;
        if (flight == null || booking.status == 'Otkazana') continue;
        if (cancelled && service.canCancelBooking(booking)) {
          await setStatus(booking, 'Otkazana');
        }
        if (departure != null || cancelled) {
          await _reservations.doc(booking.reference).update({
            'flightStatus': cancelled
                ? 'Let je otkazan.'
                : 'Novo vreme polaska: $departure',
          });
        }
        notices.add(
          _notice(
            entry.$1,
            title,
            body,
            'admin',
            reference: booking.reference,
            flightId: flight.key,
          ),
        );
      }
    }
    for (var offset = 0; offset < notices.length; offset += 400) {
      final batch = db.batch();
      for (final notice in notices.skip(offset).take(400)) {
        batch.set(_notifications.doc(), notice);
      }
      await batch.commit();
    }
    return notices.length;
  }
}
