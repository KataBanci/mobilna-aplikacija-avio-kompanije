import 'test_accounts.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aviokomopanija/main.dart';
import 'package:aviokomopanija/models/booking.dart';
import 'package:aviokomopanija/screens/booking_screens.dart';
import 'package:aviokomopanija/services/auth_service.dart';

void main() {
  setUp(TestAccounts.install);
  setUp(AuthService.logout);
  tearDown(AuthService.logout);
  testWidgets('Filteri ažuriraju svih pet datuma i listu letova', (t) async {
    final b = Booking();
    addTearDown(b.dispose);
    await t.pumpWidget(MaterialApp(home: ResultsScreen(b: b)));

    expect(find.text('od 89 €'), findsNWidgets(5));

    await t.tap(find.byType(DropdownButtonFormField<String>));
    await t.pumpAndSettle();
    await t.tap(find.text('Lufthansa').last);
    await t.pumpAndSettle();
    expect(find.text('od 179 €'), findsNWidgets(5));
    expect(find.text('1 dostupnih letova'), findsOneWidget);

    for (final filter in ['Bez presedanja', 'Do 110 €']) {
      await t.tap(find.text(filter));
      await t.pumpAndSettle();
      expect(find.text('Nema letova'), findsNWidgets(5));
      expect(find.text('0 dostupnih letova'), findsOneWidget);

      await t.tap(find.text(filter));
      await t.pumpAndSettle();
      expect(find.text('od 179 €'), findsNWidgets(5));
    }

    await t.tap(find.text('Poništi'));
    await t.pumpAndSettle();
    expect(find.text('od 89 €'), findsNWidgets(5));
    expect(find.text('4 dostupnih letova'), findsOneWidget);
  });

  test('Ukupna cena prati putnike, tarifu, sedišta i dodatke', () async {
    final b = Booking();
    expect(b.total, 89);
    b.adults = 2;
    b.fare = 1;
    b.extras.addAll([0, 2]);
    b.seats.addAll({0: '1A', 1: '4D'});
    expect(b.total, 329);
    b.roundTrip = true;
    expect(b.total, 567);
    b.extras.remove(0);
    expect(b.total, 509);
    b.dispose();
  });
  testWidgets('Pretraga, izbor leta i provera obaveznih podataka', (t) async {
    t.view.physicalSize = const Size(393, 852);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(const MyApp());
    await t.ensureVisible(find.text('Nastavi kao gost'));
    await t.tap(find.text('Nastavi kao gost'));
    await t.pumpAndSettle();
    expect(find.text('Popularne destinacije'), findsOneWidget);
    expect(find.text('Polazište'), findsNothing);
    await t.tap(find.text('Pronađi avionsku kartu'));
    await t.pumpAndSettle();
    expect(find.text('Popularne destinacije'), findsNothing);
    expect(find.text('Pronađite svoj let'), findsOneWidget);
    await t.ensureVisible(find.text('Pretraži letove'));
    await t.tap(find.text('Pretraži letove'));
    await t.pumpAndSettle();
    expect(find.text('Beograd → Rim'), findsOneWidget);
    await t.ensureVisible(find.text('Air Serbia'));
    await t.tap(find.text('Air Serbia'));
    await t.pumpAndSettle();
    expect(find.byType(DetailsScreen), findsOneWidget);
    expect(find.text('Prijavi se za nastavak'), findsOneWidget);
    await t.tap(find.byTooltip('Nazad'));
    await t.pumpAndSettle();
    expect(
      await AuthService.login('putnik@example.test', 'putnik1234'),
      isNull,
    );
    await t.tap(find.text('Air Serbia'));
    await t.pumpAndSettle();
    await t.tap(find.text('Nastavi'));
    await t.pumpAndSettle();
    await t.tap(find.text('Nastavi na izbor sedišta'));
    await t.pumpAndSettle();
    expect(find.text('Unesite ime.'), findsOneWidget);
    expect(find.byType(PassengerScreen), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('Sedište se ne deli između putnika, dodaci menjaju cenu', (
    t,
  ) async {
    expect(
      await AuthService.login('putnik@example.test', 'putnik1234'),
      isNull,
    );
    final b = Booking()..adults = 2;
    b.passengers.addAll([
      {'first': 'Marko', 'last': 'Petrović'},
      {'first': 'Ana', 'last': 'Petrović'},
    ]);
    await t.pumpWidget(MaterialApp(home: SeatsScreen(b: b)));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('4D'), 100);
    await t.tap(find.text('4D'));
    await t.pumpAndSettle();
    expect(b.seats[0], '4D');
    await t.tap(find.text('Nastavi'));
    await t.pumpAndSettle();
    expect(find.text('Izaberite sedište za svakog putnika.'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    b.seats[1] = '4E';
    await t.tap(find.text('Nastavi'));
    await t.pumpAndSettle();
    expect(find.byType(ExtrasScreen), findsOneWidget);
    await t.tap(find.byTooltip('Dodaj').first);
    await t.pumpAndSettle();
    expect(b.total, 236);
    await t.tap(find.byTooltip('Ukloni'));
    await t.pumpAndSettle();
    expect(b.total, 178);
    expect(t.takeException(), isNull);
  });
}
