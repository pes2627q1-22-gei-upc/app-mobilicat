import 'package:flutter/foundation.dart';

/// Nivell d'afluència previst (`CongestionLevel` del backend).
enum CongestionLevel {
  low('LOW'),
  medium('MEDIUM'),
  high('HIGH');

  CongestionLevel(this.apiValue);

  final String apiValue;

  /// Null si no n'hi ha o l'app no el coneix.
  static CongestionLevel? tryParse(Object? value) =>
      values.where((level) => level.apiValue == value).firstOrNull;

  /// Si val la pena avisar-ne l'usuari.
  bool get isCrowded => this != low;
}

/// Afluència prevista en una parada pels esdeveniments que hi ha a prop
/// (US #196). Les dades són del servei AProp!, a través del backend.
@immutable
class StopCongestion {
  const StopCongestion({required this.level, this.eventsCount = 0});

  static StopCongestion? tryParse(Object? json) {
    if (json is! Map) return null;
    final level = CongestionLevel.tryParse(json['level']);
    if (level == null) return null;
    final events = json['eventsCount'];
    return StopCongestion(
      level: level,
      eventsCount: events is num ? events.round() : 0,
    );
  }

  final CongestionLevel level;

  /// Esdeveniments a prop de la parada mentre hi passa la ruta.
  final int eventsCount;
}

/// Una parada de la ruta on s'espera aglomeració.
typedef CrowdedStop = ({String name, StopCongestion congestion});
