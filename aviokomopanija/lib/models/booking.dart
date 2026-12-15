import 'package:flutter/material.dart';

import 'demo_airports.dart';

class Flight {
  final String airline, departure, arrival, duration, number;
  final int price;
  final bool direct;
  final String origin, destination, aircraft, status;
  final DateTime? date, arrivalDate;
  final int capacity;
  final String? id;
  String get key => id ?? Uri.encodeComponent(number);
  const Flight(
    this.airline,
    this.departure,
    this.arrival,
    this.duration,
    this.number,
    this.price,
    this.direct, {
    this.origin = 'Beograd (BEG)',
    this.destination = 'Rim (FCO)',
    this.aircraft = 'Airbus A320',
    this.status = 'Zakazan',
    this.date,
    this.arrivalDate,
    this.capacity = 180,
    this.id,
  });

  bool get isDemoSchedule => date == null && key.startsWith('demo-v1-');

  DateTime? demoArrival(DateTime day) {
    if (!isDemoSchedule) return null;
    final fromZone = demoZone(origin);
    final toZone = demoZone(destination);
    final time = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(departure);
    final elapsed = RegExp(r'^(\d+) č (\d+) min$').firstMatch(duration);
    if (fromZone == null || toZone == null || time == null || elapsed == null) {
      return null;
    }
    final utc = demoDepartureUtc(
      fromZone,
      day,
      int.parse(time[1]!) * 60 + int.parse(time[2]!),
    );
    return demoLocalTime(
      toZone,
      utc.add(
        Duration(
          hours: int.parse(elapsed[1]!),
          minutes: int.parse(elapsed[2]!),
        ),
      ),
    );
  }

  String arrivalLabel(DateTime day) {
    final local = demoArrival(day);
    if (local == null) return arrival;
    final offset = DateTime.utc(
      local.year,
      local.month,
      local.day,
    ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
    return '${demoClock(local)}${offset == 0 ? '' : ' (${offset > 0 ? '+' : ''}$offset)'}';
  }

  bool hasSeat(String seat) {
    final match = RegExp(r'^([1-9][0-9]*)([A-F])$').firstMatch(seat);
    if (match == null) return false;
    final row = int.tryParse(match[1]!);
    return row != null &&
        row <= (capacity / 6).ceil() &&
        (row - 1) * 6 + match[2]!.codeUnitAt(0) - 64 <= capacity;
  }
}

const demoReturnFlights = [
  Flight(
    'Air Serbia',
    '11:20',
    '13:10',
    '1 č 50 min',
    'JU 531',
    105,
    true,
    origin: 'Rim (FCO)',
    destination: 'Beograd (BEG)',
  ),
  Flight(
    'Ryanair',
    '19:00',
    '20:50',
    '1 č 50 min',
    'FR 7942',
    120,
    true,
    origin: 'Rim (FCO)',
    destination: 'Beograd (BEG)',
  ),
];

final flights = [
  Flight('Air Serbia', '08:20', '10:15', '1 č 55 min', 'JU 530', 89, true),
  Flight('Ryanair', '14:35', '16:30', '1 č 55 min', 'FR 7941', 95, true),
  Flight('Wizz Air', '18:10', '20:05', '1 č 55 min', 'W6 4115', 109, true),
  Flight('Lufthansa', '12:45', '17:20', '4 č 35 min', 'LH 1407', 179, false),
  ...demoReturnFlights,
];

class Booking extends ChangeNotifier {
  int tab = 0;
  String origin = 'Beograd (BEG)', destination = 'Rim (FCO)';
  DateTime date = DateTime.now().add(const Duration(days: 14));
  DateTime? returnDate;
  bool roundTrip = false;
  int adults = 1, children = 0, infants = 0;
  String cabin = 'Ekonomska';
  Flight flight =
      flights.firstOrNull ?? const Flight('', '', '', '', '', 0, true);
  Flight? returnFlight;
  int fare = 0;
  final Set<int> extras = {};
  final Map<int, String> seats = {};
  final Map<int, String> returnSeats = {};
  final List<Map<String, String>> passengers = [];
  String? reference;
  String? reservationAttemptId;
  String? paymentMethod;
  String? flightStatus;
  String status = 'Potvrđena';
  String paymentStatus = '';
  String get paymentLabel => switch (paymentStatus) {
    'paid' => 'Plaćeno',
    'pending' => 'Čeka plaćanje',
    'processing' => 'Plaćanje u obradi',
    'failed' => 'Neuspešno plaćanje',
    'cancelled' => 'Otkazano',
    '' => 'Bez podataka o plaćanju',
    _ => paymentStatus,
  };
  int? bookedTotal;
  final List<String> history = [];
  int get count => adults + children + infants;
  int get seatCount => adults + children;
  static const fareSupplements = [0, 30, 60];
  int get farePrice => flight.price + fareSupplements[fare];
  int itineraryFare(int index) {
    final returning = selectedReturnFlight;
    final outbound = flight.price + fareSupplements[index];
    return returning == null
        ? outbound
        : outbound + returning.price + fareSupplements[index];
  }

  String fareName(int index) => (selectedReturnFlight != null
      ? ['Ekonomska', 'Biznis', 'Prva klasa']
      : ['Osnovni', 'Standardni', 'Fleksibilni'])[index];
  Flight? get selectedReturnFlight => roundTrip ? returnFlight : null;
  bool canTakeReturn(Flight returning, DateTime day) {
    final outboundDay = DateUtils.dateOnly(date);
    final demoArrival = flight.demoArrival(date);
    final arrivalDay = demoArrival != null
        ? DateUtils.dateOnly(demoArrival)
        : flight.date != null && flight.arrivalDate != null
        ? DateUtils.dateOnly(flight.arrivalDate!)
        : DateUtils.addDaysToDate(
            outboundDay,
            flight.arrival.compareTo(flight.departure) < 0 ? 1 : 0,
          );
    final returnDay = DateUtils.dateOnly(day);
    return returnDay.isAfter(arrivalDay) ||
        (returnDay == arrivalDay &&
            returning.departure.compareTo(
                  demoArrival == null ? flight.arrival : demoClock(demoArrival),
                ) >
                0);
  }

  Iterable<({Flight flight, DateTime date, Map<int, String> seats})>
  get segments sync* {
    yield (flight: flight, date: date, seats: seats);
    final returning = selectedReturnFlight;
    final day = returnDate;
    if (returning != null && day != null) {
      yield (flight: returning, date: day, seats: returnSeats);
    }
  }

  int get seatCost =>
      segments
          .expand((segment) => segment.seats.values)
          .where((s) => RegExp(r'^1[A-F]$').hasMatch(s))
          .length *
      15;
  int get extrasCost =>
      extras.fold<int>(0, (sum, i) => sum + [29, 12, 9, 11][i] * count);
  int get baseCost {
    final returning = selectedReturnFlight;
    if (returning != null) {
      return itineraryFare(fare) * count;
    }
    return (farePrice + (cabin == 'Biznis' ? 100 : 0)) *
        count *
        (roundTrip ? 2 : 1);
  }

  int get total => bookedTotal ?? baseCost + extrasCost + seatCost;
  String get route =>
      '${origin.split(' (').first} → ${destination.split(' (').first}';
  String code(String airport) => airport.split('(').last.replaceAll(')', '');
  String get dateLabel => '${date.day}.${date.month}.${date.year}.';
  void update() => notifyListeners();
}
