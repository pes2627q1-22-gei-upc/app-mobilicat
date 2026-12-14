import 'package:app_mobilicat/features/home/model/departure_advice.dart';
import 'package:app_mobilicat/features/home/services/departure_advice_api_service.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// Rellotge de prova que es pot avançar.
class FakeClock {
  FakeClock(this.value);

  DateTime value;

  DateTime call() => value;

  void advance(Duration by) => value = value.add(by);
}

/// Sortida de prova: [walk] des que se surt fins que marxa el vehicle.
DepartureAdvice departureAdvice({
  required DateTime leaveAt,
  required Duration walk,
  String line = 'L3',
  String stop = 'Diagonal',
  LegMode mode = LegMode.subway,
}) => DepartureAdvice(
  leaveAt: leaveAt,
  vehicleDeparture: leaveAt.add(walk),
  lineName: line,
  stopName: stop,
  mode: mode,
  lineColor: const Color(0xFF339933),
);

/// [DepartureAdviceApiService] que no fa xarxa: retorna [result] o llança
/// [error].
class FakeDepartureAdviceApi extends DepartureAdviceApiService {
  List<DepartureAdvice> result = const [];
  Exception? error;
  int calls = 0;
  LatLng? lastOrigin;
  LatLng? lastDestination;

  @override
  Future<List<DepartureAdvice>> fetch({
    required LatLng origin,
    required LatLng destination,
  }) async {
    calls++;
    lastOrigin = origin;
    lastDestination = destination;
    final failure = error;
    if (failure != null) throw failure;
    return result;
  }
}
