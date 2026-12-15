import 'test_accounts.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aviokomopanija/models/booking.dart';
import 'package:aviokomopanija/screens/booking_screens.dart';
import 'package:aviokomopanija/services/auth_service.dart';
import 'package:aviokomopanija/services/notification_service.dart';

void main() {
  setUp(TestAccounts.install);
  final service = NotificationService.instance;
  late Map<String, dynamic> bookings;

  setUp(() async {
    bookings = service.exportData();
    expect(
      await AuthService.login('putnik@example.test', 'putnik1234'),
      isNull,
    );
  });
  tearDown(() {
    service.restoreData(bookings);
    AuthService.logout();
  });
  test('Telefon prihvata lokalni, kratak i međunarodni broj', () async {
    for (final phone in [
      '1',
      '0641234567',
      '+38106425637832',
      '+381 64 123 4567',
      '011/123456',
    ]) {
      expect(validatePhone(phone), isNull, reason: phone);
    }
    expect(validatePhone('telefon'), isNotNull);
  });
  testWidgets('Iz pregleda rezervacije može na početnu i na putovanja', (
    t,
  ) async {
    await t.pumpWidget(const MaterialApp(home: BookingHome()));
    await t.pumpAndSettle();
    final search = t.widget<SearchScreen>(find.byType(SearchScreen));
    final b = search.b..reference = 'AV123456';
    b.passengers.add({'first': 'Ana', 'last': 'Petrović'});
    b.seats[0] = '4D';
    service.confirmBooking(b);
    open(t.element(find.byType(SearchScreen)), ReservationScreen(b: b));
    await t.pumpAndSettle();
    await t.tap(find.text('Nazad na početnu'));
    await t.pumpAndSettle();
    expect(find.byType(SearchScreen), findsOneWidget);
    expect(find.byType(ReservationScreen), findsNothing);
    expect(b.reference, 'AV123456');
    open(t.element(find.byType(SearchScreen)), ReservationScreen(b: b));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(NavigationDestination, 'Putovanja'));
    await t.pumpAndSettle();
    expect(find.byType(TripsScreen), findsOneWidget);
    expect(find.text('AV123456'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'Bez Stripe potvrde nema rezervacije ni lokalnog unosa kartice',
    (t) async {
      t.view.physicalSize = const Size(393, 852);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final b = Booking();
      b.passengers.add({'first': 'Marko', 'last': 'Petrović'});
      b.seats[0] = '4D';
      await t.pumpWidget(MaterialApp(home: PaymentScreen(b: b)));
      expect(find.byType(TextFormField), findsNothing);
      await t.tap(find.text('Plati rezervaciju'));
      await t.pumpAndSettle();
      expect(b.reference, isNull);
      expect(find.byType(ConfirmationScreen), findsNothing);
      expect(b.paymentLabel, 'Bez podataka o plaćanju');
    },
  );
}
