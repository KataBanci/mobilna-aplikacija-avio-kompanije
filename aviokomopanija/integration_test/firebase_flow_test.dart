import 'package:aviokomopanija/main.dart' as app;
import 'package:aviokomopanija/models/booking.dart';
import 'package:aviokomopanija/screens/home_screen.dart';
import 'package:aviokomopanija/screens/welcome_screen.dart';
import 'package:aviokomopanija/services/auth_service.dart';
import 'package:aviokomopanija/services/catalog_service.dart';
import 'package:aviokomopanija/services/firebase_connection.dart';
import 'package:aviokomopanija/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Android registracija, trajni profil i rezervacija oba smera', (
    tester,
  ) async {
    expect(
      const String.fromEnvironment('AIRVISTA_FIREBASE_EMULATOR'),
      isNotEmpty,
    );
    await FirebaseConnection.initialize();
    expect(FirebaseConnection.auth.app.options.projectId, 'demo-airvista');
    await FirebaseConnection.auth.signOut();
    app.main();
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(flights.any((f) => f.key == 'JU530'), isTrue);

    final email =
        'android-${DateTime.now().microsecondsSinceEpoch}@example.test';
    const password = 'Bezbedna-probna-lozinka-123!';
    expect(
      await AuthService.register('Android Putnik', email, password),
      isNull,
    );
    expect(
      await AuthService.register('Android Putnik', email, password),
      isNotNull,
    );
    expect(await AuthService.login(email, 'pogrešna'), isNotNull);
    expect(await AuthService.login(email, password), isNull);
    expect(AuthService.currentUser?['name'], 'Android Putnik');
    await AuthService.updatePersonalDetails('Android Putnica', '0641234567');
    await tester.pumpWidget(const app.MyApp());
    await tester.pumpWidget(
      const app.MyApp(connect: true, key: ValueKey('obnovljena-aplikacija')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(AuthService.currentUser?['name'], 'Android Putnica');

    final date = DateTime.now().add(const Duration(days: 60));
    final booking = Booking()
      ..flight = flights.firstWhere((f) => f.key == 'JU530')
      ..returnFlight = flights.firstWhere((f) => f.key == 'JU531')
      ..date = date
      ..returnDate = date.add(const Duration(days: 3))
      ..roundTrip = true
      ..paymentMethod = 'PayPal'
      ..fare = 1;
    booking.seats[0] = '1A';
    booking.returnSeats[0] = '3B';
    booking.extras.add(0);
    booking.passengers.add({
      'first': 'Ana',
      'last': 'Petrović',
      'birth': '1.1.1995.',
      'birthIso': '1995-01-01T00:00:00',
      'nationality': 'Srbija',
      'passport': 'XX123456',
      'email': email,
      'phone': '0641234567',
    });
    final service = NotificationService.instance;
    expect(await service.completeBooking(booking), isNull);
    final reference = booking.reference!;
    expect(await service.completeBooking(booking), isNull);
    final saved = await FirebaseConnection.firestore
        .collection('reservations')
        .doc(reference)
        .get();
    expect(saved.data()?['total'], booking.total);
    expect(saved.data()?['userId'], AuthService.uid);
    expect(saved.data()?['roundTrip'], isTrue);
    await AuthService.resetPassword(email);
    final offlineDraft = Booking()..flight = booking.flight;
    await FirebaseConnection.firestore.disableNetwork();
    try {
      expect(await service.completeBooking(offlineDraft), isNotNull);
      expect(offlineDraft.reference, isNull);
    } finally {
      await FirebaseConnection.firestore.enableNetwork();
    }
    final catalog = CatalogService.instance.remote!;
    await expectLater(catalog.previewDemoFlights(), throwsStateError);
    await AuthService.logout();
    expect(AuthService.currentUser, isNull);
    expect(
      await AuthService.login(
        'android-admin@example.test',
        'Probna-lozinka-123!',
        adminOnly: true,
      ),
      isNull,
    );
    expect(AuthService.isAdmin, isTrue);
    // Rome is seeded by the Firebase fixture. Four cities exercise two groups.
    for (final city in CatalogService.instance.initialCities.take(4)) {
      if (city.name != 'Rim') await catalog.saveCity(city, null);
    }
    final plan = await catalog.previewDemoFlights();
    expect(plan.cityCount, 4);
    expect(plan.routeCount, 12);
    expect(plan.pending, hasLength(60));
    var progress = (0, 0, 0, null as String?);
    final writtenCounts = <int>[];
    await catalog.seedDemoFlights(plan, (written, skipped, failed, error) {
      progress = (written, skipped, failed, error);
      writtenCounts.add(written);
    });
    expect(progress, (60, 0, 0, null));
    expect(writtenCounts, [40, 60]);
    await catalog.seedDemoFlights(plan, (written, skipped, failed, error) {
      progress = (written, skipped, failed, error);
    });
    expect(progress, (0, 60, 0, null));
    expect((await catalog.previewDemoFlights()).pending, isEmpty);
    await AuthService.logout();
    expect(await AuthService.login(email, password), isNull);
    await tester.pumpAndSettle();

    final generatedBooking = Booking()
      ..flight = flights.firstWhere((f) => f.key == 'demo-v1-CDG-FCO-1')
      ..returnFlight = flights.firstWhere((f) => f.key == 'demo-v1-FCO-CDG-1')
      ..date = date
      ..returnDate = date.add(const Duration(days: 3))
      ..roundTrip = true
      ..paymentMethod = 'PayPal';
    generatedBooking
      ..origin = generatedBooking.flight.origin
      ..destination = generatedBooking.flight.destination;
    generatedBooking.passengers.addAll(booking.passengers);
    generatedBooking.seats[0] = '1A';
    generatedBooking.returnSeats[0] = '1A';
    expect(await service.completeBooking(generatedBooking), isNull);
    final record = await FirebaseConnection.firestore
        .collection('reservations')
        .doc(generatedBooking.reference)
        .get();
    expect(record.data()?['outboundSeats'], ['1A']);
    expect(record.data()?['inboundSeats'], ['1A']);
    expect((await saved.reference.get()).data()?['total'], booking.total);
    await AuthService.logout();
    expect(
      await AuthService.login(
        'android-admin@example.test',
        'Probna-lozinka-123!',
        adminOnly: true,
      ),
      isNull,
    );
    await CatalogService.instance.seed();
    await CatalogService.instance.seed();
    expect(
      (await FirebaseConnection.firestore.collection('flights').get()).size,
      greaterThan(2),
    );
    await AuthService.setBlocked(email, true);
    await AuthService.logout();
    expect(await AuthService.login(email, password), 'Nalog je blokiran.');
  });
}
