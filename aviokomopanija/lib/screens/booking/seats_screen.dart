part of '../booking_screens.dart';

class SeatsScreen extends StatefulWidget {
  final Booking b;
  final bool returning, repairing;
  const SeatsScreen({
    super.key,
    required this.b,
    this.returning = false,
    this.repairing = false,
  });
  @override
  State<SeatsScreen> createState() => _SeatsScreenState();
}

class _SeatsScreenState extends State<SeatsScreen> {
  int passenger = 0;
  Map<int, String> get seats =>
      widget.returning ? widget.b.returnSeats : widget.b.seats;
  Flight get flight =>
      widget.returning ? widget.b.returnFlight! : widget.b.flight;

  Future<void> next() async {
    final b = widget.b;
    if (seats.length != b.seatCount) {
      message(context, 'Izaberite sedište za svakog putnika.');
      return;
    }
    if (!widget.returning &&
        b.selectedReturnFlight != null &&
        (!widget.repairing || b.returnSeats.length != b.seatCount)) {
      final completed = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) =>
              SeatsScreen(b: b, returning: true, repairing: widget.repairing),
        ),
      );
      if (!mounted || completed != true) return;
    }
    if (widget.repairing) {
      Navigator.pop(context, true);
    } else if (widget.returning || b.selectedReturnFlight == null) {
      open(context, ExtrasScreen(b: b));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      CatalogService.instance,
      NotificationService.instance,
    ]),
    builder: (context, _) => _seatMap(context),
  );

  Widget _seatMap(BuildContext context) {
    final b = widget.b;
    final date = widget.returning ? b.returnDate! : b.date;
    final route = widget.returning
        ? '${flight.origin.split(' (').first} → ${flight.destination.split(' (').first}'
        : b.route;
    final occupied = NotificationService.instance.occupiedSeats(
      b,
      returning: widget.returning,
    );
    final capacity =
        flights.where((f) => f.key == flight.key).firstOrNull?.capacity ??
        flight.capacity;
    return BookingPage(
      b: b,
      title: widget.returning ? 'Sedišta za povratni let' : 'Izaberite sedište',
      step: 4,
      bottom: action('Nastavi', next),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          spaced(
            small(
              '$route · ${flight.number}\n${dateLabel(date)} · ${flight.departure}',
            ),
          ),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              legend('Slobodno', const Color(0xFFEDF0EB)),
              legend('Izabrano', green),
              legend('Zauzeto', const Color(0xFFD4D0C6)),
              legend('Više prostora · 15 €', const Color(0xFFCBE2DB)),
            ],
          ),
          const SizedBox(height: 20),
          spaced(
            DropdownButtonFormField<int>(
              initialValue: passenger,
              decoration: const InputDecoration(labelText: 'Putnik'),
              items: List.generate(
                b.seatCount,
                (i) => DropdownMenuItem(
                  value: i,
                  child: Text(
                    '${b.passengers[i]['first']} ${b.passengers[i]['last']}',
                  ),
                ),
              ),
              onChanged: (v) => setState(() => passenger = v!),
            ),
          ),
          panel(
            Column(
              children: [
                const Icon(Icons.flight, size: 45, color: muted),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const SizedBox(width: 26),
                    for (final col in ['A', 'B', 'C', '', 'D', 'E', 'F'])
                      Expanded(child: Center(child: small(col))),
                  ],
                ),
                const SizedBox(height: 8),
                for (int row = 1; row <= (capacity / 6).ceil(); row++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: Row(
                      children: [
                        SizedBox(width: 26, child: small('$row')),
                        for (final col in ['A', 'B', 'C', '', 'D', 'E', 'F'])
                          Expanded(
                            child: col.isEmpty
                                ? const SizedBox()
                                : seat('$row$col', row, occupied, capacity),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sedište ${seats[passenger] ?? '—'}',
                  style: const TextStyle(
                    fontFamily: 'AirVistaSerif',
                    fontSize: 24,
                  ),
                ),
                small(
                  RegExp(r'^1[A-F]$').hasMatch(seats[passenger] ?? '')
                      ? 'Dodatni prostor za noge · 15 €'
                      : 'Standardno sedište · bez doplate',
                ),
                small('${seats.length} od ${b.seatCount} sedišta izabrano'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget legend(String text, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 5),
      small(text),
    ],
  );
  Widget seat(String id, int row, Set<String> occupied, int capacity) {
    final selected = seats.containsValue(id),
        taken =
            occupied.contains(id) ||
            (row - 1) * 6 + id.codeUnitAt(id.length - 1) - 64 > capacity;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Semantics(
        label: 'Sedište $id${taken ? ', zauzeto' : ''}',
        selected: selected,
        child: InkWell(
          onTap: taken
              ? null
              : () {
                  if (selected && seats[passenger] != id) {
                    message(
                      context,
                      'Sedište je već izabrano za drugog putnika.',
                    );
                    return;
                  }
                  setState(() => seats[passenger] = id);
                  widget.b.update();
                },
          child: Container(
            height: 35,
            decoration: BoxDecoration(
              color: selected
                  ? green
                  : taken
                  ? const Color(0xFFD4D0C6)
                  : row == 1
                  ? const Color(0xFFCBE2DB)
                  : const Color(0xFFEDF0EB),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Center(
              child: selected
                  ? const Icon(Icons.check, size: 16, color: Colors.white)
                  : taken
                  ? const Icon(Icons.close, size: 12, color: muted)
                  : Text(
                      id,
                      style: const TextStyle(fontSize: 10, color: green),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
