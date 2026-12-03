import '../models/booking.dart';
import '../models/city.dart';
import 'auth_service.dart';

typedef SavedFlight = ({Flight flight, DateTime date});
typedef _FlightKey = ({
  String number,
  String origin,
  String destination,
  DateTime date,
});

class SessionLists {
  static final instance = SessionLists();

  final _recentByUser = <String?, List<String>>{};
  final _favoritesByUser = <String?, Map<_FlightKey, SavedFlight>>{};

  String? get _user => AuthService.currentUser?['email'];

  List<City> get recentDestinations {
    final catalog = {for (final city in cities) city.key: city};
    return (_recentByUser[_user] ?? const <String>[])
        .map((key) => catalog[key])
        .nonNulls
        .toList();
  }

  void recordDestination(City city) {
    final recent = _recentByUser.putIfAbsent(_user, () => []);
    recent.remove(city.key);
    recent.insert(0, city.key);
    if (recent.length > 5) recent.removeLast();
  }

  List<SavedFlight> get favoriteFlights =>
      (_favoritesByUser[_user]?.values.toList() ?? <SavedFlight>[]).reversed
          .toList();

  bool isFavorite(Flight flight, DateTime date) =>
      _favoritesByUser[_user]?.containsKey(_key(flight, date)) ?? false;

  void toggleFavorite(Flight flight, DateTime date) {
    final favorites = _favoritesByUser.putIfAbsent(_user, () => {});
    final key = _key(flight, date);
    if (favorites.remove(key) == null) {
      favorites[key] = (flight: flight, date: key.date);
    }
  }

  void removeFavorite(SavedFlight saved) {
    _favoritesByUser[_user]?.remove(_key(saved.flight, saved.date));
  }

  _FlightKey _key(Flight flight, DateTime date) => (
    number: flight.number,
    origin: flight.origin,
    destination: flight.destination,
    date: DateTime(date.year, date.month, date.day),
  );
}
