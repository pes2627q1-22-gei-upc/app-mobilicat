import 'package:flutter/foundation.dart';

/// Nivell de fiabilitat d'una ruta (`ReliabilityLevel` del backend).
enum ReliabilityLevel {
  high('HIGH'),
  medium('MEDIUM'),
  low('LOW');

  ReliabilityLevel(this.apiValue);

  final String apiValue;
}

/// Què es té en compte per calcular la fiabilitat.
enum ReliabilityFactorType {
  /// % de sortides a l'hora de la línia menys puntual.
  punctuality('PUNCTUALITY'),

  /// Nombre de transbords.
  transfers('TRANSFERS'),

  /// Segons de sobres al transbord més just.
  transferMargin('TRANSFER_MARGIN'),

  /// Incidències actives que afecten la ruta.
  incidents('INCIDENTS');

  ReliabilityFactorType(this.apiValue);

  final String apiValue;
}

@immutable
class ReliabilityFactor {
  const ReliabilityFactor({
    required this.type,
    required this.penalty,
    this.value,
  });

  final ReliabilityFactorType type;

  /// El que s'ha mesurat; les unitats depenen de [type]. Null si no n'hi ha
  /// dades o no s'aplica.
  final int? value;

  /// Punts que la ruta perd per aquest factor.
  final int penalty;
}

/// Fiabilitat d'una ruta amb transport públic (US #34), que calcula el
/// backend.
@immutable
class RouteReliability {
  const RouteReliability({
    required this.score,
    required this.level,
    this.factors = const [],
  });

  /// `reliability` de `GET /routes`. Null si no n'hi ha o no es pot llegir.
  static RouteReliability? tryParse(Object? json) {
    if (json is! Map) return null;
    final score = json['score'];
    final level = ReliabilityLevel.values
        .where((level) => level.apiValue == json['level'])
        .firstOrNull;
    if (score is! num || level == null) return null;

    final factors = json['factors'];
    return RouteReliability(
      score: score.round(),
      level: level,
      factors: [
        if (factors is List)
          for (final factor in factors) ?_parseFactor(factor),
      ],
    );
  }

  static ReliabilityFactor? _parseFactor(Object? json) {
    if (json is! Map) return null;
    final type = ReliabilityFactorType.values
        .where((type) => type.apiValue == json['factor'])
        .firstOrNull;
    final value = json['value'];
    final penalty = json['penalty'];
    if (type == null || penalty is! num) return null;
    return ReliabilityFactor(
      type: type,
      value: value is num ? value.round() : null,
      penalty: penalty.round(),
    );
  }

  /// De 0 a 100.
  final int score;
  final ReliabilityLevel level;
  final List<ReliabilityFactor> factors;
}
