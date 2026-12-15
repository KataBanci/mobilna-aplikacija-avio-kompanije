import 'dart:convert';

import 'package:flutter/material.dart';

import '../widgets/firebase_action.dart';

import '../models/city.dart';
import '../services/catalog_service.dart';
import '../services/auth_service.dart';
import '../services/session_lists.dart';
import 'auth/login.dart';

Map<String, CityReview> get _reviews => {
  for (final r in CatalogService.instance.reviews.where(
    (r) =>
        r.owner ==
        (CatalogService.instance.remote == null
            ? (AuthService.currentUser?['email'])
            : AuthService.uid),
  ))
    (r.cityId ?? r.city): r,
};

class CityImage extends StatelessWidget {
  const CityImage(this.city, {super.key});
  final City city;

  @override
  Widget build(BuildContext context) => destinationImage(city.file);
}

Widget destinationImage(String path) {
  Widget error(BuildContext context, Object error, StackTrace? stack) =>
      const ColoredBox(
        color: Color(0xFFDCE5DE),
        child: Center(child: Icon(Icons.landscape_outlined, size: 48)),
      );
  const prefix = 'data:image/jpeg;base64,';
  if (path.startsWith(prefix)) {
    try {
      return Image.memory(
        base64Decode(path.substring(prefix.length)),
        fit: BoxFit.cover,
        errorBuilder: error,
      );
    } on FormatException {
      return const Icon(Icons.broken_image_outlined);
    }
  }
  return path.startsWith('https://') || path.startsWith('http://')
      ? Image.network(path, fit: BoxFit.cover, errorBuilder: error)
      : Image.asset(
          path.startsWith('assets/') ? path : 'assets/images/$path',
          fit: BoxFit.cover,
          errorBuilder: (_, error, stack) => const ColoredBox(
            color: Color(0xFFDCE5DE),
            child: Center(child: Icon(Icons.landscape_outlined, size: 48)),
          ),
        );
}

