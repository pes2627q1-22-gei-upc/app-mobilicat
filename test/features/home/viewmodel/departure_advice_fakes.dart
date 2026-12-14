import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:app_mobilicat/features/routes/services/itineraries_api_service.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// Rellotge de prova que es pot avançar.
class FakeClock {
  FakeClock(this.value);

  DateTime value;

  DateTime call() => value;

  void advance(Duration by) => value = value.add(by);
}

/// Itinerari de prova: un tram a peu fins a la parada i un tram en transport.
Itinerary departureItinerary({
  required DateTime leaveAt,
  required Duration walk,
  String line = 'L3',
  String stop = 'Diagonal',
  LegMode mode = LegMode.subway,
}) {
  const point = LatLng(41.39, 2.16);
  final board = leaveAt.add(walk);
  return Itinerary(
    legs: [
      ItineraryLeg(
        mode: LegMode.walk,
        from: const ItineraryPlace(name: '', point: point),
        to: ItineraryPlace(name: stop, point: point),
        startTime: leaveAt,
        endTime: board,
      ),
      ItineraryLeg(
        mode: mode,
        from: ItineraryPlace(name: stop, point: point),
        to: const ItineraryPlace(name: 'Final', point: point),
        startTime: board,
        endTime: board.add(const Duration(minutes: 10)),
        line: ItineraryLine(shortName: line, color: const Color(0xFF339933)),
      ),
    ],
  );
}

/// Itinerari només a peu, sense cap tram de transport públic.
Itinerary walkOnlyItinerary(DateTime leaveAt) {
  const point = LatLng(41.39, 2.16);
  return Itinerary(
    legs: [
      ItineraryLeg(
        mode: LegMode.walk,
        from: const ItineraryPlace(name: '', point: point),
        to: const ItineraryPlace(name: '', point: point),
        startTime: leaveAt,
        endTime: leaveAt.add(const Duration(minutes: 20)),
      ),
    ],
  );
}

/// [ItinerariesApiService] que no fa xarxa: retorna [result] o llança [error].
class FakeItinerariesApi extends ItinerariesApiService {
  FakeItinerariesApi({this.result = const []});

  List<Itinerary> result;
  Exception? error;
  int calls = 0;
  LatLng? lastDestination;
  DateTime? lastAt;

  @override
  Future<List<Itinerary>> fetchItineraries({
    required LatLng origin,
    required LatLng destination,
    DateTime? at,
    bool arriveBy = false,
    RoutePreferences preferences = RoutePreferences.defaults,
    DateTime? targetArrival,
  }) async {
    calls++;
    lastDestination = destination;
    lastAt = at;
    final failure = error;
    if (failure != null) throw failure;
    return result;
  }
}
