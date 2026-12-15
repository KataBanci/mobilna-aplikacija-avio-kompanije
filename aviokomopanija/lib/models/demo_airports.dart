import 'dart:math' as math;

import 'city.dart';

typedef DemoAirport = ({String code, double lat, double lon, String zone});

const _airportData = <String, (String, double, double, String)>{
  'Beograd': ('BEG', 44.82, 20.31, 'Europe/Belgrade'),
  'Pariz': ('CDG', 49.01, 2.55, 'Europe/Paris'),
  'Peking': ('PEK', 40.07, 116.60, 'Asia/Shanghai'),
  'Rim': ('FCO', 41.80, 12.25, 'Europe/Rome'),
  'Barselona': ('BCN', 41.30, 2.08, 'Europe/Madrid'),
  'Amsterdam': ('AMS', 52.31, 4.77, 'Europe/Amsterdam'),
  'Atina': ('ATH', 37.94, 23.94, 'Europe/Athens'),
  'Bangkok': ('BKK', 13.69, 100.75, 'Asia/Bangkok'),
  'Berlin': ('BER', 52.37, 13.50, 'Europe/Berlin'),
  'Brisel': ('BRU', 50.90, 4.48, 'Europe/Brussels'),
  'Budimpešta': ('BUD', 47.44, 19.26, 'Europe/Budapest'),
  'Kopenhagen': ('CPH', 55.62, 12.66, 'Europe/Copenhagen'),
  'Dubai': ('DXB', 25.25, 55.36, 'Asia/Dubai'),
  'Dablin': ('DUB', 53.42, -6.27, 'Europe/Dublin'),
  'Edinburg': ('EDI', 55.95, -3.37, 'Europe/London'),
  'Helsinki': ('HEL', 60.32, 24.96, 'Europe/Helsinki'),
  'Hongkong': ('HKG', 22.31, 113.92, 'Asia/Hong_Kong'),
  'Istanbul': ('IST', 41.28, 28.75, 'Europe/Istanbul'),
  'Lisabon': ('LIS', 38.77, -9.14, 'Europe/Lisbon'),
  'London': ('LHR', 51.47, -0.45, 'Europe/London'),
  'Madrid': ('MAD', 40.47, -3.56, 'Europe/Madrid'),
  'Milano': ('MXP', 45.63, 8.72, 'Europe/Rome'),
  'Njujork': ('JFK', 40.64, -73.78, 'America/New_York'),
  'Oslo': ('OSL', 60.19, 11.10, 'Europe/Oslo'),
  'Prag': ('PRG', 50.10, 14.26, 'Europe/Prague'),
  'Rejkjavik': ('KEF', 63.99, -22.62, 'Atlantic/Reykjavik'),
  'San Francisko': ('SFO', 37.62, -122.38, 'America/Los_Angeles'),
  'Singapur': ('SIN', 1.36, 103.99, 'Asia/Singapore'),
  'Stokholm': ('ARN', 59.65, 17.95, 'Europe/Stockholm'),
  'Sidnej': ('SYD', -33.95, 151.18, 'Australia/Sydney'),
  'Tokio': ('HND', 35.55, 139.78, 'Asia/Tokyo'),
  'Venecija': ('VCE', 45.51, 12.35, 'Europe/Rome'),
  'Beč': ('VIE', 48.11, 16.57, 'Europe/Vienna'),
  'Cirih': ('ZRH', 47.46, 8.55, 'Europe/Zurich'),
};

final _airportsByCode = {
  for (final (code, lat, lon, zone) in _airportData.values)
    code: (code: code, lat: lat, lon: lon, zone: zone),
};
final _airportCode = RegExp(r'\(([A-Za-z]{3})\)\s*$');

String? airportCode(String label) =>
    _airportCode.firstMatch(label)?.group(1)?.toUpperCase();

DemoAirport? demoAirport(City city) {
  final code = airportCode(city.airport) ?? _airportData[city.name]?.$1;
  if (code == null) return null;
  final parts = city.timezone.split(';').map((part) => part.trim()).toList();
  if (parts.length == 3) {
    final lat = double.tryParse(parts[1]);
    final lon = double.tryParse(parts[2]);
    if (lat != null &&
        lat.isFinite &&
        lat.abs() <= 90 &&
        lon != null &&
        lon.isFinite &&
        lon.abs() <= 180 &&
        _standardOffset(parts[0]) != null) {
      return (code: code, lat: lat, lon: lon, zone: parts[0]);
    }
    return null;
  }
  return _airportsByCode[code];
}

String? demoZone(String label) {
  final code = airportCode(label);
  if (code == null) return null;
  for (final city in cities) {
    if (airportCode(city.airport) == code) {
      return demoAirport(city)?.zone ?? _airportsByCode[code]?.zone;
    }
  }
  return _airportsByCode[code]?.zone;
}

