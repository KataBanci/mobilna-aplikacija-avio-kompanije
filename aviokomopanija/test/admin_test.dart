import 'dart:async';

import 'test_accounts.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_selector/file_selector.dart';
import 'package:aviokomopanija/services/data_codec.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aviokomopanija/models/booking.dart';
import 'package:aviokomopanija/models/city.dart';
import 'package:aviokomopanija/services/auth_service.dart';
import 'package:aviokomopanija/services/catalog_service.dart';
import 'package:aviokomopanija/services/demo_flights.dart';
import 'package:aviokomopanija/services/firebase_catalog.dart';

import 'catalog_snapshot.dart';

import 'package:aviokomopanija/services/notification_service.dart';
import 'package:aviokomopanija/screens/admin/admin_screen.dart';
import 'package:aviokomopanija/screens/admin/management_screens.dart';
import 'package:aviokomopanija/screens/admin/send_notification_screen.dart';
import 'package:aviokomopanija/screens/booking_screens.dart';
import 'package:aviokomopanija/screens/cities_screen.dart';

Map<String, dynamic> snapshot() =>
    jsonDecode(jsonEncode(CatalogSnapshot.snapshot())) as Map<String, dynamic>;
void admin() => AuthService.login('admin@example.test', 'admin123');
void user() => AuthService.login('putnik@example.test', 'putnik1234');
Booking reserve(String reference, {DateTime? date, String seat = '4D'}) {
  final b = Booking()..reference = reference;
  if (date != null) b.date = date;
  b.seats[0] = seat;
  b.passengers.add({'first': 'Ana', 'last': 'Petrović'});
  NotificationService.instance.confirmBooking(b);
  return NotificationService.instance.myBookings.firstWhere(
    (b) => b.reference == reference,
  );
}

class _DemoCatalog extends Fake implements FirebaseCatalog {
  late final finish = Completer<void>();
  int previews = 0, writes = 0;
  bool empty = false;
  String? failure;

  @override
  Future<DemoFlightPlan> previewDemoFlights() async {
    previews++;
    final pair = cities.take(2).toList();
    final plan = DemoFlightPlan(pair, {});
    return empty
        ? DemoFlightPlan(pair, plan.pending.map((f) => f.key).toSet())
        : plan;
  }

  @override
  Future<void> seedDemoFlights(
    DemoFlightPlan plan,
    void Function(int, int, int, String?) progress,
  ) async {
    writes++;
    await finish.future;
    progress(
      failure == null ? plan.pending.length : 0,
      0,
      failure == null ? 0 : plan.pending.length,
      failure,
    );
  }
}

