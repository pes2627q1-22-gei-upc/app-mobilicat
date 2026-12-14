import 'package:flutter/foundation.dart';

/// Retard habitual d'una línia en una parada (US #33), que el backend calcula
/// amb les últimes sortides. Només arriba quan no hi ha temps real.
@immutable
class ExpectedDelay {
  const ExpectedDelay({required this.seconds, required this.sampleSize});

  /// `expectedDelay` de `GET /departures` i `GET /routes`. Null si no n'hi ha
  /// o no es pot llegir.
  static ExpectedDelay? tryParse(Object? json) {
    if (json is! Map) return null;
    final seconds = json['seconds'];
    final sampleSize = json['sampleSize'];
    if (seconds is! num || sampleSize is! num) return null;
    return ExpectedDelay(
      seconds: seconds.round(),
      sampleSize: sampleSize.round(),
    );
  }

  /// Negatiu si sol sortir abans d'hora.
  final int seconds;

  /// Sortides amb què s'ha calculat.
  final int sampleSize;

  int get minutes => (seconds / 60).round();

  @override
  bool operator ==(Object other) =>
      other is ExpectedDelay &&
      other.seconds == seconds &&
      other.sampleSize == sampleSize;

  @override
  int get hashCode => Object.hash(seconds, sampleSize);
}
