import 'package:aviokomopanija/models/booking.dart';
import 'package:aviokomopanija/models/city.dart';
import 'package:aviokomopanija/services/catalog_service.dart';
import 'package:aviokomopanija/services/notification_service.dart';
import 'package:aviokomopanija/services/data_codec.dart';

class CatalogSnapshot {
  static Map<String, dynamic> snapshot() => {
    'version': 2,
    'flights': flights.map(flightData).toList(),
    'cities': cities.map(cityData).toList(),
    'reviews': [
      for (final r in CatalogService.instance.reviews)
        {
          'city': r.city,
          'owner': r.owner,
          'name': r.name,
          'stars': r.stars,
          'comment': r.comment,
        },
    ],
    'notifications': NotificationService.instance.exportData(),
  };
  static void restore(Map<String, dynamic> data) {
    final version = data['version'];
    if (version != 1 && version != 2) {
      throw const FormatException('Nepoznata verzija lokalne baze.');
    }
    final restoredFlights = (data['flights'] as List)
        .map((d) => flightFromData(Map<String, dynamic>.from(d)))
        .toList();
    if (version == 1 &&
        !restoredFlights.any(
          (f) => f.origin == 'Rim (FCO)' && f.destination == 'Beograd (BEG)',
        )) {
      restoredFlights.addAll(
        demoReturnFlights
            .where(
              (demo) => !restoredFlights.any((f) => f.number == demo.number),
            )
            .toList(),
      );
    }
    final restoredCities = (data['cities'] as List)
        .map((d) => cityFromData(Map<String, dynamic>.from(d)))
        .toList();
    final restoredReviews = (data['reviews'] as List)
        .map(
          (r) => CityReview(
            r['city'],
            r['owner'],
            r['name'],
            r['stars'],
            r['comment'],
          ),
        )
        .toList();
    NotificationService.instance.restoreData(
      Map<String, dynamic>.from(data['notifications']),
    );
    flights
      ..clear()
      ..addAll(restoredFlights);
    cities
      ..clear()
      ..addAll(restoredCities);
    CatalogService.instance.reviews
      ..clear()
      ..addAll(restoredReviews);
  }
}
