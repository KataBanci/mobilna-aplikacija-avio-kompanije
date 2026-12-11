import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/auth_service.dart';
import '../widgets/firebase_action.dart';
import 'booking_screens.dart' show validatePhone;

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: children,
          ),
        ),
      ),
    ),
  );
}

class PersonalDetailsPage extends StatelessWidget {
  const PersonalDetailsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = AuthService.currentUser!;
    return _ProfileForm(
      title: 'Lični podaci',
      fields: [user['name']!, AuthService.phone],
      labels: const ['Ime i prezime', 'Broj telefona'],
      email: user['email'],
      onSave: (values) =>
          AuthService.updatePersonalDetails(values[0], values[1]),
    );
  }
}

class _ProfileForm extends StatefulWidget {
  const _ProfileForm({
    required this.title,
    required this.fields,
    required this.labels,
    required this.onSave,
    this.email,
  });

  final String title;
  final List<String> fields;
  final List<String> labels;
  final Future<void> Function(List<String>) onSave;
  final String? email;

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  final _form = GlobalKey<FormState>();
  bool _saving = false;
  late final _values = List<String>.of(widget.fields);

  Future<void> _changeEmail() async {
    var email = '';
    var password = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Promena imejl adrese'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Novi imejl'),
              onChanged: (value) => email = value,
            ),
            const SizedBox(height: 12),
            TextField(
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Trenutna lozinka'),
              onChanged: (value) => password = value,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Otkaži'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Pošalji potvrdu'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _saving = true);
    final sent = await firebaseAction(
      context,
      () => AuthService.changeEmail(email, password),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (sent) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Potvrdite novu adresu putem imejla, pa se ponovo prijavite.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ProfilePage(
    title: widget.title,
    children: [
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.email case final email?) ...[
              InputDecorator(
                decoration: const InputDecoration(labelText: 'Imejl'),
                child: Text(email),
              ),
              TextButton(
                onPressed: _saving ? null : _changeEmail,
                child: const Text('Promeni imejl'),
              ),
              const SizedBox(height: 16),
            ],
            for (var i = 0; i < _values.length; i++) ...[
              TextFormField(
                initialValue: _values[i],
                decoration: InputDecoration(labelText: widget.labels[i]),
                keyboardType: widget.email != null && i == 1
                    ? TextInputType.phone
                    : TextInputType.name,
                validator: (value) {
                  final text = value!.trim();
                  if (widget.email != null && i == 1) {
                    return text.isEmpty ? null : validatePhone(text);
                  }
                  if (text.isEmpty) {
                    return 'Unesite ${widget.labels[i].toLowerCase()}.';
                  }
                  return null;
                },
                onSaved: (value) => _values[i] = value!.trim(),
              ),
              const SizedBox(height: 16),
            ],
            if (_saving) const LinearProgressIndicator(),
            FilledButton(
              onPressed: _saving
                  ? null
                  : () async {
                      if (!_form.currentState!.validate()) return;
                      _form.currentState!.save();
                      setState(() => _saving = true);
                      final saved = await firebaseAction(
                        context,
                        () => widget.onSave(_values),
                      );
                      if (!mounted) return;
                      setState(() => _saving = false);
                      if (saved && context.mounted) {
                        Navigator.pop(context, true);
                      }
                    },
              child: const Text('Sačuvaj'),
            ),
          ],
        ),
      ),
    ],
  );
}

class SavedPassengersPage extends StatefulWidget {
  const SavedPassengersPage({super.key});

  @override
  State<SavedPassengersPage> createState() => _SavedPassengersPageState();
}

class _SavedPassengersPageState extends State<SavedPassengersPage> {
  final _passengers = List<Map<String, String>>.of(AuthService.savedPassengers);
  bool _removing = false;

