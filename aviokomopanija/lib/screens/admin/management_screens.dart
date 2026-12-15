import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';

import '../../services/destination_photos.dart';

import '../../widgets/firebase_action.dart';

import '../../models/booking.dart';
import '../../models/city.dart';
import '../../models/demo_airports.dart';
import '../../services/auth_service.dart';
import '../../services/catalog_service.dart';
import '../../services/demo_flights.dart';
import '../../services/notification_service.dart';
import '../cities_screen.dart';
import '../booking_screens.dart' show ReservationScreen;

const flightStatuses = ['Zakazan', 'Odložen', 'Otkazan', 'Završen'];
void adminOpen(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
void adminMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
Future<bool> confirmAdmin(
  BuildContext context,
  String title,
  String text,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Odustani'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Potvrdi'),
          ),
        ],
      ),
    ) ??
    false;

class AdminPage extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? action;
  const AdminPage({
    super.key,
    required this.title,
    required this.child,
    this.action,
  });
  @override
  Widget build(BuildContext context) => AuthService.isAdmin
      ? Scaffold(
          appBar: AppBar(title: Text(title)),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: child,
            ),
          ),
          floatingActionButton: action,
        )
      : const Scaffold(
          body: Center(
            child: Text('Pristup je dozvoljen samo administratoru.'),
          ),
        );
}

class AdminFlightsScreen extends StatefulWidget {
  const AdminFlightsScreen({super.key});
  @override
  State<AdminFlightsScreen> createState() => _AdminFlightsScreenState();
}

class _AdminFlightsScreenState extends State<AdminFlightsScreen> {
  String query = '', status = 'Svi statusi';
  // A write can outlive the route if the administrator leaves this screen.
  static final _generating = ValueNotifier(false);

  Future<void> _generateDemoFlights() async {
    final catalog = CatalogService.instance.remote;
    if (catalog == null || !AuthService.isAdmin || _generating.value) return;
    final confirmed = await confirmAdmin(
      context,
      'Generisati demonstracione letove?',
      'Za gradove iz kataloga biće dodati samo nedostajući letovi. '
          'Postojeći letovi i rezervacije ostaju nepromenjeni.',
    );
    if (!mounted || !confirmed || !AuthService.isAdmin || _generating.value) {
      return;
    }
    _generating.value = true;
    var added = 0;
    try {
      final plan = await catalog.previewDemoFlights();
      if (!mounted || !AuthService.isAdmin) return;
      final count = plan.pending.length;
      if (count == 0) {
        adminMessage(
          context,
          plan.routeCount == 0
              ? 'Nema dovoljno gradova za generisanje letova.'
              : 'Svi demonstracioni letovi već postoje. Dodato letova: 0.',
        );
        return;
      }
      String? failure;
      await catalog.seedDemoFlights(plan, (written, skipped, failed, error) {
        added = written;
        failure = error;
      });
      if (!mounted) return;
      final remaining = count > DemoFlightPlan.maxWritesPerRun
          ? ' Ponovite generisanje za preostale letove.'
          : '';
      adminMessage(
        context,
        failure == null
            ? 'Dodato letova: $added.$remaining'
            : 'Dodato letova: $added. $failure',
      );
    } catch (error) {
      if (!mounted) return;
      final message = error is StateError
          ? error.message
          : AuthService.errorMessage(error);
      adminMessage(context, 'Dodato letova: $added. $message');
    } finally {
      _generating.value = false;
    }
  }

