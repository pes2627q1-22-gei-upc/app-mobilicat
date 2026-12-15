import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Nivell de reputació segons els punts (US #261, #297).
///
/// Els punts els calcula el backend a partir de les valoracions que reben
/// les incidències de l'usuari (#295) i dels reports d'arribada validats
/// (#348); els llindars de cada nivell són aquí.
enum ReputationLevel {
  newcomer(0, 'Nou', Icons.eco_outlined, Color(0xFF6B7280)),
  contributor(10, 'Col·laborador', Icons.handshake_outlined, Color(0xFF1C7ED6)),
  trusted(50, 'Fiable', Icons.verified_outlined, Color(0xFF1B7F45)),
  referent(
    150,
    'Referent',
    Icons.workspace_premium_outlined,
    Color(0xFFD97706),
  );

  ReputationLevel(this.minPoints, this.labelCa, this.icon, this.color);

  /// Punts a partir dels quals s'és d'aquest nivell.
  final int minPoints;
  final String labelCa;
  final IconData icon;
  final Color color;

  /// [color] com a text o icona: en mode fosc, una versió més clara que es
  /// llegeix (4,5:1) sobre fons fosc.
  Color colorOf(BuildContext context) {
    if (!AppTheme.isDark(context)) return color;
    return switch (this) {
      ReputationLevel.newcomer => const Color(0xFFB0B7C3),
      ReputationLevel.contributor => AppTheme.darkInfo,
      ReputationLevel.trusted => AppTheme.darkSuccess,
      ReputationLevel.referent => color,
    };
  }

  /// Nom traduït a l'idioma de l'app.
  String get label => tr(labelCa);

  /// Nivell següent; null si ja és el màxim.
  ReputationLevel? get next =>
      index + 1 < values.length ? values[index + 1] : null;

  static ReputationLevel forPoints(int points) {
    var level = newcomer;
    for (final candidate in values) {
      if (points >= candidate.minPoints) level = candidate;
    }
    return level;
  }
}

/// Reputació de l'usuari, del camp `reputation` de `GET /me`.
@immutable
class UserReputation {
  const UserReputation({
    required this.points,
    this.incidentsPublished = 0,
    this.usefulVotesReceived = 0,
    this.notUsefulVotesReceived = 0,
    this.arrivalReportsValidated = 0,
  });

  final int points;
  final int incidentsPublished;
  final int usefulVotesReceived;
  final int notUsefulVotesReceived;

  /// Reports d'arribada que també ha fet algú altre (#348).
  final int arrivalReportsValidated;

  /// Llegeix el camp `reputation`; null si no hi és o no té punts.
  static UserReputation? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final points = raw['points'];
    if (points is! num) return null;

    int count(String key) {
      final value = raw[key];
      return value is num && value > 0 ? value.toInt() : 0;
    }

    return UserReputation(
      points: points < 0 ? 0 : points.toInt(),
      incidentsPublished: count('incidentsPublished'),
      usefulVotesReceived: count('usefulVotesReceived'),
      notUsefulVotesReceived: count('notUsefulVotesReceived'),
      arrivalReportsValidated: count('arrivalReportsValidated'),
    );
  }

  ReputationLevel get level => ReputationLevel.forPoints(points);

  /// Punts que falten per al nivell següent; null al nivell màxim.
  int? get pointsToNextLevel {
    final next = level.next;
    return next == null ? null : next.minPoints - points;
  }

  /// Progrés dins del nivell actual, de 0 a 1 (1 al nivell màxim).
  double get progressToNextLevel {
    final next = level.next;
    if (next == null) return 1;
    final span = next.minPoints - level.minPoints;
    return ((points - level.minPoints) / span).clamp(0, 1).toDouble();
  }

  @override
  bool operator ==(Object other) =>
      other is UserReputation &&
      other.points == points &&
      other.incidentsPublished == incidentsPublished &&
      other.usefulVotesReceived == usefulVotesReceived &&
      other.notUsefulVotesReceived == notUsefulVotesReceived &&
      other.arrivalReportsValidated == arrivalReportsValidated;

  @override
  int get hashCode => Object.hash(
    points,
    incidentsPublished,
    usefulVotesReceived,
    notUsefulVotesReceived,
    arrivalReportsValidated,
  );
}
