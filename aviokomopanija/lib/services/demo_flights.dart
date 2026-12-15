import '../models/booking.dart';
import '../models/city.dart';
import '../models/demo_airports.dart';

class DemoFlightPlan {
  factory DemoFlightPlan.forCatalog(
    List<City> cities,
    Set<String> existingIds,
  ) {
    // Search always offers BEG, even when it has no destination page.
    return DemoFlightPlan([
      ...cities,
      if (cities.isNotEmpty &&
          !cities.any((city) => demoAirport(city)?.code == 'BEG'))
        const City(
          'Beograd',
          'Srbija',
          '',
          '',
          '',
          [],
          airport: 'Beograd (BEG)',
        ),
    ], existingIds);
  }

  DemoFlightPlan(List<City> cities, Set<String> existingIds)
    : cityCount = cities.length {
    final airports = <String, ({DemoAirport airport, String label})>{};
    final invalid = <String>[];
    for (final city in cities) {
      final airport = demoAirport(city);
      if (airport == null) {
        invalid.add(city.name);
        continue;
      }
      final label = '${city.name.trim()} (${airport.code})';
      if (airports.containsKey(airport.code) || label.length > 100) {
        invalid.add(city.name);
        continue;
      }
      airports[airport.code] = (airport: airport, label: label);
    }
    if (invalid.isNotEmpty) {
      throw StateError(
        'Proverite kod aerodroma, koordinate i vremensku zonu za: '
        '${invalid.join(', ')}.',
      );
    }
    final codes = airports.keys.toList()..sort();
    for (final from in codes) {
      for (final to in codes) {
        if (from == to) continue;
        for (var slot = 0; slot < flightsPerRoute; slot++) {
          final id = 'demo-v1-$from-$to-${slot + 1}';
          if (existingIds.contains(id)) continue;
          final origin = airports[from]!;
          final destination = airports[to]!;
          _pending.add(
            _flight(
              id,
              origin.airport,
              destination.airport,
              origin.label,
              destination.label,
              slot,
            ),
          );
        }
      }
    }
  }

  static const flightsPerRoute = 5;
  static const maxWritesPerRun = 10000;
  final int cityCount;
  int get routeCount => cityCount * (cityCount - 1);
  final _pending = <Flight>[];
  List<Flight> get pending => List.unmodifiable(_pending);
}

const _carriers = [
  ('Air Serbia', 'JU'),
  ('Air France', 'AF'),
  ('KLM', 'KL'),
  ('Turkish Airlines', 'TK'),
  ('Lufthansa', 'LH'),
];
const _regional = [
  ('Embraer E195', 118),
  ('Airbus A320', 180),
  ('Boeing 737-800', 189),
  ('Airbus A321', 220),
  ('Airbus A220-300', 145),
];
const _longHaul = [
  ('Airbus A350-900', 300),
  ('Boeing 787-9', 290),
  ('Boeing 777-200LR', 317),
  ('Airbus A330-900', 285),
  ('Boeing 787-10', 330),
];

Flight _flight(
  String id,
  DemoAirport from,
  DemoAirport to,
  String origin,
  String destination,
  int slot,
) {
  final distance = distanceKm(from, to);
  final direct = slot < 3;
  final seed = (from.code + to.code).codeUnits.fold(0, (a, b) => a * 31 + b);
  final (airline, prefix) = _carriers[(seed + slot) % _carriers.length];
  final candidates = [
    for (final hub in demoHubs)
      if (hub.code != from.code && hub.code != to.code)
        (distanceKm(from, hub), distanceKm(hub, to)),
  ]..sort((a, b) => (a.$1 + a.$2).compareTo(b.$1 + b.$2));
  final (first, second) = candidates[slot % 3];
  final flown = direct ? distance : first + second;
  final minutes = direct
      ? _flyingMinutes(distance) + slot * 8
      : _flyingMinutes(first) + _flyingMinutes(second) + 80 + (slot - 3) * 40;
  final longestLeg = direct ? distance : (first > second ? first : second);
  final (aircraft, capacity) = longestLeg >= 15000
      ? [('Airbus A350-900 ULR', 161), ('Boeing 777-200LR', 317)][slot % 2]
      : (longestLeg < 5500 ? _regional : _longHaul)[slot];
  final departure = [390, 615, 860, 1110, 1290][slot] + seed % 35;
  final price =
      (35 +
              flown * (flown < 2500 ? 0.065 : 0.055) +
              [0, 20, 42, 25, 50][slot] +
              seed % 12)
          .round();
  // The catalog keeps a representative arrival time. Booking computes the
  // actual local arrival from the selected departure day and elapsed time.
  final departureUtc = demoDepartureUtc(
    from.zone,
    DateTime.utc(2026, 1, 1),
    departure,
  );
  return Flight(
    airline,
    demoClock(DateTime.utc(2026, 1, 1, 0, departure)),
    demoClock(
      demoLocalTime(to.zone, departureUtc.add(Duration(minutes: minutes))),
    ),
    '${minutes ~/ 60} č ${minutes % 60} min',
    'DEMO $prefix ${from.code}-${to.code} ${slot + 1}',
    price,
    direct,
    origin: origin,
    destination: destination,
    aircraft: aircraft,
    capacity: capacity,
    id: id,
  );
}

int _flyingMinutes(double km) =>
    35 + (km / (km < 600 ? 650 : 830) * 60).round();
