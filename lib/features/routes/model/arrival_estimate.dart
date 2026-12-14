import 'package:flutter/foundation.dart';

/// Si s'arriba a l'hora (`ArrivalLevel` del backend).
enum ArrivalLevel {
  onTime('ON_TIME'),
  atRisk('AT_RISK'),
  late('LATE');

  ArrivalLevel(this.apiValue);

  final String apiValue;
}

/// Risc de perdre un transbord (`TransferRisk` del backend).
enum TransferRisk {
  none('NONE'),
  tight('TIGHT'),
  missed('MISSED');

  TransferRisk(this.apiValue);

  final String apiValue;
}

/// «Arribaré a temps?» (US #29): compara l'arribada estimada d'una ruta amb
/// l'hora a què l'usuari vol arribar. El calcula el backend.
@immutable
class ArrivalEstimate {
  const ArrivalEstimate({
    required this.level,
    required this.estimatedArrival,
    required this.margin,
    this.transferRisk = TransferRisk.none,
  });

  /// Per a les estimacions locals (a peu i en bici), que no tenen
  /// transbords. El marge és el mateix que fa servir el backend.
  factory ArrivalEstimate.direct({
    required DateTime arrival,
    required DateTime target,
  }) {
    final margin = target.difference(arrival);
    return ArrivalEstimate(
      level: margin.isNegative
          ? ArrivalLevel.late
          : margin < safeMargin
          ? ArrivalLevel.atRisk
          : ArrivalLevel.onTime,
      estimatedArrival: arrival,
      margin: margin,
    );
  }

  /// `arrivalEstimate` de `GET /routes`. Null si no n'hi ha (no s'ha demanat
  /// cap hora) o no es pot llegir.
  static ArrivalEstimate? tryParse(Object? json) {
    if (json is! Map) return null;
    final level = ArrivalLevel.values
        .where((level) => level.apiValue == json['level'])
        .firstOrNull;
    final arrival = json['estimatedArrival'];
    final time = arrival is String ? DateTime.tryParse(arrival) : null;
    final margin = json['marginSeconds'];
    if (level == null || time == null || margin is! num) return null;

    return ArrivalEstimate(
      level: level,
      estimatedArrival: time.toLocal(),
      margin: Duration(seconds: margin.round()),
      transferRisk:
          TransferRisk.values
              .where((risk) => risk.apiValue == json['transferRisk'])
              .firstOrNull ??
          TransferRisk.none,
    );
  }

  /// Temps que ha de sobrar per dir que s'arriba a l'hora.
  static const Duration safeMargin = Duration(minutes: 5);

  final ArrivalLevel level;

  /// Hora d'arribada amb els retards previstos, si no es perd cap transbord.
  final DateTime estimatedArrival;

  /// Temps que sobra; negatiu si s'arriba tard.
  final Duration margin;

  final TransferRisk transferRisk;

  /// Hora a què es volia arribar.
  DateTime get target => estimatedArrival.add(margin);
}
