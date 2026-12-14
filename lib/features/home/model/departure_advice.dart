import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/material.dart';

/// Com d'urgent és sortir, segons el temps que queda.
enum DepartureStatus {
  /// Queda prou temps (més de 5 minuts).
  relaxed,

  /// Cal anar-se'n aviat (entre 1 i 5 minuts).
  soon,

  /// Cal sortir ara (menys d'1 minut abans o després de l'hora).
  leaveNow,

  /// L'hora de sortir ja ha passat fa més d'1 minut: no s'hi arriba.
  missed,
}

/// Recomanació de sortida: quan s'ha de sortir per agafar un vehicle.
///
/// El backend encara no té cap endpoint d'"hora de sortida"; es calcula a
/// partir d'un itinerari de `GET /routes`: l'hora de sortir és la del primer
/// tram (quan es comença a caminar) i el vehicle és el del primer tram de
/// transport públic.
@immutable
class DepartureAdvice {
  const DepartureAdvice({
    required this.leaveAt,
    required this.vehicleDeparture,
    required this.lineName,
    required this.stopName,
    required this.mode,
    this.lineColor,
    this.lineTextColor,
    this.isRealtime = false,
  });

  /// Retorna null si l'itinerari no té cap tram de transport públic.
  static DepartureAdvice? fromItinerary(Itinerary itinerary) {
    final transit = itinerary.legs.where((leg) => leg.mode.isTransit);
    if (transit.isEmpty) return null;
    final leg = transit.first;

    return DepartureAdvice(
      leaveAt: itinerary.startTime,
      vehicleDeparture: leg.startTime,
      lineName: leg.line?.shortName ?? leg.mode.label,
      stopName: leg.from.name,
      mode: leg.mode,
      lineColor: leg.line?.color,
      lineTextColor: leg.line?.textColor,
      isRealtime: leg.isRealtime,
    );
  }

  /// Marge a partir del qual una sortida ja es dona per perduda.
  static const Duration grace = Duration(minutes: 1);

  /// Límit entre "queda temps" i "cal anar-se'n aviat".
  static const Duration soonThreshold = Duration(minutes: 5);

  /// Quan s'ha de sortir de l'origen.
  final DateTime leaveAt;

  /// Quan surt el vehicle de la parada.
  final DateTime vehicleDeparture;

  /// Nom curt de la línia, p. ex. "L3".
  final String lineName;

  /// Parada on s'agafa el vehicle.
  final String stopName;

  final LegMode mode;
  final Color? lineColor;
  final Color? lineTextColor;
  final bool isRealtime;

  /// Temps que queda per sortir (negatiu si ja és tard).
  Duration remaining(DateTime now) => leaveAt.difference(now);

  DepartureStatus statusAt(DateTime now) {
    final left = remaining(now);
    if (left < -grace) return DepartureStatus.missed;
    if (left <= grace) return DepartureStatus.leaveNow;
    if (left <= soonThreshold) return DepartureStatus.soon;
    return DepartureStatus.relaxed;
  }
}
