import 'package:aviokomopanija/models/booking.dart';
import 'package:aviokomopanija/models/city.dart';
import 'package:aviokomopanija/screens/booking_screens.dart';
import 'package:aviokomopanija/services/auth_service.dart';
import 'package:aviokomopanija/services/data_codec.dart';
import 'package:aviokomopanija/services/demo_flights.dart';
import 'package:aviokomopanija/services/notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_accounts.dart';

void main() {
  test('Peking iz Firestore kataloga ne blokira ostale rute', () {
    const peking = City(
      'Peking',
      'Kina',
      '',
      '',
      '',
      [],
      airport: 'Beijing Capital International Airport (PEK)',
      timezone: 'UTC+8 (Asia/Shanghai)',
    );
    final plan = DemoFlightPlan.forCatalog([
      cities.firstWhere((city) => city.name == 'Beč'),
      peking,
    ], {});
    expect(plan.pending, hasLength(30));
    expect(
      plan.pending.where(
        (f) => f.origin == 'Beograd (BEG)' && f.destination == 'Beč (VIE)',
      ),
      hasLength(5),
    );
    final toPeking = plan.pending.firstWhere(
      (f) => f.destination == 'Peking (PEK)',
    );
    expect(toPeking.demoArrival(DateTime(2026, 12, 29)), isNotNull);
  });

  test('Katalog pravi pet stabilnih šablona po usmerenoj ruti', () {
    final plan = DemoFlightPlan(cities, {});
    final generated = plan.pending;
    expect(plan.cityCount, 32);
    expect(plan.routeCount, 992);
    expect(generated, hasLength(4960));
    expect(generated.map((f) => f.key).toSet(), hasLength(generated.length));
    expect(generated.map((f) => f.number).toSet(), hasLength(generated.length));

    final routes = <(String, String), List<Flight>>{};
    for (final flight in generated) {
      expect(flight.origin, isNot(flight.destination));
      expect(flight.date, isNull);
      expect(flight.arrivalDate, isNull);
      expect(flight.hasSeat('1A'), isTrue);
      expect(flight.hasSeat('999A'), isFalse);
      (routes[(flight.origin, flight.destination)] ??= []).add(flight);
    }
    for (final route in routes.values) {
      expect(route.where((f) => f.direct), hasLength(3));
      expect(route.where((f) => !f.direct), hasLength(2));
      expect(route.map((f) => f.airline).toSet(), hasLength(5));
      expect(route.map((f) => f.departure).toSet(), hasLength(5));
    }

    final existing = generated.take(40).map((f) => f.key).toSet();
    final resumed = DemoFlightPlan(cities.reversed.toList(), existing);
    expect(
      resumed.pending.map((f) => f.key),
      generated.skip(40).map((f) => f.key),
    );
    expect(
      DemoFlightPlan(cities, generated.map((f) => f.key).toSet()).pending,
      isEmpty,
    );
  });

  test('Lokalni dolazak zavisi od datuma, uključujući noćni let', () {
    final route = DemoFlightPlan(cities, {}).pending.where(
      (f) => f.origin == 'Njujork (JFK)' && f.destination == 'London (LHR)',
    );
    final flight = flightFromData(firestoreFlight(route.last));
    final winter = DateTime(2027, 1, 14);
    final betweenDstChanges = DateTime(2027, 3, 18);
    expect(flight.demoArrival(winter)!.day, 15);
    expect(flight.demoArrival(betweenDstChanges)!.day, 19);
    expect(
      flight.demoArrival(winter)!.hour -
          flight.demoArrival(betweenDstChanges)!.hour,
      1,
    );
    expect(flight.arrivalLabel(winter), endsWith('(+1)'));
    final booking = Booking()
      ..date = winter
      ..flight = flight;
    addTearDown(booking.dispose);
    final reversed = DemoFlightPlan(cities, {}).pending.firstWhere(
      (f) => f.origin == flight.destination && f.destination == flight.origin,
    );
    expect(booking.canTakeReturn(reversed, winter), isFalse);
    expect(booking.canTakeReturn(reversed, DateTime(2027, 1, 16)), isTrue);
  });

  testWidgets('Pretraga i dnevna cena koriste generisane šablone', (
    tester,
  ) async {
    TestAccounts.install();
    final before = List<Flight>.of(flights);
    addTearDown(() {
      flights
        ..clear()
        ..addAll(before);
    });
    final generated =
        DemoFlightPlan(cities, {}).pending
            .where(
              (f) => f.origin == 'Pariz (CDG)' && f.destination == 'Rim (FCO)',
            )
            .toList()
          ..sort((a, b) => a.price.compareTo(b.price));
    flights.addAll(generated);
    final booking = Booking()
      ..origin = generated.first.origin
      ..destination = generated.first.destination;
    addTearDown(booking.dispose);
    expect(airports, contains(booking.origin));

    await tester.pumpWidget(MaterialApp(home: ResultsScreen(b: booking)));
    expect(find.text('5 dostupnih letova'), findsOneWidget);
    expect(find.text('od ${generated.first.price} €'), findsWidgets);
    await tester.ensureVisible(find.text('Bez presedanja'));
    await tester.tap(find.text('Bez presedanja'));
    await tester.pumpAndSettle();
    expect(find.text('3 dostupnih letova'), findsOneWidget);
  });

  test('Generisani letovi rezervišu sedišta po datumu i smeru', () async {
    TestAccounts.install();
    final service = NotificationService.instance;
    final data = service.exportData();
    final before = List<Flight>.of(flights);
    addTearDown(() async {
      flights
        ..clear()
        ..addAll(before);
      service.restoreData(data);
      await AuthService.logout();
    });
    expect(
      await AuthService.login('putnik@example.test', 'putnik1234'),
      isNull,
    );
    final generated = DemoFlightPlan(cities, {}).pending;
    final outbound = generated.first;
    final returning = generated.firstWhere(
      (f) =>
          f.origin == outbound.destination && f.destination == outbound.origin,
    );
    flights.addAll([outbound, returning]);
    for (final roundTrip in [false, true]) {
      final booking = Booking()
        ..flight = outbound
        ..origin = outbound.origin
        ..destination = outbound.destination
        ..roundTrip = roundTrip;
      addTearDown(booking.dispose);
      booking.seats[0] = roundTrip ? '1B' : '1A';
      if (roundTrip) {
        booking.returnDate = DateUtils.addDaysToDate(booking.date, 2);
        booking.returnFlight = returning;
        booking.returnSeats[0] = '1A';
      }
      expect(await service.completeBooking(booking), isNull);
      expect(
        service.availableSeats(outbound, booking.date),
        outbound.capacity - (roundTrip ? 2 : 1),
      );
      if (roundTrip) {
        expect(
          service.availableSeats(returning, booking.returnDate!),
          returning.capacity - 1,
        );
      }
    }
  });
}