  Future<void> _edit([int? index]) async {
    final passenger = index == null ? null : _passengers[index];
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _ProfileForm(
          title: index == null ? 'Dodaj putnika' : 'Izmeni putnika',
          fields: [passenger?['first'] ?? '', passenger?['last'] ?? ''],
          labels: const ['Ime', 'Prezime'],
          onSave: (values) async {
            final updated = List<Map<String, String>>.of(_passengers);
            final entry = {'first': values[0], 'last': values[1]};
            if (index == null) {
              updated.add(entry);
            } else {
              updated[index] = entry;
            }
            await AuthService.savePassengers(updated);
            _passengers
              ..clear()
              ..addAll(updated);
          },
        ),
      ),
    );
    if (mounted && saved == true) setState(() {});
  }

  Future<void> _remove(int index) async {
    if (_removing) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ukloniti putnika?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Otkaži'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ukloni'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _removing = true);
    final updated = List<Map<String, String>>.of(_passengers)..removeAt(index);
    final saved = await firebaseAction(
      context,
      () => AuthService.savePassengers(updated),
    );
    if (!mounted) return;
    setState(() {
      _removing = false;
      if (saved) {
        _passengers
          ..clear()
          ..addAll(updated);
      }
    });
  }

  @override
  Widget build(BuildContext context) => ProfilePage(
    title: 'Sačuvani putnici',
    children: [
      if (_passengers.isEmpty) const Text('Još nema sačuvanih putnika.'),
      for (var i = 0; i < _passengers.length; i++)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.person_outline),
          title: Text('${_passengers[i]['first']} ${_passengers[i]['last']}'),
          onTap: _removing ? null : () => _edit(i),
          trailing: IconButton(
            tooltip: 'Ukloni putnika',
            onPressed: _removing ? null : () => _remove(i),
            icon: const Icon(Icons.delete_outline),
          ),
        ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: _removing ? null : () => _edit(),
        icon: const Icon(Icons.person_add_outlined),
        label: const Text('Dodaj putnika'),
      ),
    ],
  );
}

class PaymentMethodsPage extends StatefulWidget {
  const PaymentMethodsPage({super.key});

  @override
  State<PaymentMethodsPage> createState() => _PaymentMethodsPageState();
}

class _PaymentMethodsPageState extends State<PaymentMethodsPage> {
  bool saving = false;
  @override
  Widget build(BuildContext context) => ProfilePage(
    title: 'Načini plaćanja',
    children: [
      const Text('Izaberite podrazumevani način probnog plaćanja.'),
      const SizedBox(height: 12),
      if (saving) const LinearProgressIndicator(),
      RadioGroup<String>(
        groupValue: AuthService.preferredPaymentMethod,
        onChanged: (method) async {
          if (method == null || saving) return;
          setState(() => saving = true);
          await firebaseAction(
            context,
            () => AuthService.setPreferredPaymentMethod(method),
          );
          if (mounted) setState(() => saving = false);
        },
        child: Column(
          children: [
            for (final method in AuthService.paymentMethods)
              RadioListTile<String>(value: method, title: Text(method)),
          ],
        ),
      ),
    ],
  );
}

class HelpCenterPage extends StatelessWidget {
  const HelpCenterPage({super.key});

  static const _exampleEmail = 'podrska@airvista.example';
  static const _supportEmail = String.fromEnvironment('AIRVISTA_SUPPORT_EMAIL');

  Future<void> _openSupportEmail(BuildContext context) async {
    final subject = Uri.encodeComponent('AirVista – Korisnička podrška');
    final email = Uri(
      scheme: 'mailto',
      path: _supportEmail,
      query: 'subject=$subject',
    );
    try {
      if (await launchUrl(email, mode: LaunchMode.externalApplication)) return;
    } on PlatformException {
      // Show the same feedback when the device cannot open an email client.
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Aplikacija za e-poštu nije dostupna.')),
    );
  }