  @override
  Widget build(BuildContext context) => AdminPage(
    title: 'Upravljanje letovima',
    action: FloatingActionButton.extended(
      onPressed: () => adminOpen(context, const FlightEditor()),
      icon: const Icon(Icons.add),
      label: const Text('Dodaj let'),
    ),
    child: ListenableBuilder(
      listenable: CatalogService.instance,
      builder: (context, _) {
        final result = flights
            .where(
              (f) =>
                  (status == 'Svi statusi' || f.status == status) &&
                  '${f.number} ${f.airline} ${f.origin} ${f.destination}'
                      .toLowerCase()
                      .contains(query.toLowerCase()),
            )
            .toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
          children: [
            TextField(
              decoration: const InputDecoration(
                labelText: 'Pretraži letove',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => query = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: status,
              items: [
                'Svi statusi',
                ...flightStatuses,
              ].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
              onChanged: (v) => setState(() => status = v!),
            ),
            const SizedBox(height: 16),
            if (CatalogService.instance.remote != null) ...[
              ValueListenableBuilder<bool>(
                valueListenable: _generating,
                builder: (context, busy, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton(
                      onPressed: busy ? null : _generateDemoFlights,
                      child: const Text('Generiši demonstracione letove'),
                    ),
                    if (busy) const LinearProgressIndicator(),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (result.isEmpty) const Text('Nema letova za izabranu pretragu.'),
            for (final f in result)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${f.number} · ${f.origin} → ${f.destination}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${f.status} · ${f.date == null ? 'Svakodnevni raspored' : dateInput(f.date!)} · ${f.departure}–${f.arrival}',
                      ),
                      Text(
                        '${f.airline} · ${f.aircraft} · ${f.capacity} sedišta · ${f.price} €',
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton.icon(
                            onPressed: () =>
                                adminOpen(context, FlightEditor(flight: f)),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Izmeni'),
                          ),
                          TextButton.icon(
                            onPressed:
                                f.status == 'Otkazan' || f.status == 'Završen'
                                ? null
                                : () async {
                                    if (!await confirmAdmin(
                                      context,
                                      'Otkaži let',
                                      'Otkazati let ${f.number}? Putnici će dobiti obaveštenje, a njihove rezervacije biće otkazane.',
                                    )) {
                                      return;
                                    }
                                    if (!context.mounted) return;
                                    await firebaseAction(
                                      context,
                                      () => CatalogService.instance.saveFlight(
                                        copyFlight(f, status: 'Otkazan'),
                                        previous: f,
                                      ),
                                    );
                                  },
                            icon: const Icon(Icons.cancel_outlined),
                            label: const Text('Otkaži'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

String dateInput(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime? parseDate(String value) {
  final date = DateTime.tryParse(value);
  return date != null && dateInput(date) == value ? date : null;
}

Flight copyFlight(Flight f, {String? status}) => Flight(
  f.airline,
  f.departure,
  f.arrival,
  f.duration,
  f.number,
  f.price,
  f.direct,
  origin: f.origin,
  destination: f.destination,
  date: f.date,
  arrivalDate: f.arrivalDate,
  aircraft: f.aircraft,
  capacity: f.capacity,
  id: f.key,
  status: status ?? f.status,
);

// Shared editor keeps long forms scrollable on phone and desktop.
bool validateAdminForm(FormState form) {
  final errors = form.validateGranularly();
  if (errors.isEmpty) return true;
  final first = errors.first;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (first.mounted) {
      Scrollable.ensureVisible(
        first.context,
        alignment: 0.25,
        duration: const Duration(milliseconds: 250),
      );
    }
  });
  return false;
}

// Keep all fields mounted so validation includes off-screen inputs.
class _EditorBody extends StatelessWidget {
  final List<Widget> children;
  const _EditorBody({required this.children});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

class AdminFields {
  final Map<String, TextEditingController> controllers;
  AdminFields(Map<String, String> values)
    : controllers = values.map(
        (key, value) => MapEntry(key, TextEditingController(text: value)),
      );
  String value(String key) => controllers[key]!.text.trim();
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
  }

  Widget field(
    String key,
    String label, {
    bool required = true,
    int lines = 1,
    String? Function(String)? validate,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: controllers[key],
      maxLines: lines,
      decoration: InputDecoration(
        labelText: label,
        alignLabelWithHint: lines > 1,
      ),
      validator: (v) => required && (v?.trim().isEmpty ?? true)
          ? 'Obavezno polje.'
          : validate?.call(v?.trim() ?? ''),
    ),
  );
}

class FlightEditor extends StatefulWidget {
  final Flight? flight;
  const FlightEditor({super.key, this.flight});
  @override
  State<FlightEditor> createState() => _FlightEditorState();
}

class _FlightEditorState extends State<FlightEditor> {
  bool savingFlight = false;
  final form = GlobalKey<FormState>();
  late AdminFields fields;
  late String status;
  late bool direct;
  late bool recurring;
  @override
  void initState() {
    super.initState();
    final f = widget.flight;
    status = f?.status ?? 'Zakazan';
    direct = f?.direct ?? true;
    recurring = f != null && f.date == null;
    final day = f?.date ?? DateTime.now().add(const Duration(days: 14));
    final demoArrival = f?.demoArrival(day);
    fields = AdminFields({
      'number': f?.number ?? '',
      'airline': f?.airline ?? '',
      'origin': f?.origin ?? '',
      'destination': f?.destination ?? '',
      'date': dateInput(day),
      'arrivalDate': dateInput(demoArrival ?? f?.arrivalDate ?? day),
      'departure': f?.departure ?? '',
      'arrival': demoArrival == null
          ? f?.arrival ?? ''
          : demoClock(demoArrival),
      'aircraft': f?.aircraft ?? '',
      'capacity': '${f?.capacity ?? 180}',
      'price': '${f?.price ?? 89}',
    });
  }

  @override
  void dispose() {
    fields.dispose();
    super.dispose();
  }

  String? timeError(String v) =>
      RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(v)
      ? null
      : 'Format HH:mm, npr. 08:20.';
  String? dateError(String v) =>
      parseDate(v) == null ? 'Format GGGG-MM-DD, npr. 2026-12-31.' : null;
  @override
  Widget build(BuildContext context) => AdminPage(
    title: widget.flight == null ? 'Dodaj let' : 'Izmeni let',
    child: Form(
      key: form,
      child: _EditorBody(
        children: [
          fields.field('number', 'Broj leta'),
          fields.field('airline', 'Aviokompanija'),
          fields.field(
            'origin',
            'Polazni aerodrom · Grad (KOD)',
            validate: airportError,
          ),
          fields.field(
            'destination',
            'Odredišni aerodrom · Grad (KOD)',
            validate: airportError,
          ),
          SwitchListTile(
            title: const Text('Svakodnevni raspored'),
            subtitle: const Text('Isključite za let određenog datuma.'),
            value: recurring,
            onChanged: (v) => setState(() => recurring = v),
          ),
          fields.field(
            'date',
            'Datum polaska (GGGG-MM-DD)',
            validate: dateError,
          ),
          fields.field(
            'departure',
            'Vreme polaska (HH:mm)',
            validate: timeError,
          ),
          fields.field(
            'arrivalDate',
            'Datum dolaska (GGGG-MM-DD)',
            validate: dateError,
          ),
          fields.field('arrival', 'Vreme dolaska (HH:mm)', validate: timeError),
          fields.field('aircraft', 'Avion'),
          fields.field(
            'capacity',
            'Broj sedišta u avionu',
            validate: (v) =>
                (int.tryParse(v) ?? 0) > 0 && (int.tryParse(v) ?? 0) <= 600
                ? null
                : 'Unesite od 1 do 600 sedišta.',
          ),
          fields.field(
            'price',
            'Osnovna cena (€)',
            validate: (v) => (int.tryParse(v) ?? -1) >= 0
                ? null
                : 'Unesite nenegativan ceo iznos.',
          ),
          DropdownButtonFormField<String>(
            initialValue: status,
            decoration: const InputDecoration(labelText: 'Status leta'),
            items: flightStatuses
                .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                .toList(),
            onChanged: (v) => status = v!,
          ),
          SwitchListTile(
            title: const Text('Direktan let'),
            value: direct,
            onChanged: (v) => setState(() => direct = v),
          ),
          const Text('Vremena su u vremenskoj zoni Europe/Belgrade.'),
          const SizedBox(height: 16),
          if (savingFlight) const LinearProgressIndicator(),
          FilledButton(
            onPressed: savingFlight ? null : save,
            child: const Text('Sačuvaj let'),
          ),
        ],
      ),
    ),
  );
  String? airportError(String v) => RegExp(r'^.+ \([A-Z]{3}\)$').hasMatch(v)
      ? null
      : 'Unesite grad i troslovni kod, npr. Beograd (BEG).';
  Future<void> save() async {
    if (savingFlight || !validateAdminForm(form.currentState!)) return;
    if (fields.value('origin') == fields.value('destination')) {
      adminMessage(context, 'Aerodromi moraju biti različiti.');
      return;
    }
    final old = widget.flight;
    final demo = old?.isDemoSchedule ?? false;
    final suffix = demo ? 'Z' : '';
    var start = DateTime.parse(
      '${fields.value('date')}T${fields.value('departure')}$suffix',
    );
    var end = DateTime.parse(
      '${fields.value('arrivalDate')}T${fields.value('arrival')}$suffix',
    );
    if (demo) {
      final from = demoZone(fields.value('origin'));
      final to = demoZone(fields.value('destination'));
      if (from == null || to == null) {
        adminMessage(context, 'Nedostaje vremenska zona aerodroma.');
        return;
      }
      start = demoDepartureUtc(from, start, start.hour * 60 + start.minute);
      end = demoDepartureUtc(to, end, end.hour * 60 + end.minute);
    }
    if (!end.isAfter(start)) {
      adminMessage(context, 'Dolazak mora biti posle polaska.');
      return;
    }
    final capacity = int.parse(fields.value('capacity'));
    final duration = end.difference(start);
    final durationLabel =
        '${duration.inHours} č ${duration.inMinutes % 60} min';
    final sameDemoSchedule =
        demo &&
        recurring &&
        old!.departure == fields.value('departure') &&
        old.origin == fields.value('origin') &&
        old.destination == fields.value('destination') &&
        old.duration == durationLabel;
    setState(() => savingFlight = true);
    try {
      await CatalogService.instance.saveFlight(
        Flight(
          fields.value('airline'),
          fields.value('departure'),
          sameDemoSchedule ? old.arrival : fields.value('arrival'),
          durationLabel,
          fields.value('number'),
          int.parse(fields.value('price')),
          direct,
          origin: fields.value('origin'),
          destination: fields.value('destination'),
          date: recurring ? null : parseDate(fields.value('date')),
          arrivalDate: recurring
              ? null
              : parseDate(fields.value('arrivalDate')),
          aircraft: fields.value('aircraft'),
          capacity: capacity,
          id: old?.key,
          status: status,
        ),
        previous: old,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        adminMessage(
          context,
          e is StateError ? e.message : AuthService.errorMessage(e),
        );
      }
    } finally {
      if (mounted) setState(() => savingFlight = false);
    }
  }
}

class AdminCitiesScreen extends StatelessWidget {
  const AdminCitiesScreen({super.key});
  @override
  Widget build(BuildContext context) => AdminPage(
    title: 'Upravljanje destinacijama',
    action: FloatingActionButton.extended(
      onPressed: () => adminOpen(context, const CityEditor()),
      icon: const Icon(Icons.add),
      label: const Text('Dodaj grad'),
    ),
    child: ListenableBuilder(
      listenable: CatalogService.instance,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
        children: [
          OutlinedButton.icon(
            onPressed: () => adminOpen(context, const AdminReviewsScreen()),
            icon: const Icon(Icons.rate_review_outlined),
            label: const Text('Pregled recenzija'),
          ),
          if (cities.isEmpty) const Text('Još nema destinacija.'),
          for (final city in cities)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 150,
                      width: double.infinity,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: CityImage(city),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${city.name}, ${city.country}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(city.slogan),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: () =>
                              adminOpen(context, CityEditor(city: city)),
                          child: const Text('Izmeni'),
                        ),
                        TextButton(
                          onPressed: () =>
                              adminOpen(context, CityDetailsScreen(city: city)),
                          child: const Text('Pregledaj'),
                        ),
                        TextButton(
                          onPressed: () async {
                            if (await confirmAdmin(
                              context,
                              'Obriši destinaciju',
                              'Obrisati ${city.name} i pripadajuće recenzije?',
                            )) {
                              if (context.mounted) {
                                await firebaseAction(
                                  context,
                                  () =>
                                      CatalogService.instance.deleteCity(city),
                                );
                              }
                            }
                          },
                          child: const Text('Obriši'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class CityEditor extends StatefulWidget {
  final City? city;
  final Future<List<XFile>> Function(bool) picker;
  const CityEditor({super.key, this.city, this.picker = selectPhotos});
  @override
  State<CityEditor> createState() => _CityEditorState();
}

class _CityEditorState extends State<CityEditor> {
  bool savingCity = false;
  bool picking = false;
  late String cover;
  late List<String> gallery;

  Future<void> pick(bool multiple) async {
    setState(() => picking = true);
    try {
      final files = await widget.picker(multiple);
      var size = utf8.encode([if (multiple) cover, ...gallery].join()).length;
      final photos = <String>[];
      for (final file in files) {
        if (!mounted) return;
        final photo = await preparePhoto(file, gallery: multiple);
        size += photo.length;
        if (size > 850000) {
          throw StateError(
            'Fotografije su prevelike. Izaberite manje slika ili smanjite rezoluciju.',
          );
        }
        photos.add(photo);
      }
      if (!mounted || photos.isEmpty) return;
      setState(() {
        if (multiple) {
          gallery.addAll(photos);
        } else {
          cover = photos.first;
        }
      });
    } catch (e) {
      if (mounted) {
        adminMessage(
          context,
          e is StateError
              ? e.message
              : 'Slika nije učitana. Probajte JPG, PNG ili WebP.',
        );
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  final form = GlobalKey<FormState>();
  late AdminFields fields;
  @override
  void initState() {
    super.initState();
    final c = widget.city;
    cover = c?.file ?? '';
    gallery = [...?c?.gallery];
    fields = AdminFields({
      'name': c?.name ?? '',
      'country': c?.country ?? '',
      'airport': c?.airport ?? '',
      'slogan': c?.slogan ?? '',
      'about': c?.about ?? '',
      'attractions': c?.attractions.join('\n') ?? '',
      'bestTime': c?.bestTime ?? '',
      'currency': c?.currency ?? '',
      'language': c?.language ?? '',
      'timezone': c?.timezone ?? '',
      'budget': c?.budget ?? '',
    });
  }

  @override
  void dispose() {
    fields.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AdminPage(
    title: widget.city == null ? 'Dodaj grad' : 'Izmeni destinaciju',
    child: Form(
      key: form,
      child: _EditorBody(
        children: [
          fields.field('name', 'Naziv grada'),
          fields.field('country', 'Država'),
          fields.field('airport', 'Aerodrom · naziv i kod', required: false),
          FormField<String>(
            validator: (_) =>
                cover.isEmpty ? 'Izaberite glavnu fotografiju.' : null,
            builder: (state) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (cover.isNotEmpty)
                  SizedBox(height: 160, child: destinationImage(cover)),
                OutlinedButton.icon(
                  onPressed: picking || savingCity
                      ? null
                      : () async {
                          await pick(false);
                          if (state.mounted && cover.isNotEmpty) {
                            state.didChange(cover);
                          }
                        },
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(
                    cover.isEmpty
                        ? 'Izaberi glavnu fotografiju'
                        : 'Promeni glavnu fotografiju',
                  ),
                ),
                if (state.hasError && cover.isEmpty)
                  Text(
                    state.errorText!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < gallery.length; i++)
                Stack(
                  children: [
                    SizedBox.square(
                      dimension: 104,
                      child: destinationImage(gallery[i]),
                    ),
                    Positioned(
                      top: 0,
                      right: 0,
                      child: IconButton.filled(
                        tooltip: 'Ukloni sliku',
                        icon: const Icon(Icons.close),
                        onPressed: picking || savingCity
                            ? null
                            : () => setState(() => gallery.removeAt(i)),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          OutlinedButton.icon(
            onPressed: picking || savingCity ? null : () => pick(true),
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Dodaj slike u galeriju'),
          ),
          if (picking) const LinearProgressIndicator(),
          const SizedBox(height: 16),
          fields.field('slogan', 'Kratak opis'),
          fields.field('about', 'Opis grada', lines: 5),
          fields.field('attractions', 'Znamenitosti · jedna po redu', lines: 4),
          fields.field('bestTime', 'Najbolje vreme za posetu', required: false),
          fields.field('currency', 'Valuta', required: false),
          fields.field('language', 'Jezik', required: false),
          fields.field('timezone', 'Vremenska zona', required: false),
          fields.field('budget', 'Okvirni budžet', required: false),
          if (savingCity) const LinearProgressIndicator(),
          FilledButton(
            onPressed: savingCity || picking
                ? null
                : () async {
                    if (!validateAdminForm(form.currentState!)) return;
                    List<String> lines(String key) => fields
                        .value(key)
                        .split('\n')
                        .map((v) => v.trim())
                        .where((v) => v.isNotEmpty)
                        .toList();
                    setState(() => savingCity = true);
                    try {
                      await CatalogService.instance.saveCity(
                        City(
                          fields.value('name'),
                          fields.value('country'),
                          cover,
                          fields.value('slogan'),
                          fields.value('about'),
                          lines('attractions'),
                          airport: fields.value('airport'),
                          gallery: List.of(gallery),
                          bestTime: fields.value('bestTime'),
                          currency: fields.value('currency'),
                          language: fields.value('language'),
                          timezone: fields.value('timezone'),
                          budget: fields.value('budget'),
                          id:
                              widget.city?.key ??
                              'city-${DateTime.now().microsecondsSinceEpoch}',
                        ),
                        previous: widget.city,
                      );
                      if (context.mounted) Navigator.pop(context);
                    } catch (e) {
                      if (context.mounted) {
                        adminMessage(
                          context,
                          e is StateError
                              ? e.message
                              : AuthService.errorMessage(e),
                        );
                      }
                    } finally {
                      if (mounted) setState(() => savingCity = false);
                    }
                  },
            child: const Text('Sačuvaj destinaciju'),
          ),
        ],
      ),
    ),
  );
}

class AdminReviewsScreen extends StatelessWidget {
  const AdminReviewsScreen({super.key});
  @override
  Widget build(BuildContext context) => AdminPage(
    title: 'Pregled recenzija',
    child: ListenableBuilder(
      listenable: CatalogService.instance,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (CatalogService.instance.reviews.isEmpty)
            const Text('Još nema recenzija.'),
          for (final r in CatalogService.instance.reviews)
            Card(
              child: ListTile(
                title: Text('${r.city} · ${r.stars}/5 · ${r.name}'),
                subtitle: Text(r.comment.isEmpty ? 'Bez komentara' : r.comment),
                trailing: IconButton(
                  tooltip: 'Ukloni recenziju',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (await confirmAdmin(
                      context,
                      'Ukloni recenziju',
                      'Trajno ukloniti ovu recenziju?',
                    )) {
                      if (context.mounted) {
                        await firebaseAction(
                          context,
                          () => CatalogService.instance.deleteReview(r),
                        );
                      }
                    }
                  },
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});
  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  String query = '';
  @override
  Widget build(BuildContext context) => AdminPage(
    title: 'Upravljanje korisnicima',
    child: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        TextField(
          decoration: const InputDecoration(labelText: 'Pretraži korisnike'),
          onChanged: (v) => setState(() => query = v),
        ),
        for (final u in AuthService.users.where(
          (u) => '${u['name']} ${u['email']}'.toLowerCase().contains(
            query.toLowerCase(),
          ),
        ))
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(u['name']!),
              subtitle: Text('${u['email']}\n${u['status']} nalog'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AdminUserDetails(email: u['email']!),
                  ),
                );
                if (mounted) setState(() {});
              },
            ),
          ),
      ],
    ),
  );
}

class AdminUserDetails extends StatefulWidget {
  final String email;
  const AdminUserDetails({super.key, required this.email});
  @override
  State<AdminUserDetails> createState() => _AdminUserDetailsState();
}

class _AdminUserDetailsState extends State<AdminUserDetails> {
  @override
  Widget build(BuildContext context) {
    final u = AuthService.users.firstWhere((u) => u['email'] == widget.email);
    final blocked = u['status'] == 'Blokiran';
    return AdminPage(
      title: 'Podaci korisnika',
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            u['name']!,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Text('Imejl: ${u['email']}'),
          Text('Telefon: ${u['phone']!.isEmpty ? 'Nije unet' : u['phone']}'),
          Text('Datum registracije: ${u['registeredAt']!.split('T').first}'),
          Text('Uloga: ${u['role'] == 'admin' ? 'Administrator' : 'Korisnik'}'),
          Text('Status: ${u['status']}'),
          const SizedBox(height: 16),
          if (widget.email != AuthService.currentUser?['email'])
            OutlinedButton(
              onPressed: () async {
                if (!await confirmAdmin(
                  context,
                  blocked ? 'Odblokiraj nalog' : 'Blokiraj nalog',
                  '${blocked ? 'Odblokirati' : 'Blokirati'} nalog ${u['email']}?',
                )) {
                  return;
                }
                if (!context.mounted) return;
                await firebaseAction(
                  context,
                  () => AuthService.setBlocked(widget.email, !blocked),
                );
                if (mounted) setState(() {});
              },
              child: Text(blocked ? 'Odblokiraj nalog' : 'Blokiraj nalog'),
            ),
          const SizedBox(height: 24),
          const Text(
            'Istorija rezervacija',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          for (final entry in NotificationService.instance.bookings.where(
            (e) => e.$1 == (u['uid'] ?? widget.email),
          ))
            reservationTile(context, entry),
          if (!NotificationService.instance.bookings.any(
            (e) => e.$1 == (u['uid'] ?? widget.email),
          ))
            const Text('Korisnik nema rezervacija.'),
        ],
      ),
    );
  }
}

Widget reservationTile(BuildContext context, (String, Booking) entry) {
  final b = entry.$2;
  return Card(
    child: ListTile(
      title: Text('${b.reference} · ${b.status}'),
      subtitle: Text(
        '${b.passengers.map((p) => '${p['first']} ${p['last']}').join(', ')}\n${AuthService.users.where((u) => u['uid'] == entry.$1).firstOrNull?['email'] ?? entry.$1}\n${b.route}\n${b.dateLabel} · ${b.seats.values.join(', ')} · ${b.total} €',
      ),
      isThreeLine: true,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => adminOpen(context, AdminReservationDetails(booking: b)),
    ),
  );
}

class AdminReservationsScreen extends StatefulWidget {
  const AdminReservationsScreen({super.key});
  @override
  State<AdminReservationsScreen> createState() =>
      _AdminReservationsScreenState();
}

class _AdminReservationsScreenState extends State<AdminReservationsScreen> {
  String query = '';
  @override
  Widget build(BuildContext context) => AdminPage(
    title: 'Upravljanje rezervacijama',
    child: ListenableBuilder(
      listenable: NotificationService.instance,
      builder: (context, _) {
        final list = NotificationService.instance.bookings
            .where(
              (e) =>
                  '${e.$1} ${e.$2.reference} ${e.$2.route} ${e.$2.passengers}'
                      .toLowerCase()
                      .contains(query.toLowerCase()),
            )
            .toList();
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextField(
              decoration: const InputDecoration(
                labelText: 'Pretraži rezervacije',
              ),
              onChanged: (v) => setState(() => query = v),
            ),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Nema rezervacija.'),
              ),
            for (final entry in list) reservationTile(context, entry),
          ],
        );
      },
    ),
  );
}

class AdminReservationDetails extends StatelessWidget {
  final Booking booking;
  const AdminReservationDetails({super.key, required this.booking});
  @override
  Widget build(BuildContext context) => AdminPage(
    title: 'Detalji rezervacije',
    child: ListenableBuilder(
      listenable: NotificationService.instance,
      builder: (context, _) {
        final b =
            NotificationService.instance.bookings
                .where((entry) => entry.$2.reference == booking.reference)
                .firstOrNull
                ?.$2 ??
            booking;
        final canCancel = NotificationService.instance.canCancelBooking(b);
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              b.reference!,
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            ),
            Text('Status rezervacije: ${b.status}'),
            Text('Plaćanje: ${b.paymentLabel}'),
            Text('${b.flight.number} · ${b.route}'),
            Text('${b.dateLabel} · ${b.flight.departure}–${b.flight.arrival}'),
            Text(
              'Tarifa: ${['Osnovna', 'Standard', 'Fleksibilna'][b.fare]} · ${b.cabin}',
            ),
            Text(
              'Dodatne usluge: ${b.extras.isEmpty ? 'Bez dodataka' : b.extras.map((i) => ['Dodatni prtljag', 'Prioritetno ukrcavanje', 'Putno osiguranje', 'Obrok tokom leta'][i]).join(', ')}',
            ),
            Text('Ukupno: ${b.total} €'),
            const SizedBox(height: 16),
            for (var i = 0; i < b.passengers.length; i++) ...[
              Text(
                '${b.passengers[i]['first']} ${b.passengers[i]['last']} · Sedište ${b.seats[i] ?? 'U krilu odrasle osobe'}',
              ),
              for (final field in [
                ('birth', 'Datum rođenja'),
                ('nationality', 'Državljanstvo'),
                ('passport', 'Broj pasoša'),
                ('email', 'Imejl'),
                ('phone', 'Telefon'),
              ])
                if (b.passengers[i][field.$1]?.isNotEmpty ?? false)
                  Text('${field.$2}: ${b.passengers[i][field.$1]}'),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () => adminOpen(context, ReservationScreen(b: b)),
              child: const Text('Pregledaj podatke putovanja'),
            ),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: b.status == 'Otkazana' || b.status == 'Potvrđena'
                      ? null
                      : () => firebaseAction(
                          context,
                          () => NotificationService.instance.setBookingStatus(
                            b,
                            'Potvrđena',
                          ),
                        ),
                  child: const Text('Potvrdi rezervaciju'),
                ),
                OutlinedButton(
                  onPressed: !canCancel
                      ? null
                      : () async {
                          if (!await confirmAdmin(
                            context,
                            'Otkaži rezervaciju',
                            'Otkazati ${b.reference}? Sedišta će ponovo biti dostupna.',
                          )) {
                            return;
                          }
                          if (context.mounted) {
                            await firebaseAction(
                              context,
                              () => NotificationService.instance
                                  .setBookingStatus(b, 'Otkazana'),
                            );
                          }
                        },
                  child: const Text('Otkaži rezervaciju'),
                ),
              ],
            ),
            const SizedBox(height: 24),
            const Text(
              'Istorija promena',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            for (final event in b.history.reversed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(event),
              ),
          ],
        );
      },
    ),
  );
}
