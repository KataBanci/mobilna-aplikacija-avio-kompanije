import 'test_accounts.dart';

import 'package:aviokomopanija/models/booking.dart';
import 'package:aviokomopanija/screens/booking_screens.dart';
import 'package:aviokomopanija/services/auth_service.dart';
import 'package:aviokomopanija/services/notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(TestAccounts.install);
  final service = NotificationService.instance;
  late List<Flight> originalFlights;
  late Map<String, dynamic> originalBookings;

  setUp(() async {
    originalFlights = List.of(flights);
    originalBookings = service.exportData();
    expect(
      await AuthService.login('putnik@example.test', 'putnik1234'),
      isNull,
    );
  });

  tearDown(() {
    flights
      ..clear()
      ..addAll(originalFlights);
    service.restoreData(originalBookings);
    AuthService.logout();
  });

  testWidgets('Povratak traži obrnutu rutu na izabrani datum', (t) async {
    final b = Booking()..roundTrip = true;
    addTearDown(b.dispose);
    final returnDate = DateUtils.addDaysToDate(b.date, 5);
    b.returnDate = returnDate;
    final nextDay = DateUtils.addDaysToDate(returnDate, 1);
    flights
      ..removeWhere((f) => f.origin == b.destination)
      ..add(
        Flight(
          'Ryanair',
          '19:00',
          '20:50',
          '1 č 50 min',
          'FR TEST',
          120,
          true,
          origin: b.destination,
          destination: b.origin,
          date: nextDay,
        ),
      );
    await t.pumpWidget(MaterialApp(home: ResultsScreen(b: b)));
    await t.ensureVisible(find.text('Air Serbia').last);
    await t.tap(find.text('Air Serbia').last);
    await t.pumpAndSettle();

    expect(find.text('Rim → Beograd'), findsOneWidget);
    expect(find.text('0 dostupnih letova'), findsOneWidget);
    expect(find.text('Promeni datum povratka'), findsOneWidget);
    await t.tap(find.text('${nextDay.day}.${nextDay.month}.'));
    await t.pumpAndSettle();
    expect(b.returnDate, nextDay);
    expect(find.text('1 dostupnih letova'), findsOneWidget);
    await t.ensureVisible(find.text('Ryanair').last);
    await t.tap(find.text('Ryanair').last);
    await t.pumpAndSettle();

    expect(b.returnFlight?.number, 'FR TEST');
    expect(find.text('Ekonomska'), findsOneWidget);
    expect(find.text('Biznis'), findsOneWidget);
    expect(find.text('Prva klasa'), findsOneWidget);
    expect(find.text('209 €'), findsOneWidget);
  });

  testWidgets('Zauzeto povratno sedište može da se zameni pre potvrde', (
    t,
  ) async {
    final returning = demoReturnFlights.first;
    final b = Booking()..roundTrip = true;
    addTearDown(b.dispose);
    b
      ..returnDate = DateUtils.addDaysToDate(b.date, 5)
      ..returnFlight = returning
      ..fare = 1;
    b.passengers.add({'first': 'Ana', 'last': 'Petrović'});
    b.seats[0] = '1A';
    b.returnSeats[0] = '1A';
    b.extras.add(0);

    final other = Booking()
      ..flight = returning
      ..origin = returning.origin
      ..destination = returning.destination
      ..date = b.returnDate!;
    addTearDown(other.dispose);
    other.seats[0] = '1A';
    expect(await service.completeBooking(other), isNull);
    final before = service.bookings.length;
    await t.pumpWidget(MaterialApp(home: PaymentScreen(b: b)));
    await t.ensureVisible(find.text('PayPal'));
    await t.tap(find.text('PayPal'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byType(CheckboxListTile));
    await t.tap(find.byType(CheckboxListTile));
    await t.pumpAndSettle();
    await t.tap(find.text('Plati · ${b.total} €'));
    await t.pumpAndSettle();

    expect(
      find.textContaining('Povratni let: izabrano sedište'),
      findsOneWidget,
    );
    expect(service.bookings.length, before);
    expect(b.reference, isNull);
    await t.tap(find.text('Ponovo izaberi sedišta'));
    await t.pumpAndSettle();
    expect(find.text('Sedišta za povratni let'), findsOneWidget);
    await t.ensureVisible(find.text('2A'));
    await t.tap(find.text('2A'));
    await t.tap(find.text('Nastavi'));
    await t.pumpAndSettle();

    expect(b.seats[0], '1A');
    expect(b.returnSeats[0], '2A');
    expect(b.total, 298);
    await t.tap(find.text('Plati · 298 €'));
    await t.pumpAndSettle();
    expect(find.byType(ConfirmationScreen), findsOneWidget);
    expect(find.textContaining('Polazak 1A · Povratak 2A'), findsOneWidget);
    expect(service.bookings.length, before + 1);

    service.restoreData(service.exportData());
    final restored = service.myBookings.singleWhere(
      (item) => item.reference == b.reference,
    );
    expect(restored.flight.number, b.flight.number);
    expect(restored.returnFlight?.number, returning.number);
    expect(restored.returnDate, b.returnDate);
    expect(restored.returnSeats, {0: '2A'});
    expect(restored.total, 298);
    expect(
      service.availableSeats(returning, b.returnDate!),
      returning.capacity - 2,
    );
  });
}
