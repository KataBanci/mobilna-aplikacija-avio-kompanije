import 'test_accounts.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aviokomopanija/main.dart';
import 'package:aviokomopanija/screens/profile_pages.dart';
import 'package:aviokomopanija/services/auth_service.dart';

void main() {
  setUp(TestAccounts.install);

  testWidgets('Centar za pomoć na uskom ekranu', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 560));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: HelpCenterPage()));
    expect(find.text('Često postavljana pitanja'), findsOneWidget);

    final questions = [
      'Kako da pronađem odgovarajući let?',
      'Kako da rezervišem let?',
      'Gde mogu da pronađem svoju rezervaciju?',
      'Kako da izaberem sedište?',
      'Kako funkcioniše plaćanje?',
      'Kako da ponovo upotrebim podatke putnika?',
      'Gde mogu da vidim informacije o prtljagu?',
      'Da li mogu da pretražujem letove bez registracije?',
      'Kako da promenim podatke na svom profilu?',
      'Šta da radim ako zaboravim lozinku?',
      'Kako da ostavim recenziju destinacije?',
    ];
    for (final question in questions) {
      final title = find.text(question);
      await tester.scrollUntilVisible(title, 180);
      final textInTile = find.descendant(
        of: find.widgetWithText(ExpansionTile, question),
        matching: find.byType(Text),
      );
      expect(textInTile, findsOneWidget);
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(textInTile, findsNWidgets(2));
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(textInTile, findsOneWidget);
    }

    await tester.scrollUntilVisible(
      find.text('Ponedeljak – petak, 08:00–20:00.'),
      180,
    );
    expect(find.byIcon(Icons.support_agent), findsOneWidget);
    const supportEmail = String.fromEnvironment('AIRVISTA_SUPPORT_EMAIL');
    final configured =
        supportEmail.isNotEmpty &&
        !supportEmail.toLowerCase().endsWith('.example');
    final email = find.text(
      configured ? supportEmail : 'podrska@airvista.example',
    );
    expect(email, findsOneWidget);
    expect(find.text('Pošaljite nam poruku'), findsNothing);
    expect(find.text('Adresa je probna.'), findsNothing);
    if (configured) {
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      final messenger = tester.binding.defaultBinaryMessenger;
      Uri? launched;
      messenger.setMockMethodCallHandler(launcher, (call) async {
        expect(call.method, 'launch');
        launched = Uri.parse(call.arguments['url'] as String);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
      await tester.ensureVisible(email);
      await tester.pumpAndSettle();
      await tester.tap(email);
      await tester.pumpAndSettle();
      expect(launched?.scheme, 'mailto');
      expect(launched?.path, supportEmail);
      expect(
        launched?.queryParameters['subject'],
        'AirVista – Korisnička podrška',
      );
    }
    expect(tester.takeException(), isNull);
  });

  test('Probni nalozi ostaju dostupni nakon odjave', () async {
    expect(
      await AuthService.login('admin@example.test', 'pogresna'),
      isNotNull,
    );
    expect(await AuthService.login('admin@example.test', 'admin123'), isNull);
    expect(AuthService.currentUser?['role'], 'admin');
    AuthService.logout();
    expect(
      await AuthService.login('putnik@example.test', 'putnik1234'),
      isNull,
    );
    expect(AuthService.currentUser?['role'], 'user');
    AuthService.logout();
    expect(await AuthService.login('admin@example.test', 'admin123'), isNull);
    AuthService.logout();
    expect(
      await AuthService.register(
        'Drugi admin',
        'admin@example.test',
        'test123',
      ),
      isNotNull,
    );
  });
  testWidgets('Registracija, prijava, profil i odjava', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.widgetWithText(OutlinedButton, 'Registracija'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Registruj se'));
    await tester.pumpAndSettle();
    expect(find.text('Unesi ime.'), findsOneWidget);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Test Putnik');
    await tester.enterText(fields.at(1), 'putnik@example.com');
    await tester.enterText(fields.at(2), 'probna123');
    await tester.enterText(fields.at(3), 'probna123');
    await tester.ensureVisible(
      find.widgetWithText(FilledButton, 'Registruj se'),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Registruj se'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'putnik@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'pogresna');
    await tester.tap(find.widgetWithText(FilledButton, 'Prijavi se'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Imejl ili lozinka nisu ispravni.'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'probna123');
    await tester.tap(find.widgetWithText(FilledButton, 'Prijavi se'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Test Putnik'), findsOneWidget);
    await tester.tap(find.text('Lični podaci'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Novi Putnik');
    await tester.tap(find.widgetWithText(FilledButton, 'Sačuvaj'));
    await tester.pumpAndSettle();
    expect(find.text('Novi Putnik'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Putovanja'));
    await tester.pumpAndSettle();
    expect(find.text('Vaša putovanja'), findsOneWidget);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Profil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sačuvani putnici'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dodaj putnika'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Ana');
    await tester.enterText(find.byType(TextFormField).at(1), 'Petrović');
    await tester.tap(find.text('Sačuvaj'));
    await tester.pumpAndSettle();
    expect(find.text('Ana Petrović'), findsOneWidget);
    expect(AuthService.savedPassengers.single['first'], 'Ana');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Načini plaćanja'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PayPal'));
    await tester.pumpAndSettle();
    expect(AuthService.preferredPaymentMethod, 'PayPal');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Program lojalnosti'), findsNothing);
    for (final title in ['Obaveštenja', 'Centar za pomoć']) {
      await tester.ensureVisible(find.text(title));
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, title), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text('Odjavi se'));
    await tester.tap(find.text('Odjavi se'));
    await tester.pumpAndSettle();
    expect(find.text('Nastavi kao gost'), findsOneWidget);
    await tester.ensureVisible(find.text('Administratorska prijava'));
    await tester.tap(find.text('Administratorska prijava'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'admin@example.test',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'admin123');
    await tester.tap(find.widgetWithText(FilledButton, 'Prijavi se'));
    await tester.pumpAndSettle();
    expect(find.text('Administracija'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Odjavi se'), 150);
    await tester.ensureVisible(find.text('Odjavi se'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Odjavi se'));
    await tester.pumpAndSettle();
    expect(find.text('Nastavi kao gost'), findsOneWidget);
  });
}
