import 'package:flutter/material.dart';

import '../widgets/firebase_action.dart';

import '../services/catalog_service.dart';
import '../services/session_lists.dart';
import 'cities_screen.dart';

class RecentDestinationsScreen extends StatefulWidget {
  const RecentDestinationsScreen({super.key});

  @override
  State<RecentDestinationsScreen> createState() =>
      _RecentDestinationsScreenState();
}

class _RecentDestinationsScreenState extends State<RecentDestinationsScreen> {
  Future<void> openPage(Widget page) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Nedavno pregledane destinacije')),
    body: ListenableBuilder(
      listenable: CatalogService.instance,
      builder: (context, _) {
        final recent = SessionLists.instance.recentDestinations;
        if (recent.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Još nema pregledanih destinacija.'),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => openPage(const CitiesScreen()),
                  child: const Text('Istraži destinacije'),
                ),
              ],
            ),
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final city in recent)
                  Card(
                    child: ListTile(
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: CityImage(city),
                        ),
                      ),
                      title: Text(city.name),
                      subtitle: Text(city.country),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openPage(CityDetailsScreen(city: city)),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class FavoriteFlightsScreen extends StatefulWidget {
  const FavoriteFlightsScreen({super.key});

  @override
  State<FavoriteFlightsScreen> createState() => _FavoriteFlightsScreenState();
}

class _FavoriteFlightsScreenState extends State<FavoriteFlightsScreen> {
  bool removingFavorite = false;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: CatalogService.instance,
    builder: (context, _) => _favorites(context),
  );

  Widget _favorites(BuildContext context) {
    final lists = SessionLists.instance;
    final favorites = lists.favoriteFlights;
    final dates = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Omiljeni letovi')),
      body: favorites.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Još nema omiljenih letova. Označi let srcem u rezultatima pretrage.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final saved in favorites)
                      Card(
                        child: ListTile(
                          title: Text(
                            '${saved.flight.origin} → ${saved.flight.destination}',
                          ),
                          subtitle: Text(
                            '${saved.flight.number} · ${saved.flight.airline}\n'
                            '${dates.formatShortDate(saved.date)} · '
                            '${saved.flight.departure}–${saved.flight.arrival}',
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                            tooltip: 'Ukloni iz omiljenih',
                            icon: const Icon(Icons.favorite),
                            onPressed: removingFavorite
                                ? null
                                : () async {
                                    setState(() => removingFavorite = true);
                                    await firebaseAction(
                                      context,
                                      () => lists.removeFavorite(saved),
                                    );
                                    if (mounted) {
                                      setState(() => removingFavorite = false);
                                    }
                                  },
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}
