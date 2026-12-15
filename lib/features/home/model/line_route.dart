import 'package:flutter/painting.dart';
import 'package:latlong2/latlong.dart';

/// Recorregut d'una línia en un sentit, tal com es dibuixa al mapa en
/// consultar-la des d'una parada.
class LineRoute {
  const LineRoute({
    required this.lineName,
    required this.color,
    required this.path,
    required this.stops,
    this.routeId,
    this.routeIds = const {},
    this.mode = 'SUBWAY',
  });

  /// Nom curt de la línia (p. ex. "L3").
  final String lineName;

  /// Identificador de la línia a l'API, per mostrar-ne només els vehicles.
  final String? routeId;

  /// Tots els identificadors de la línia (n'hi pot haver diversos amb el
  /// mateix nom, p. ex. a Rodalies).
  final Set<String> routeIds;

  /// [routeId] i [routeIds] junts, per mostrar tots els vehicles de la línia.
  Set<String> get allRouteIds => {
    if (routeId != null && routeId!.isNotEmpty) routeId!,
    ...routeIds,
  };

  /// Mode d'OTP del traçat (SUBWAY, BUS, RAIL, TRAM).
  final String mode;
  final Color color;

  /// Traçat que es dibuixa: el recorregut real o, si no n'hi ha, el que
  /// uneix les parades en ordre.
  final List<LatLng> path;

  /// Parades del sentit en ordre, on es dibuixen els cercles.
  final List<LatLng> stops;
}