Iterable<DemoAirport> get demoHubs => [
  for (final code in [
    'AMS',
    'CDG',
    'LHR',
    'IST',
    'DXB',
    'SIN',
    'HND',
    'JFK',
    'SFO',
  ])
    _airportsByCode[code]!,
];

double distanceKm(DemoAirport a, DemoAirport b) {
  const radians = math.pi / 180;
  final latitude = (a.lat - b.lat) * radians / 2;
  final longitude = (a.lon - b.lon) * radians / 2;
  final h =
      math.pow(math.sin(latitude), 2) +
      math.cos(a.lat * radians) *
          math.cos(b.lat * radians) *
          math.pow(math.sin(longitude), 2);
  return 12742 * math.asin(math.sqrt(h.clamp(0, 1)));
}

const _europeWest = {'Europe/London', 'Europe/Dublin', 'Europe/Lisbon'};
const _europeEast = {'Europe/Athens', 'Europe/Helsinki'};
const _europeCentral = {
  'Europe/Belgrade',
  'Europe/Paris',
  'Europe/Rome',
  'Europe/Madrid',
  'Europe/Amsterdam',
  'Europe/Berlin',
  'Europe/Brussels',
  'Europe/Budapest',
  'Europe/Copenhagen',
  'Europe/Oslo',
  'Europe/Prague',
  'Europe/Stockholm',
  'Europe/Vienna',
  'Europe/Zurich',
};

int? _standardOffset(String zone) {
  if (_europeWest.contains(zone)) return 0;
  if (_europeCentral.contains(zone)) return 60;
  if (_europeEast.contains(zone)) return 120;
  return switch (zone) {
    'Atlantic/Reykjavik' || 'UTC' => 0,
    'Europe/Istanbul' => 180,
    'Asia/Dubai' => 240,
    'Asia/Bangkok' => 420,
    'Asia/Hong_Kong' || 'Asia/Singapore' || 'Asia/Shanghai' => 480,
    'Asia/Tokyo' => 540,
    'America/New_York' => -300,
    'America/Los_Angeles' => -480,
    'Australia/Sydney' => 600,
    _ => _fixedOffset(zone),
  };
}

int? _fixedOffset(String zone) {
  final match = RegExp(r'^UTC([+-])(0\d|1[0-4]):([0-5]\d)$').firstMatch(zone);
  if (match == null) return null;
  final minutes = int.parse(match[2]!) * 60 + int.parse(match[3]!);
  return minutes <= 840 ? (match[1] == '-' ? -minutes : minutes) : null;
}

DateTime _sunday(int year, int month, {int occurrence = 1}) {
  final first = DateTime.utc(year, month);
  return first.add(
    Duration(days: (7 - first.weekday) % 7 + (occurrence - 1) * 7),
  );
}

DateTime _lastSunday(int year, int month) {
  final last = DateTime.utc(year, month + 1, 0);
  return last.subtract(Duration(days: last.weekday % 7));
}

bool _summerTime(String zone, DateTime utc, int standardOffset) {
  final year = utc.year;
  if (_europeWest.contains(zone) ||
      _europeCentral.contains(zone) ||
      _europeEast.contains(zone)) {
    const transitionHour = Duration(hours: 1);
    return !utc.isBefore(_lastSunday(year, 3).add(transitionHour)) &&
        utc.isBefore(_lastSunday(year, 10).add(transitionHour));
  }
  if (zone == 'America/New_York' || zone == 'America/Los_Angeles') {
    final start = _sunday(
      year,
      3,
      occurrence: 2,
    ).add(Duration(minutes: 120 - standardOffset));
    final end = _sunday(year, 11).add(Duration(minutes: 60 - standardOffset));
    return !utc.isBefore(start) && utc.isBefore(end);
  }
  if (zone == 'Australia/Sydney') {
    final end = _sunday(year, 4).add(const Duration(hours: -8));
    final start = _sunday(year, 10).add(const Duration(hours: -8));
    return utc.isBefore(end) || !utc.isBefore(start);
  }
  return false;
}

// UTC DateTimes carry wall-clock values here so the device zone never enters
// route calculations. The generated departure slots avoid DST transition hours.
DateTime demoLocalTime(String zone, DateTime utc) {
  final standard = _standardOffset(zone)!;
  return utc.add(
    Duration(minutes: standard + (_summerTime(zone, utc, standard) ? 60 : 0)),
  );
}

DateTime demoDepartureUtc(String zone, DateTime day, int minutes) {
  final local = DateTime.utc(day.year, day.month, day.day, 0, minutes);
  final standard = local.subtract(Duration(minutes: _standardOffset(zone)!));
  final daylight = standard.subtract(const Duration(hours: 1));
  return demoLocalTime(zone, daylight) == local ? daylight : standard;
}

String demoClock(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