  static const _questions = [
    (
      'Kako da pronađem odgovarajući let?',
      'Unesite mesto polaska, odredište, datum putovanja i broj putnika. Nakon pokretanja pretrage prikazaće se dostupni letovi i njihove cene.',
    ),
    (
      'Kako da rezervišem let?',
      'Prijavite se i izaberite željeni let. Unesite podatke o putnicima, odaberite sedišta i potvrdite rezervaciju.',
    ),
    (
      'Gde mogu da pronađem svoju rezervaciju?',
      'Nakon prijave otvorite karticu „Putovanja“. Pronađite željeno putovanje i izaberite „Pregledaj rezervaciju“.',
    ),
    (
      'Kako da izaberem sedište?',
      'Tokom procesa rezervacije prikazuje se raspored sedišta u avionu. Izaberite željeno slobodno sedište i nastavite sa rezervacijom.',
    ),
    (
      'Kako funkcioniše plaćanje?',
      'Nakon unosa podataka o putnicima i izbora sedišta prikazuje se ukupna cena rezervacije. Plaćanje je demonstraciono i nema naplate. Koristite samo probne podatke.',
    ),
    (
      'Kako da ponovo upotrebim podatke putnika?',
      'U profilu otvorite „Sačuvani putnici“ i dodajte ime i prezime putnika. Pri unosu podataka za novu rezervaciju izaberite „Izaberi sačuvanog putnika“.',
    ),
    (
      'Gde mogu da vidim informacije o prtljagu?',
      'Informacije o prtljagu možete pronaći u detaljima izabranog leta.',
    ),
    (
      'Da li mogu da pretražujem letove bez registracije?',
      'Da. Pretraga i pregled dostupnih letova mogući su bez registracije, dok je za rezervaciju potrebno prijaviti se na korisnički nalog.',
    ),
    (
      'Kako da promenim podatke na svom profilu?',
      'Otvorite karticu „Profil“ i izaberite „Lični podaci“. Tu možete da izmenite ime, prezime i broj telefona ili promenite imejl adresu.',
    ),
    (
      'Šta da radim ako zaboravim lozinku?',
      'Na ekranu za prijavu unesite imejl adresu i izaberite „Zaboravljena lozinka“. Ako nalog postoji, stići će vam imejl sa uputstvima za promenu lozinke.',
    ),
    (
      'Kako da ostavim recenziju destinacije?',
      'Prijavite se i otvorite željenu destinaciju. U odeljku „Ocene i recenzije“ izaberite broj zvezdica, po želji unesite komentar i pritisnite „Sačuvaj ocenu“.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasSupportEmail =
        _supportEmail.isNotEmpty &&
        !_supportEmail.toLowerCase().endsWith('.example');
    return ProfilePage(
      title: 'Centar za pomoć',
      children: [
        Text('Često postavljana pitanja', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text(
          'Pronađite odgovore na najčešća pitanja o korišćenju aplikacije AirVista.',
        ),
        const SizedBox(height: 24),
        for (final (question, answer) in _questions)
          Card.outlined(
            margin: const EdgeInsets.only(bottom: 8),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              key: PageStorageKey(question),
              title: Text(question),
              expandedAlignment: Alignment.centerLeft,
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [Text(answer)],
            ),
          ),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: theme.colorScheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.support_agent, color: theme.colorScheme.primary),
                const SizedBox(height: 12),
                Text(
                  'Potrebna vam je dodatna pomoć?',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                const Text(
                  'Za sva pitanja u vezi sa letovima, rezervacijama i korisničkim nalogom, kontaktirajte naš tim za podršku.',
                ),
                const SizedBox(height: 16),
                InkWell(
                  onTap: hasSupportEmail
                      ? () => _openSupportEmail(context)
                      : null,
                  child: Row(
                    children: [
                      Icon(
                        Icons.email_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          hasSupportEmail ? _supportEmail : _exampleEmail,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(Icons.schedule, color: theme.colorScheme.primary),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text('Ponedeljak – petak, 08:00–20:00.'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
