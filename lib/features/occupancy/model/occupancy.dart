import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:flutter/material.dart';

/// Nivell d'ocupació d'un vehicle (US #41).
enum OccupancyLevel {
  empty('EMPTY', Icons.person_outline_rounded, Color(0xFF1B7F45)),
  moderate('MODERATE', Icons.people_alt_rounded, Color(0xFFD97706)),
  full('FULL', Icons.groups_rounded, Color(0xFFC62828));

  OccupancyLevel(this.apiValue, this.icon, this.color);

  /// Valor de `level` a l'API.
  final String apiValue;
  final IconData icon;
  final Color color;

  String get label => switch (this) {
    OccupancyLevel.empty => tr('Buit'),
    OccupancyLevel.moderate => tr('Moderat'),
    OccupancyLevel.full => tr('Ple'),
  };

  static OccupancyLevel? fromApi(Object? value) {
    final text = value?.toString().trim().toUpperCase();
    for (final level in values) {
      if (level.apiValue == text) return level;
    }
    return null;
  }
}

/// D'on surt l'ocupació estimada.
enum OccupancySource {
  /// Informes recents dels usuaris.
  users,

  /// Només el factor de congestió d'Aprop!.
  congestion,

  /// Informes dels usuaris i congestió.
  combined;

  static OccupancySource fromApi(Object? value) {
    return switch (value?.toString().trim().toUpperCase()) {
      'USERS' => OccupancySource.users,
      'CONGESTION' => OccupancySource.congestion,
      _ => OccupancySource.combined,
    };
  }
}

/// Ocupació estimada d'un viatge o d'una línia, tal com arriba al camp
/// `occupancy` de `GET /vehicles` i `GET /departures` (#318).
@immutable
class OccupancyEstimate {
  const OccupancyEstimate({
    required this.level,
    required this.updatedAt,
    this.source = OccupancySource.combined,
    this.reportCount = 0,
  });

  /// L'estimació que es mostra just després que l'usuari n'informi, fins que
  /// arribin les dades del servidor.
  factory OccupancyEstimate.ownReport(OccupancyLevel level, DateTime at) {
    return OccupancyEstimate(
      level: level,
      updatedAt: at,
      source: OccupancySource.users,
      reportCount: 1,
    );
  }

  /// Llegeix el camp `occupancy`. Retorna null si no n'hi ha o no és vàlid.
  static OccupancyEstimate? tryParse(Object? json) {
    if (json is! Map) return null;
    final level = OccupancyLevel.fromApi(json['level']);
    if (level == null) return null;

    final count = json['reportCount'];
    return OccupancyEstimate(
      level: level,
      source: OccupancySource.fromApi(json['source']),
      reportCount: count is num && count > 0 ? count.toInt() : 0,
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
    );
  }

  final OccupancyLevel level;
  final OccupancySource source;

  /// Informes recents que hi han comptat (0 si és només la congestió).
  final int reportCount;
  final DateTime updatedAt;

  /// Explicació curta, p. ex. «Segons 3 usuaris · fa 5 min» o «Estimat».
  String describe([DateTime? now]) {
    final origin = switch (reportCount) {
      0 => tr('Estimat'),
      1 => tr('Segons 1 usuari'),
      _ => tr('Segons {0} usuaris', [reportCount]),
    };
    if (reportCount == 0) return origin;

    final minutes = (now ?? DateTime.now()).difference(updatedAt).inMinutes;
    final age = minutes < 1 ? tr('ara mateix') : tr('fa {0} min', [minutes]);
    return '$origin · $age';
  }

  @override
  bool operator ==(Object other) =>
      other is OccupancyEstimate &&
      other.level == level &&
      other.source == source &&
      other.reportCount == reportCount &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(level, source, reportCount, updatedAt);
}

/// Un informe d'ocupació d'un usuari (`POST /occupancy-reports`, #317).
@immutable
class OccupancyReport {
  const OccupancyReport({
    required this.agencyId,
    required this.routeId,
    required this.level,
    this.journeyId,
    this.vehicleId,
    this.stopId,
  });

  final String agencyId;
  final String routeId;
  final OccupancyLevel level;

  /// Viatge concret. Sense, l'informe és de la línia.
  final String? journeyId;
  final String? vehicleId;

  /// Parada des d'on s'informa, si n'hi ha.
  final String? stopId;

  Map<String, Object?> toJson() => {
    'agencyId': agencyId,
    'routeId': routeId,
    'journeyId': journeyId,
    'vehicleId': vehicleId,
    'stopId': stopId,
    'level': level.apiValue,
  };
}