class CitiesScreen extends StatelessWidget {
  static const routeName = '/destinations';
  const CitiesScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Destinacije')),
    body: ListenableBuilder(
      listenable: CatalogService.instance,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 900
              ? 4
              : constraints.maxWidth >= 600
              ? 3
              : 2;
          return GridView.builder(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.all(16),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisExtent: 230,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: cities.length,
            itemBuilder: (context, index) {
              final city = cities[index];
              return Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => CityDetailsScreen(city: city),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: SizedBox(
                          width: double.infinity,
                          child: CityImage(city),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              city.name,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              city.country,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    ),
  );
}

class CityDetailsScreen extends StatefulWidget {
  const CityDetailsScreen({super.key, required this.city});
  final City city;

  @override
  State<CityDetailsScreen> createState() => _CityDetailsScreenState();
}

class _CityDetailsScreenState extends State<CityDetailsScreen> {
  late final TextEditingController _comment;
  int _stars = 0;
  bool _savingReview = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        firebaseAction(
          context,
          () => SessionLists.instance.recordDestination(widget.city),
        );
      }
    });
    final review = _reviews[widget.city.key] ?? _reviews[widget.city.name];
    _stars = review?.stars ?? 0;
    _comment = TextEditingController(text: review?.comment ?? '');
    CatalogService.instance.addListener(refresh);
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _comment.dispose();
    CatalogService.instance.removeListener(refresh);
    super.dispose();
  }

  Widget section(String title, Widget content) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        content,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (!cities.any((c) => c.key == widget.city.key)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Destinacija')),
        body: const Center(child: Text('Ova destinacija više nije dostupna.')),
      );
    }
    final city =
        cities.where((c) => c.key == widget.city.key).firstOrNull ??
        widget.city;
    final cityReviews = CatalogService.instance.reviews
        .where(
          (r) =>
              (r.cityId ?? r.city) == (r.cityId == null ? city.name : city.key),
        )
        .toList();
    final review = _reviews[city.key] ?? _reviews[city.name];
    final guestReview =
        CatalogService.instance.remote != null &&
        AuthService.currentUser == null;
    return Scaffold(
      appBar: AppBar(title: Text(city.name)),
      body: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 300,
                  width: double.infinity,
                  child: CityImage(city),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${city.name}, ${city.country}',
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        city.slogan,
                        style: TextStyle(
                          fontSize: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      section(
                        'O gradu',
                        Text(
                          city.about,
                          style: const TextStyle(fontSize: 16, height: 1.6),
                        ),
                      ),
                      section(
                        'Šta može da se vidi',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final attraction in city.attractions)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      '•  ',
                                      style: TextStyle(fontSize: 16),
                                    ),
                                    Expanded(
                                      child: Text(
                                        attraction,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          height: 1.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      section(
                        'Informacije za putovanje',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final info in [
                              ('Aerodrom', city.airport),
                              ('Najbolje vreme za posetu', city.bestTime),
                              ('Valuta', city.currency),
                              ('Jezik', city.language),
                              ('Vremenska zona', city.timezone),
                              ('Okvirni budžet', city.budget),
                            ])
                              if (info.$2.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text('${info.$1}: ${info.$2}'),
                                ),
                            if ([
                              city.airport,
                              city.bestTime,
                              city.currency,
                              city.language,
                              city.timezone,
                              city.budget,
                            ].every((v) => v.isEmpty))
                              const Text(
                                'Informacije za putovanje još nisu unete.',
                              ),
                          ],
                        ),
                      ),
                      if (city.gallery.isNotEmpty)
                        section(
                          'Galerija',
                          SizedBox(
                            height: 180,
                            child: ListView(
                              physics: const ClampingScrollPhysics(),
                              scrollDirection: Axis.horizontal,
                              children: [
                                for (final photo in city.gallery)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 12),
                                    child: SizedBox(
                                      width: 240,
                                      child: destinationImage(photo),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      section(
                        'Ocene i recenzije',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cityReviews.isEmpty
                                  ? 'Još nema recenzija za ovaj grad.'
                                  : 'Ocena: ${(cityReviews.fold<int>(0, (n, r) => n + r.stars) / cityReviews.length).toStringAsFixed(1)}/5 · Recenzije: ${cityReviews.length}',
                            ),
                            for (final r in cityReviews)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Text(
                                  '${r.name} · ${r.stars}/5\n${r.comment}',
                                ),
                              ),
                            const SizedBox(height: 8),
                            const Text('Tvoja ocena'),
                            Wrap(
                              children: [
                                for (var i = 1; i <= 5; i++)
                                  IconButton(
                                    tooltip: '$i od 5 zvezdica',
                                    onPressed: () => setState(() => _stars = i),
                                    icon: Icon(
                                      i <= _stars
                                          ? Icons.star
                                          : Icons.star_border,
                                      color: Colors.amber.shade700,
                                    ),
                                  ),
                              ],
                            ),
                            TextField(
                              controller: _comment,
                              maxLength: 500,
                              maxLines: 3,
                              decoration: const InputDecoration(
                                labelText: 'Tvoj komentar (opciono)',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            FilledButton(
                              onPressed: guestReview
                                  ? () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) => const LoginScreen(),
                                      ),
                                    )
                                  : _stars == 0 || _savingReview
                                  ? null
                                  : () async {
                                      setState(() => _savingReview = true);
                                      final saved = await firebaseAction(
                                        context,
                                        () =>
                                            CatalogService.instance.saveReview(
                                              city,
                                              _stars,
                                              _comment.text,
                                            ),
                                      );
                                      if (!mounted) return;
                                      setState(() => _savingReview = false);
                                      if (!saved || !context.mounted) return;
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text('Ocena je sačuvana.'),
                                        ),
                                      );
                                    },
                              child: Text(
                                guestReview
                                    ? 'Prijavi se za ocenjivanje'
                                    : 'Sačuvaj ocenu',
                              ),
                            ),
                            if (review != null)
                              TextButton(
                                onPressed: _savingReview
                                    ? null
                                    : () async {
                                        setState(() => _savingReview = true);
                                        final deleted = await firebaseAction(
                                          context,
                                          () => CatalogService.instance
                                              .deleteReview(review),
                                        );
                                        if (!mounted) return;
                                        setState(() {
                                          _savingReview = false;
                                          if (deleted) {
                                            _stars = 0;
                                            _comment.clear();
                                          }
                                        });
                                      },
                                child: const Text('Ukloni svoju recenziju'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
