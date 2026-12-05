import 'package:flutter/material.dart';
import 'package:aviokomopanija/consts/app_colors.dart';
import 'package:aviokomopanija/screens/welcome_screen.dart';
import 'package:aviokomopanija/services/auth_service.dart';

import 'send_notification_screen.dart';
import 'management_screens.dart';
import '../../services/catalog_service.dart';
import '../../services/demo_flights.dart';
import '../../widgets/firebase_action.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  bool seeding = false;
  bool signingOut = false;
  bool generating = false;
  String? demoProgress;

  Future<void> generateDemoFlights() async {
    final catalog = CatalogService.instance.remote!;
    setState(() {
      generating = true;
      demoProgress = 'Učitavanje gradova i letova…';
    });
    try {
      await firebaseAction(context, () async {
        final plan = await catalog.previewDemoFlights();
        if (!mounted) return;
        final count = plan.pending.length;
        final limit = count.clamp(0, DemoFlightPlan.maxWritesPerRun);
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Demonstracioni letovi'),
            content: Text(
              'Gradovi: ${plan.cityCount}\n'
              'Rute (oba smera): ${plan.routeCount}\n'
              'Novi demonstracioni letovi: $count'
              '${limit < count ? '\nU ovom pokretanju: do $limit' : ''}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(count == 0 ? 'Zatvori' : 'Odustani'),
              ),
              if (count > 0)
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Potvrdi unos'),
                ),
            ],
          ),
        );
        if (!mounted) return;
        setState(
          () => demoProgress = count == 0
              ? 'Nema novih demonstracionih letova.'
              : null,
        );
        if (confirmed != true) return;
        setState(() => demoProgress = 'Upis demonstracionih letova…');
        await catalog.seedDemoFlights(plan, (inserted, skipped, failed, error) {
          if (!mounted) return;
          final remaining = count - inserted - skipped - failed;
          setState(() {
            demoProgress =
                'Upisano: $inserted · Preskočeno: $skipped · '
                'Neuspešno: $failed · Preostalo: $remaining'
                '${error == null ? '' : '\nUpis je prekinut. $error'}';
          });
        });
      }).then((saved) {
        if (!saved && mounted) setState(() => demoProgress = null);
      });
    } finally {
      if (mounted) setState(() => generating = false);
    }
  }

  Future<void> seed() async {
    setState(() => seeding = true);
    final saved = await firebaseAction(context, CatalogService.instance.seed);
    if (!mounted) return;
    setState(() => seeding = false);
    if (saved) adminMessage(context, 'Početni katalog je unet.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.lightScaffoldColor,
        title: const Row(
          children: [
            Icon(Icons.near_me, color: AppColors.lightPrimary),
            SizedBox(width: 8),
            Text(
              'airvista',
              style: TextStyle(
                color: AppColors.lightPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Text(
              'Administracija',
              style: TextStyle(
                fontFamily: 'serif',
                fontSize: 34,
                fontWeight: FontWeight.bold,
                color: AppColors.textColor,
              ),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: AppColors.lightPrimary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.admin_panel_settings_outlined,
                    color: Colors.white,
                    size: 40,
                  ),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dobro došli, admin.',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'AirVista kontrolni panel',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            const Text(
              'Upravljanje',
              style: TextStyle(
                fontFamily: 'serif',
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const SendNotificationScreen(),
                ),
              ),
              icon: const Icon(Icons.notifications_outlined),
              label: const Text('Pošalji obaveštenje'),
            ),
            for (final item in const [
              ('Letovi', 'Raspored i ponuda letova', Icons.flight_takeoff),
              ('Destinacije', 'Gradovi i mesta za putovanje', Icons.public),
              ('Korisnici', 'Pregled korisničkih naloga', Icons.people_outline),
              (
                'Rezervacije',
                'Pregled rezervacija putnika',
                Icons.confirmation_number_outlined,
              ),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Card(
                  elevation: 0,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(16),
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFFEAF0E9),
                      child: Icon(item.$3, color: AppColors.lightPrimary),
                    ),
                    title: Text(
                      item.$1,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(item.$2),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => adminOpen(context, switch (item.$1) {
                      'Letovi' => const AdminFlightsScreen(),
                      'Destinacije' => const AdminCitiesScreen(),
                      'Korisnici' => const AdminUsersScreen(),
                      _ => const AdminReservationsScreen(),
                    }),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            const Text(
              'Upravljanje podacima aplikacije AirVista',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black54, fontSize: 12),
            ),
            const SizedBox(height: 16),
            if (const bool.fromEnvironment('AIRVISTA_SEED_CATALOG') &&
                CatalogService.instance.remote != null) ...[
              if (seeding) const LinearProgressIndicator(),
              OutlinedButton(
                onPressed: seeding || generating ? null : seed,
                child: const Text('Unesi početne letove i destinacije'),
              ),
            ],
            if (const bool.fromEnvironment('AIRVISTA_SEED_DEMO_FLIGHTS') &&
                AuthService.isAdmin &&
                CatalogService.instance.remote != null) ...[
              if (generating) const LinearProgressIndicator(),
              if (demoProgress != null) Text(demoProgress!),
              OutlinedButton(
                onPressed: generating || seeding ? null : generateDemoFlights,
                child: const Text('Generiši demonstracione letove'),
              ),
            ],
            OutlinedButton.icon(
              onPressed: signingOut || generating
                  ? null
                  : () async {
                      setState(() => signingOut = true);
                      final signedOut = await firebaseAction(
                        context,
                        AuthService.logout,
                      );
                      if (!mounted) return;
                      setState(() => signingOut = false);
                      if (!signedOut) return;
                      if (!context.mounted) return;
                      Navigator.pushAndRemoveUntil(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const WelcomeScreen(),
                        ),
                        (_) => false,
                      );
                    },
              icon: const Icon(Icons.logout),
              label: const Text('Odjavi se'),
            ),
          ],
        ),
      ),
    );
  }
}
