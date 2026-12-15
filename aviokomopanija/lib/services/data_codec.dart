import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/booking.dart';
import '../models/city.dart';

DateTime? readDate(Object? value) => switch (value) {
  Timestamp() => value.toDate().toUtc(),
  String() => DateTime.tryParse(value),
  _ => null,
};

Timestamp? writeDay(DateTime? date) => date == null
    ? null
    : Timestamp.fromDate(DateTime.utc(date.year, date.month, date.day));

Map<String, dynamic> flightData(Flight f) => {
  'id': f.key,
  'airline': f.airline,
  'departure': f.departure,
  'arrival': f.arrival,
  'duration': f.duration,
  'number': f.number,
  'price': f.price,
  'direct': f.direct,
  'origin': f.origin,
  'destination': f.destination,
  'aircraft': f.aircraft,
  'status': f.status,
  'date': f.date?.toIso8601String(),
  'arrivalDate': f.arrivalDate?.toIso8601String(),
  'capacity': f.capacity,
};
Flight flightFromData(Map<String, dynamic> d) => Flight(
  d['airline'],
  d['departure'],
  d['arrival'],
  d['duration'],
  d['number'],
  d['price'],
  d['direct'],
  origin: d['origin'],
  destination: d['destination'],
  aircraft: d['aircraft'],
  status: d['status'],
  date: readDate(d['date']),
  arrivalDate: readDate(d['arrivalDate']),
  capacity: d['capacity'],
  id: d['id'],
);
// Firestore limits file to 1500 characters. Store uploaded covers as
// the first photo in the same document, keeping legacy paths intact.
const _cover = 'inline:gallery/0';
Map<String, dynamic> cityData(City c) => {
  'id': c.key,
  'name': c.name,
  'country': c.country,
  'file': c.file.startsWith('data:image/') ? _cover : c.file,
  'slogan': c.slogan,
  'about': c.about,
  'attractions': c.attractions,
  'airport': c.airport,
  'gallery': [if (c.file.startsWith('data:image/')) c.file, ...c.gallery],
  'bestTime': c.bestTime,
  'currency': c.currency,
  'language': c.language,
  'timezone': c.timezone,
  'budget': c.budget,
};
City cityFromData(Map<String, dynamic> d) => City(
  d['name'],
  d['country'],
  d['file'] == _cover ? d['gallery'].first : d['file'],
  d['slogan'],
  d['about'],
  List<String>.from(d['attractions']),
  airport: d['airport'],
  gallery: List<String>.from(d['gallery'])
      .skip(d['file'] == _cover ? 1 : 0)
      .toList(),
  bestTime: d['bestTime'],
  currency: d['currency'],
  language: d['language'],
  timezone: d['timezone'],
  budget: d['budget'],
  id: d['id'] ?? d['name'],
);
Map<String, dynamic> bookingData(Booking b) => {
  'origin': b.origin,
  'destination': b.destination,
  'date': b.date.toIso8601String(),
  'returnDate': b.returnDate?.toIso8601String(),
  'roundTrip': b.roundTrip,
  'adults': b.adults,
  'children': b.children,
  'infants': b.infants,
  'cabin': b.cabin,
  'flight': flightData(b.flight),
  'returnFlight': b.returnFlight == null ? null : flightData(b.returnFlight!),
  'fare': b.fare,
  'reference': b.reference,
  'flightStatus': b.flightStatus,
  'status': b.status,
  'paymentMethod': b.paymentMethod,
  'paymentStatus': b.paymentStatus,
  'total': b.total,
  'extras': b.extras.toList(),
  'seats': b.seats.map((key, value) => MapEntry('$key', value)),
  'returnSeats': b.returnSeats.map((key, value) => MapEntry('$key', value)),
  'passengers': b.passengers,
  'history': b.history,
};
Booking bookingFromData(Map<String, dynamic> d) {
  final b = Booking()
    ..origin = d['origin']
    ..destination = d['destination']
    ..date = readDate(d['date'])!
    ..returnDate = readDate(d['returnDate'])
    ..roundTrip = d['roundTrip']
    ..adults = d['adults']
    ..children = d['children']
    ..infants = d['infants']
    ..cabin = d['cabin']
    ..flight = flightFromData(Map<String, dynamic>.from(d['flight']))
    ..returnFlight = d['returnFlight'] == null
        ? null
        : flightFromData(Map<String, dynamic>.from(d['returnFlight']))
    ..fare = d['fare']
    ..reference = d['reference']
    ..flightStatus = d['flightStatus']
    ..status = d['status']
    ..paymentMethod = d['paymentMethod'] ?? ''
    ..paymentStatus = d['paymentStatus'] ?? ''
    ..bookedTotal = d['total'];
  b.extras.addAll(List<int>.from(d['extras']));
  b.seats.addAll(
    (d['seats'] as Map).map((k, v) => MapEntry(int.parse(k), v as String)),
  );
  b.passengers.addAll(
    (d['passengers'] as List).map((p) => Map<String, String>.from(p)),
  );
  b.returnSeats.addAll(
    (d['returnSeats'] as Map? ?? {}).map(
      (k, v) => MapEntry(int.parse(k), v as String),
    ),
  );
  b.history.addAll(List<String>.from(d['history']));
  return b;
}

Map<String, dynamic> firestoreFlight(Flight flight, {String? id}) => {
  ...flightData(flight),
  'id': id ?? flight.key,
  'date': writeDay(flight.date),
  'arrivalDate': writeDay(flight.arrivalDate),
};