void main() {
  setUp(TestAccounts.install);
  late Map<String, dynamic> original;
  setUp(() {
    original = snapshot();
    AuthService.logout();
  });
  tearDown(() {
    CatalogSnapshot.restore(original);
    AuthService.logout();
  });

  group('Generisanje demonstracionih letova', () {
    const screen = MaterialApp(home: AdminFlightsScreen());
    final generate = find.widgetWithText(
      OutlinedButton,
      'Generiši demonstracione letove',
    );
    late _DemoCatalog catalog;
    setUp(() {
      final previous = CatalogService.instance.remote;
      addTearDown(() => CatalogService.instance.remote = previous);
      catalog = _DemoCatalog();
      CatalogService.instance.remote = catalog;
    });

    Future<void> confirm(WidgetTester tester) async {
      admin();
      await tester.pumpWidget(screen);
      await tester.tap(generate);
      await tester.pumpAndSettle();
      expect(catalog.previews, 0);
      await tester.tap(find.text('Potvrdi'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('Putnik nema pristup generatoru', (tester) async {
      user();
      await tester.pumpWidget(screen);
      expect(generate, findsNothing);
      expect(
        find.text('Pristup je dozvoljen samo administratoru.'),
        findsOneWidget,
      );
    });

    testWidgets('Odustajanje ne pokreće generator', (tester) async {
      admin();
      await tester.pumpWidget(screen);
      await tester.tap(generate);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Odustani'));
      await tester.pumpAndSettle();
      expect(catalog.previews, 0);
      expect(catalog.writes, 0);
    });

    testWidgets('Tokom upisa dugme je zaključano, zatim se vidi broj letova', (
      tester,
    ) async {
      await confirm(tester);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(tester.widget<OutlinedButton>(generate).onPressed, isNull);
      catalog.finish.complete();
      await tester.pumpAndSettle();
      expect(catalog.writes, 1);
      expect(find.text('Dodato letova: 10.'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(generate).onPressed, isNotNull);
    });

    testWidgets('Popunjen katalog ne pokreće novi upis', (tester) async {
      catalog.empty = true;
      await confirm(tester);
      await tester.pumpAndSettle();
      expect(catalog.writes, 0);
      expect(find.textContaining('već postoje'), findsOneWidget);
    });

    testWidgets('Greška upisa je vidljiva i dozvoljen je novi pokušaj', (
      tester,
    ) async {
      catalog.failure = 'Proverite internet vezu.';
      await confirm(tester);
      catalog.finish.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Proverite internet vezu.'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(generate).onPressed, isNotNull);
    });
  });

  testWidgets('Dodavanje i izmena destinacije bez aerodroma', (tester) async {
    admin();
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final home = tester.element(find.byType(Scaffold));
    final save = find.text('Sačuvaj destinaciju');
    Future<void> submit() async {
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
    }

    final bytes = await tester.runAsync(
      () => rootBundle.load('assets/images/Paris.jpg'),
    );
    adminOpen(
      home,
      CityEditor(
        picker: (_) async => [XFile.fromData(bytes!.buffer.asUint8List())],
      ),
    );
    await tester.pumpAndSettle();
    await submit();
    expect(find.text('Obavezno polje.').hitTestable(), findsWidgets);
    final pick = find.text('Izaberi glavnu fotografiju');
    await tester.ensureVisible(pick);
    await tester.runAsync(() async {
      await tester.tap(pick);
      for (
        var i = 0;
        i < 200 && find.text('Promeni glavnu fotografiju').evaluate().isEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('Promeni glavnu fotografiju'), findsOneWidget);
    final inputs = find.byType(TextFormField);
    for (final entry in {
      0: 'Test grad',
      1: 'Srbija',
      3: 'Kratak opis grada',
      4: 'Duži opis grada',
      5: 'Trg',
    }.entries) {
      await tester.enterText(inputs.at(entry.key), entry.value);
    }
    await submit();
    expect(find.byType(CityEditor), findsNothing);
    final city = cities.singleWhere((c) => c.name == 'Test grad');
    adminOpen(home, CityEditor(city: city));
    await tester.pumpAndSettle();
    expect(
      cityFromData(cityData(city)).file,
      startsWith('data:image/jpeg;base64,'),
    );
    await tester.enterText(inputs.at(3), 'Novi opis');
    await submit();
    expect(find.byType(CityEditor), findsNothing);
    expect(cities.singleWhere((c) => c.key == city.key).slogan, 'Novi opis');
  });

  test('Blokiranje sprečava prijavu; javni podaci ne sadrže lozinke', () async {
    admin();
    expect(AuthService.users.every((u) => !u.containsKey('password')), isTrue);
    AuthService.setBlocked('putnik@example.test', true);
    expect(
      await AuthService.login('putnik@example.test', 'putnik1234'),
      isNotNull,
    );
    expect(AuthService.currentUser, isNull);
    admin();
    AuthService.setBlocked('admin@example.test', true);
    expect(
      AuthService.users.firstWhere(
        (u) => u['email'] == 'admin@example.test',
      )['status'],
      'Aktivan',
    );
    AuthService.setBlocked('putnik@example.test', false);
    expect(
      await AuthService.login('putnik@example.test', 'putnik1234'),
      isNull,
    );
  });

  test('Slanje određenom korisniku, letu i svim korisnicima', () async {
    final service = NotificationService.instance;
    AuthService.register('Maja Petrović', 'maja@example.com', 'Test12345');
    user();
    reserve('TARGETED');
    admin();
    expect(
      await service.send(
        title: 'Lično',
        body: 'Za Maju',
        recipientEmail: 'maja@example.com',
      ),
      1,
    );
    expect(
      await service.send(
        title: 'Let',
        body: 'Za putnike',
        flightNumber: flights.first.number,
      ),
      1,
    );
    expect(await service.send(title: 'Svi', body: 'Ponuda'), 2);
    user();
    expect(service.items.any((n) => n.title == 'Lično'), isFalse);
    expect(
      service.items.any(
        (n) => n.title == 'Let' && n.booking?.reference == 'TARGETED',
      ),
      isTrue,
    );
    AuthService.login('maja@example.com', 'Test12345');
    expect(service.items.map((n) => n.title), containsAll(['Lično', 'Svi']));
    expect(service.items.any((n) => n.title == 'Let'), isFalse);
  });

  test('Promena leta obaveštava putnike i čuva kupljenu cenu; otkazivanje oslobađa sedišta', () async {
    final service = NotificationService.instance;
    user();
    final b = reserve('FLIGHT-CHANGE');
    final total = b.total;
    final old = flights.first;
    final candidate = Booking()
      ..date = b.date
      ..seats[0] = '4D';
    expect(service.occupiedSeats(candidate), contains('4D'));
    expect(service.validateBooking(candidate), contains('zauzeto'));
    admin();
    final changed = Flight(
      old.airline,
      '09:10',
      '11:05',
      old.duration,
      old.number,
      120,
      true,
      status: 'Odložen',
    );
    CatalogService.instance.saveFlight(changed, previous: old);
    expect(b.flight.departure, '09:10');
    expect(b.total, total);
    user();
    expect(service.items.first.title, 'Promena podataka leta');
    expect(service.items.first.booking, same(b));
    admin();
    CatalogService.instance.saveFlight(
      copyFlight(changed, status: 'Otkazan'),
      previous: changed,
    );
    expect(b.status, 'Otkazana');
    expect(service.occupiedSeats(candidate), isEmpty);
    user();
    expect(service.items.first.title, 'Let je otkazan');
    expect(b.history.length, 3);
  });

  test(
    'Otkazivanje rezervacije oslobađa sedište samo na njenom datumu',
    () async {
      final service = NotificationService.instance;
      user();
      final first = reserve('CANCEL-FIRST');
      final next = reserve(
        'CANCEL-NEXT',
        date: first.date.add(const Duration(days: 1)),
      );
      final draft = Booking()..date = first.date;
      expect(
        service.availableSeats(first.flight, first.date),
        first.flight.capacity - 1,
      );
      admin();
      service.setBookingStatus(first, 'Otkazana');
      expect(service.occupiedSeats(draft), isEmpty);
      expect(
        service.availableSeats(first.flight, first.date),
        first.flight.capacity,
      );
      draft.date = next.date;
      expect(service.occupiedSeats(draft), contains('4D'));
      await expectLater(
        service.setBookingStatus(first, 'Potvrđena'),
        throwsStateError,
      );
    },
  );

  test('Izmena leta odbija preklapanje rezervisanih sedišta', () async {
    user();
    final first = reserve('CLASH-FIRST');
    reserve('CLASH-NEXT', date: first.date.add(const Duration(days: 1)));
    admin();
    final old = flights.first;
    await expectLater(
      CatalogService.instance.saveFlight(
        Flight(
          old.airline,
          old.departure,
          old.arrival,
          old.duration,
          old.number,
          old.price,
          true,
          date: first.date,
        ),
        previous: old,
      ),
      throwsStateError,
    );
    expect(flights.first, same(old));
  });

  test('Snimak vraća rezervacije, istoriju i pročitane poruke', () async {
    user();
    final b = reserve('PERSISTED');
    NotificationService.instance.markAllRead();
    admin();
    AuthService.setBlocked('putnik@example.test', true);
    final saved = snapshot();
    final encoded = jsonEncode(saved);
    expect(encoded, isNot(contains('cardNumber')));
    NotificationService.instance.restoreData({
      'bookings': [],
      'notifications': [],
    });
    CatalogSnapshot.restore(jsonDecode(encoded) as Map<String, dynamic>);
    final restored = NotificationService.instance.bookings.single.$2;
    expect(restored.reference, b.reference);
    expect(restored.seats[0], '4D');
    expect(restored.history, b.history);
    expect(
      await AuthService.login('putnik@example.test', 'putnik1234'),
      isNotNull,
    );
    admin();
    AuthService.setBlocked('putnik@example.test', false);
    user();
    expect(NotificationService.instance.hasUnread, isFalse);
    expect(NotificationService.instance.items.first.booking, same(restored));
  });

  testWidgets('Svako dugme administracije otvara pravi ekran', (t) async {
    admin();
    await t.pumpWidget(const MaterialApp(home: AdminScreen()));
    for (final entry in <String, Type>{
      'Pošalji obaveštenje': SendNotificationScreen,
      'Letovi': AdminFlightsScreen,
      'Destinacije': AdminCitiesScreen,
      'Korisnici': AdminUsersScreen,
      'Rezervacije': AdminReservationsScreen,
    }.entries) {
      await t.ensureVisible(find.text(entry.key));
      await t.tap(find.text(entry.key));
      await t.pumpAndSettle();
      expect(find.byType(entry.value), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
    }
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Grad, informacije, galerija i moderacija recenzija stižu korisniku',
    (t) async {
      admin();
      final city = City(
        'Test grad',
        'Srbija',
        'rome.jpg',
        'Novi grad',
        'Opis grada',
        ['Trg'],
        id: 'test-city',
        airport: 'Test (TES)',
        gallery: ['Paris.jpg'],
        bestTime: 'Proleće',
        currency: 'RSD',
        language: 'Srpski',
        timezone: 'Europe/Belgrade',
        budget: '100 €',
      );
      CatalogService.instance.saveCity(city);
      user();
      CatalogService.instance.saveReview(city, 4, 'Lep grad');
      await t.pumpWidget(MaterialApp(home: CityDetailsScreen(city: city)));
      await t.scrollUntilVisible(
        find.text('Valuta: RSD'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Aerodrom: Test (TES)'), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('Kata Banči · 4/5\nLep grad'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      final save = find.widgetWithText(FilledButton, 'Sačuvaj ocenu');
      await t.scrollUntilVisible(
        save,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('Administrator može ukloniti neprimerene recenzije.'),
        findsNothing,
      );
      for (final (stars, comment) in [
        (4, 'Lep grad'),
        (5, 'Lep grad'),
        (5, 'Vredi posetiti'),
      ]) {
        if (stars != CatalogService.instance.reviews.single.stars) {
          final star = find.byTooltip('$stars od 5 zvezdica');
          await t.ensureVisible(star);
          await t.tap(star);
        }
        if (comment != CatalogService.instance.reviews.single.comment) {
          final field = find.byType(TextField);
          await t.ensureVisible(field);
          await t.enterText(field, comment);
        }
        await t.ensureVisible(save);
        await t.tap(save);
        await t.pumpAndSettle();
        expect(find.text('Ocena je sačuvana.'), findsOneWidget);
        expect(CatalogService.instance.reviews.single.stars, stars);
        expect(CatalogService.instance.reviews.single.comment, comment);
        await t.pump(const Duration(seconds: 4));
        await t.pumpAndSettle();
      }
      final updatedReview = find.text('Kata Banči · 5/5\nVredi posetiti');
      expect(updatedReview, findsOneWidget);
      admin();
      CatalogService.instance.deleteReview(
        CatalogService.instance.reviews.single,
      );
      await t.pumpAndSettle();
      expect(updatedReview, findsNothing);
      final edited = City(
        'Novo ime',
        'Srbija',
        'Paris.jpg',
        'Izmenjen grad',
        'Opis',
        ['Muzej'],
        id: city.key,
      );
      CatalogService.instance.saveCity(edited, previous: city);
      await t.pumpAndSettle();
      expect(find.text('Novo ime'), findsOneWidget);
      CatalogService.instance.deleteCity(edited);
      await t.pumpAndSettle();
      expect(find.text('Ova destinacija više nije dostupna.'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Novi let se dodaje kroz formular i pojavljuje u korisničkoj pretrazi',
    (t) async {
      t.view.physicalSize = const Size(900, 2200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      admin();
      await t.pumpWidget(const MaterialApp(home: AdminFlightsScreen()));
      await t.tap(find.text('Dodaj let'));
      await t.pumpAndSettle();
      Future<void> enter(String label, String value) async {
        final field = find.widgetWithText(TextFormField, label);
        await t.ensureVisible(field);
        await t.enterText(field, value);
      }

      await enter('Broj leta', 'AV999');
      await enter('Aviokompanija', 'Test Air');
      await enter('Polazni aerodrom · Grad (KOD)', 'Beograd (BEG)');
      await enter('Odredišni aerodrom · Grad (KOD)', 'Rim (FCO)');
      await enter('Vreme polaska (HH:mm)', '08:20');
      await enter('Vreme dolaska (HH:mm)', '10:15');
      await enter('Avion', 'Airbus A320');
      await t.ensureVisible(find.text('Sačuvaj let'));
      await t.tap(find.text('Sačuvaj let'));
      await t.pumpAndSettle();
      expect(flights.any((f) => f.number == 'AV999'), isTrue);
      user();
      await t.pumpWidget(MaterialApp(home: ResultsScreen(b: Booking())));
      await t.pumpAndSettle();
      expect(find.text('Test Air'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
