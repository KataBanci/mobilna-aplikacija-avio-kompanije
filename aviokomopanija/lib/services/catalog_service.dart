import 'package:flutter/foundation.dart';

import '../models/booking.dart';
import '../models/city.dart';
import 'auth_service.dart';
import 'firebase_catalog.dart';
import 'notification_service.dart';

class CityReview {
  final String city, owner, name, comment;
  final int stars;
  final String? id, cityId;
  CityReview(
    this.city,
    this.owner,
    this.name,
    this.stars,
    this.comment, {
    this.id,
    this.cityId,
  });
}

class CatalogService extends ChangeNotifier {
  static final instance = CatalogService();
  final List<CityReview> reviews = [];
  FirebaseCatalog? remote;
  final initialFlights = List<Flight>.of(flights);
  final initialCities = List<City>.of(cities);
  Future<void> initialize() => (remote ??= FirebaseCatalog(this)).start();
  Future<void> seed() => remote!.seed(initialFlights, initialCities);
  void changed() => notifyListeners();
  Future<void> saveFlight(Flight flight, {Flight? previous}) async {
    if (!AuthService.isAdmin) return;
    if (flights.any((f) => f != previous && f.number == flight.number)) {
      throw StateError('Broj leta već postoji.');
    }
    if (previous != null && flight.status != 'Otkazan') {
      final active = NotificationService.instance.bookings.where(
        (e) =>
            e.$2.status != 'Otkazana' &&
            e.$2.segments.any((segment) => segment.flight.key == previous.key),
      );
      final seatsByDate = <String, Set<String>>{};
      final counts = <String, int>{};
      for (final entry in active) {
        final b = entry.$2;
        final segment = b.segments.firstWhere(
          (segment) => segment.flight.number == previous.number,
        );
        if (remote != null &&
            (flight.origin != previous.origin ||
                flight.destination != previous.destination ||
                ((flight.date == null) != (previous.date == null) ||
                    (flight.date != null &&
                        previous.date != null &&
                        !NotificationService.instance.sameDay(
                          flight.date!,
                          previous.date!,
                        ))))) {
          throw StateError(
            'Ruta i datum leta sa aktivnim rezervacijama ne mogu da se promene.',
          );
        }
        final date = flight.date ?? segment.date;
        final key = '${date.year}-${date.month}-${date.day}';
        final seats = seatsByDate.putIfAbsent(key, () => <String>{});
        counts[key] = (counts[key] ?? 0) + b.seatCount;
        if (counts[key]! > flight.capacity) {
          throw StateError('Kapacitet je manji od broja rezervisanih sedišta.');
        }
        for (final seat in segment.seats.values) {
          if (!flight.hasSeat(seat) || !seats.add(seat)) {
            throw StateError(
              'Izmena bi napravila preklapanje ili uklonila rezervisano sedište.',
            );
          }
        }
      }
    }
    if (remote != null) {
      await remote!.saveFlight(flight, previous);
      if (previous != null) {
        await NotificationService.instance.updateFlight(previous, flight);
      }
      return;
    }
    if (previous == null) {
      flights.add(flight);
    } else {
      flights[flights.indexOf(previous)] = flight;
      await NotificationService.instance.updateFlight(previous, flight);
    }
    notifyListeners();
  }

  Future<void> saveCity(City city, {City? previous}) async {
    if (!AuthService.isAdmin) return;
    if (cities.any(
      (c) => c != previous && c.name.toLowerCase() == city.name.toLowerCase(),
    )) {
      throw StateError('Grad sa ovim nazivom već postoji.');
    }
    if (remote != null) return remote!.saveCity(city, previous);
    if (previous == null) {
      cities.insert(0, city);
    } else {
      cities[cities.indexOf(previous)] = city;
      for (var i = 0; i < reviews.length; i++) {
        final r = reviews[i];
        if (r.city == previous.name) {
          reviews[i] = CityReview(
            city.name,
            r.owner,
            r.name,
            r.stars,
            r.comment,
          );
        }
      }
    }
    notifyListeners();
  }

  Future<void> deleteCity(City city) async {
    if (!AuthService.isAdmin) return;
    if (remote != null) return remote!.deleteCity(city);
    cities.remove(city);
    reviews.removeWhere((r) => r.city == city.name);
    notifyListeners();
  }

  Future<void> saveReview(City city, int stars, String comment) async {
    if (remote != null) return remote!.saveReview(city, stars, comment);
    final owner = AuthService.currentUser?['email'] ?? 'guest';
    reviews.removeWhere((r) => r.city == city.name && r.owner == owner);
    reviews.add(
      CityReview(
        city.name,
        owner,
        AuthService.currentUser?['name'] ?? 'Gost',
        stars,
        comment,
      ),
    );
    notifyListeners();
  }

  Future<void> deleteReview(CityReview review) async {
    final owner = remote == null
        ? (AuthService.currentUser?['email'])
        : AuthService.uid;
    if (!AuthService.isAdmin && owner != review.owner) return;
    if (remote != null) return remote!.deleteReview(review);
    reviews.remove(review);
    notifyListeners();
  }
}
