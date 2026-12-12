import 'dart:async';

import 'package:app_mobilicat/features/home/model/bike_station_model.dart';
import 'package:app_mobilicat/features/home/services/bike_stations_api_service.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/foundation.dart';

/// Resultat de [BikeAvailabilityChecker.check].
@immutable
class BikeAvailabilityResult {
  const BikeAvailabilityResult(this.itineraries, {this.discarded = 0});

  /// Els itineraris que es poden fer, amb la disponibilitat de les estacions.
  final List<Itinerary> itineraries;

  /// Quants se n'han tret perquè una estació no tenia bicis o lloc lliure.
  final int discarded;
}

/// Comprova les estacions de bici compartida dels itineraris (US #21).
///
/// El planificador del backend ja tria estacions amb bicis i lloc segons el
/// feed en temps real, però el feed pot haver canviat. Amb l'estat actual de
/// `GET /stations`:
/// - Es treuen els itineraris que agafen una bici on ara no n'hi ha (o no
///   se'n deixa agafar) o la deixen on no hi ha lloc lliure.
/// - A la resta, cada estació porta les bicis i els llocs lliures, per
///   mostrar-los al detall.
///
/// Si una estació no té dades en temps real, o `/stations` falla, no es
/// descarta res: es confia en el planificador.
class BikeAvailabilityChecker {
  BikeAvailabilityChecker({this.stationsApi});

  /// Per defecte, un de nou en fer la primera comprovació.
  BikeStationsApiService? stationsApi;

  /// No s'ha de fer esperar gaire les opcions de ruta.
  static const Duration timeout = Duration(seconds: 10);

  Future<BikeAvailabilityResult> check(List<Itinerary> itineraries) async {
    if (!itineraries.any((itinerary) => itinerary.usesBikeShare)) {
      return BikeAvailabilityResult(itineraries);
    }

    final Map<String, BikeStation> stations;
    try {
      final api = stationsApi ??= BikeStationsApiService();
      final list = await api.fetchStations().timeout(timeout);
      stations = {for (final station in list) station.stationId: station};
    } on Object catch (error) {
      debugPrint('Sense disponibilitat de les estacions de bici: $error');
      return BikeAvailabilityResult(itineraries);
    }

    final usable = <Itinerary>[];
    for (final itinerary in itineraries) {
      final checked = _checked(itinerary, stations);
      if (checked != null) usable.add(checked);
    }
    return BikeAvailabilityResult(
      usable,
      discarded: itineraries.length - usable.length,
    );
  }

  /// L'itinerari amb la disponibilitat de les estacions, o null si alguna
  /// estació no serveix.
  static Itinerary? _checked(
    Itinerary itinerary,
    Map<String, BikeStation> stations,
  ) {
    if (!itinerary.usesBikeShare) return itinerary;

    final legs = <ItineraryLeg>[];
    for (final leg in itinerary.legs) {
      if (leg.mode != LegMode.bikeShare) {
        legs.add(leg);
        continue;
      }
      final pickup = stations[leg.from.stationId];
      final dropOff = stations[leg.to.stationId];
      if (pickup != null && pickup.hasLiveStatus && !pickup.canRent) {
        return null;
      }
      if (dropOff != null && dropOff.hasLiveStatus && !dropOff.canReturn) {
        return null;
      }
      legs.add(
        leg.withPlaces(
          from: leg.from.withBikeAvailability(_availability(pickup)),
          to: leg.to.withBikeAvailability(_availability(dropOff)),
        ),
      );
    }
    return Itinerary(legs: legs, reliability: itinerary.reliability);
  }

  static BikeAvailability? _availability(BikeStation? station) =>
      station == null || !station.hasLiveStatus
      ? null
      : BikeAvailability(
          bikes: station.bikesAvailable,
          docks: station.docksAvailable,
        );

  void dispose() => stationsApi?.dispose();
}
