part of '../booking_screens.dart';

class ResultsScreen extends StatefulWidget {
  final Booking b;
  final bool returning;
  const ResultsScreen({super.key, required this.b, this.returning = false});
  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  bool direct = false, cheap = false;
  bool savingFavorite = false;
  String airline = 'Sve aviokompanije', sort = 'Najniža cena';
  late DateTime firstDate = selectedDate;
  DateTime get selectedDate =>
      widget.returning ? widget.b.returnDate! : widget.b.date;
  String get origin =>
      widget.returning ? widget.b.destination : widget.b.origin;
  String get destination =>
      widget.returning ? widget.b.origin : widget.b.destination;

  void selectDate(DateTime date) {
    final b = widget.b;
    setState(() {
      if (widget.returning) {
        b.returnDate = date;
        b.returnFlight = null;
        b.returnSeats.clear();
      } else {
        b.date = date;
      }
    });
    b.update();
  }

  Future<void> changeReturnDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: widget.b.date,
      lastDate: DateUtils.addDaysToDate(
        selectedDate.isAfter(widget.b.date) ? selectedDate : widget.b.date,
        365,
      ),
    );
    if (date == null || !mounted) return;
    firstDate = date;
    selectDate(date);
  }

  Iterable<Flight> availableFlights(DateTime date) {
    final b = widget.b;
    return flights.where(
      (f) =>
          (!direct || f.direct) &&
          f.origin == origin &&
          f.destination == destination &&
          (!widget.returning || b.canTakeReturn(f, date)) &&
          (f.date == null || DateUtils.isSameDay(f.date, date)) &&
          f.status != 'Otkazan' &&
          f.status != 'Završen' &&
          NotificationService.instance.availableSeats(f, date) >= b.seatCount &&
          (!cheap || f.price <= 110) &&
          (airline == 'Sve aviokompanije' || f.airline == airline),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      AuthService.changes,
      CatalogService.instance,
      NotificationService.instance,
    ]),
    builder: (context, _) => _results(context),
  );

  Widget _results(BuildContext context) {
    final b = widget.b;
    final lists = SessionLists.instance;
    final result = availableFlights(selectedDate).toList()
      ..sort(
        (a, c) => sort == 'Najniža cena'
            ? a.price.compareTo(c.price)
            : a.departure.compareTo(c.departure),
      );
    return BookingPage(
      b: b,
      title: widget.returning
          ? '${origin.split(' (').first} → ${destination.split(' (').first}'
          : b.route,
      step: 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.returning) ...[
            small('Izaberite povratni let · ${b.count} putnika'),
            TextButton(
              onPressed: changeReturnDate,
              child: const Text('Promeni datum povratka'),
            ),
          ] else
            small(
              '${b.dateLabel} · ${b.count} putnika${b.roundTrip ? '' : ' · ${b.cabin}'}',
            ),
          if (b.roundTrip && !widget.returning)
            spaced(
              small(
                'Povratak: ${b.returnDate!.day}.${b.returnDate!.month}.${b.returnDate!.year}.',
              ),
            ),
          const SizedBox(height: 20),
          SizedBox(
            height: 100,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: 5,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final d = firstDate.add(Duration(days: i));
                final selected = DateUtils.isSameDay(selectedDate, d);
                int? lowestPrice;
                for (final flight in availableFlights(d)) {
                  if (lowestPrice == null || flight.price < lowestPrice) {
                    lowestPrice = flight.price;
                  }
                }
                return InkWell(
                  onTap: () {
                    if (!widget.returning &&
                        b.roundTrip &&
                        DateUtils.dateOnly(b.returnDate!)
                            .isBefore(DateUtils.dateOnly(d))) {
                      message(context, 'Polazak mora biti pre povratka.');
                      return;
                    }
                    selectDate(d);
                  },
                  child: Container(
                    width: 77,
                    decoration: BoxDecoration(
                      color: selected ? green : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${d.day}.${d.month}.',
                          style: TextStyle(
                            color: selected ? Colors.white70 : muted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              lowestPrice == null
                                  ? 'Nema letova'
                                  : 'od $lowestPrice €',
                              style: TextStyle(
                                color: selected ? Colors.white : green,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 20),
          panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.tune_rounded, size: 19, color: green),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Filteri',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: green,
                        ),
                      ),
                    ),
                    if (direct || cheap || airline != 'Sve aviokompanije')
                      TextButton(
                        onPressed: () => setState(() {
                          direct = false;
                          cheap = false;
                          airline = 'Sve aviokompanije';
                        }),
                        child: const Text(
                          'Poništi',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 10,
                  children: [
                    FilterChip(
                      label: const Text(
                        'Bez presedanja',
                        style: TextStyle(fontSize: 12),
                      ),
                      selected: direct,
                      onSelected: (v) => setState(() => direct = v),
                      selectedColor: const Color(0xFFE7EFE7),
                      backgroundColor: const Color(0xFFF7F9F5),
                      side: BorderSide(
                        color: direct ? green : const Color(0xFFE2E8DF),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 8,
                      ),
                    ),
                    FilterChip(
                      label: const Text(
                        'Do 110 €',
                        style: TextStyle(fontSize: 12),
                      ),
                      selected: cheap,
                      onSelected: (v) => setState(() => cheap = v),
                      selectedColor: const Color(0xFFE7EFE7),
                      backgroundColor: const Color(0xFFF7F9F5),
                      side: BorderSide(
                        color: cheap ? green : const Color(0xFFE2E8DF),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 8,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                labeledField(
                  'Aviokompanija',
                  DropdownButtonFormField<String>(
                    key: ValueKey(airline),
                    isExpanded: true,
                    initialValue: airline,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(fontSize: 14, color: green),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(
                        Icons.flight_outlined,
                        size: 19,
                        color: green,
                      ),
                    ),
                    items:
                        [
                              'Sve aviokompanije',
                              ...flights.map((f) => f.airline).toSet(),
                            ]
                            .map(
                              (v) => DropdownMenuItem(value: v, child: Text(v)),
                            )
                            .toList(),
                    onChanged: (v) => setState(() => airline = v!),
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              Expanded(child: small('${result.length} dostupnih letova')),
              DropdownButton<String>(
                value: sort,
                underline: const SizedBox(),
                items: ['Najniža cena', 'Vreme polaska']
                    .map(
                      (v) => DropdownMenuItem(
                        value: v,
                        child: Text(v, style: const TextStyle(fontSize: 12)),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => sort = v!),
              ),
            ],
          ),
          small('Demonstracioni red letenja i cene.'),
          const SizedBox(height: 12),
          if (result.isEmpty)
            panel(
              Text(
                widget.returning
                    ? 'Nema letova'
                    : 'Nema letova za izabrane filtere. Promenite kriterijume.',
              ),
            ),
          for (final f in result)
            InkWell(
              onTap: () {
                if (widget.returning) {
                  b.returnFlight = f;
                  b.returnSeats.clear();
                } else {
                  if (b.reference != null) {
                    b.reference = null;
                    b.bookedTotal = null;
                  }
                  b.flight = f;
                  b.fare = 0;
                  b.seats.clear();
                  b.returnFlight = null;
                  b.returnSeats.clear();
                }
                b.update();
                open(
                  context,
                  b.roundTrip && !widget.returning
                      ? ResultsScreen(b: b, returning: true)
                      : DetailsScreen(b: b),
                );
              },
              child: panel(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: cream,
                          child: Icon(Icons.flight, color: green),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            f.airline,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (AuthService.currentUser != null)
                          IconButton(
                            tooltip: lists.isFavorite(f, selectedDate)
                                ? 'Ukloni iz omiljenih'
                                : 'Sačuvaj let',
                            onPressed: savingFavorite
                                ? null
                                : () async {
                                    setState(() => savingFavorite = true);
                                    await firebaseAction(
                                      context,
                                      () =>
                                          lists.toggleFavorite(f, selectedDate),
                                    );
                                    if (mounted) {
                                      setState(() => savingFavorite = false);
                                    }
                                  },
                            icon: Icon(
                              lists.isFavorite(f, selectedDate)
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                              color: green,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    flightTimes(b, f, selectedDate),
                    small(
                      '${f.isDemoSchedule ? 'Demonstracioni let · ' : ''}'
                      '${f.status} · Slobodna sedišta: ${NotificationService.instance.availableSeats(f, selectedDate)}',
                    ),
                    const SizedBox(height: 18),
                    const Divider(),
                    Row(
                      children: [
                        Expanded(
                          child: f.price == 89
                              ? const Text(
                                  'Najbolja cena',
                                  style: TextStyle(color: green, fontSize: 12),
                                )
                              : small('Cena po putniku'),
                        ),
                        Text(
                          '${f.price} €',
                          style: const TextStyle(
                            fontSize: 27,
                            fontWeight: FontWeight.w600,
                            color: green,
                          ),
                        ),
                        const Icon(Icons.chevron_right, color: green),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Widget flightTimes(Booking b, Flight f, DateTime day) => Row(
  mainAxisAlignment: MainAxisAlignment.spaceBetween,
  children: [
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          f.departure,
          style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w500),
        ),
        small(b.code(f.origin)),
      ],
    ),
    Flexible(
      child: Column(
        children: [
          small(f.duration),
          const SizedBox(
            width: 100,
            child: Row(
              children: [
                Expanded(child: Divider()),
                Icon(Icons.flight, size: 18, color: green),
                Expanded(child: Divider()),
              ],
            ),
          ),
          small(f.direct ? 'Direktan' : '1 presedanje'),
        ],
      ),
    ),
    Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          f.arrivalLabel(day),
          style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w500),
        ),
        small(b.code(f.destination)),
      ],
    ),
  ],
);
