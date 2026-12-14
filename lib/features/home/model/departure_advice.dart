import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/itinerary_json.dart';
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
/// La calcula el backend (`GET /departure-advice`): l'hora del vehicle menys
/// el temps caminant fins a la parada i un minut de marge.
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

  /// Una sortida de `GET /departure-advice`, o null si li falten les hores.
  static DepartureAdvice? tryParse(dynamic value) {
    if (value is! Map) return null;
    final leaveAt = _time(value['leaveAt']);
    final vehicleDeparture = _time(value['departureTime']);
    if (leaveAt == null || vehicleDeparture == null) return null;

    final transitMode = LegMode.fromApi(value['transitMode']?.toString());
    // Un tipus de línia desconegut no ha de sortir com "a peu".
    final mode = transitMode.isTransit ? transitMode : LegMode.bus;
    final stop = value['stop'];

    return DepartureAdvice(
      leaveAt: leaveAt,
      vehicleDeparture: vehicleDeparture,
      // Algunes línies només tenen nom llarg.
      lineName:
          _text(value['lineShortName']) ??
          _text(value['lineLongName']) ??
          mode.label,
      stopName: (stop is Map ? _text(stop['name']) : null) ?? '',
      mode: mode,
      lineColor: parseHexColor(value['color']),
      lineTextColor: parseHexColor(value['textColor']),
      isRealtime: value['realtime'] == true,
    );
  }

  static DateTime? _time(dynamic value) =>
      value is String ? DateTime.tryParse(value)?.toLocal() : null;

  static String? _text(dynamic value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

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
