import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:flutter/foundation.dart';

/// Avís únic abans d'hora de sortir cap a un destí (US #28).
///
/// A diferència de `RouteReminder`, que es repeteix cada setmana, aquest avís
/// es dispara una sola vegada, a [fireAt], i després s'oblida.
@immutable
class DepartureAlert {
  const DepartureAlert({
    required this.fireAt,
    required this.leaveAt,
    required this.lineName,
    required this.stopName,
    this.destinationLabel = '',
  });

  /// Llegeix un avís desat. Retorna `null` si les dades no són vàlides.
  static DepartureAlert? fromJson(Object? json) {
    if (json is! Map) return null;
    final fireAt = _parseDate(json['fireAt']);
    final leaveAt = _parseDate(json['leaveAt']);
    final lineName = json['lineName'];
    final stopName = json['stopName'];
    if (fireAt == null ||
        leaveAt == null ||
        lineName is! String ||
        stopName is! String) {
      return null;
    }
    final destination = json['destinationLabel'];
    return DepartureAlert(
      fireAt: fireAt,
      leaveAt: leaveAt,
      lineName: lineName,
      stopName: stopName,
      destinationLabel: destination is String ? destination : '',
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value is! String) return null;
    return DateTime.tryParse(value)?.toLocal();
  }

  /// Quan s'ha de mostrar la notificació.
  final DateTime fireAt;

  /// Quan s'ha de sortir de l'origen.
  final DateTime leaveAt;

  /// Nom curt de la línia, p. ex. "L3".
  final String lineName;

  /// Parada on s'agafa el vehicle.
  final String stopName;

  /// Nom del destí (p. ex. "Feina"); buit si no se'n sap cap.
  final String destinationLabel;

  /// Minuts que falten per sortir quan arriba l'avís (arrodonit amunt).
  int get minutesBefore {
    final seconds = leaveAt.difference(fireAt).inSeconds;
    return seconds <= 0 ? 0 : (seconds + 59) ~/ 60;
  }

  /// Hora de sortir `HH:MM`.
  String get leaveAtLabel =>
      '${leaveAt.hour.toString().padLeft(2, '0')}:'
      '${leaveAt.minute.toString().padLeft(2, '0')}';

  /// Títol de la notificació.
  String get notificationTitle => destinationLabel.isEmpty
      ? tr('Surt d’aquí a {0} min', [minutesBefore])
      : tr('Surt cap a {0} d’aquí a {1} min', [
          destinationLabel,
          minutesBefore,
        ]);

  /// Text de la notificació.
  String get notificationBody => tr(
    'Agafa {0} a {1}: has de sortir a les {2}.',
    [lineName, stopName, leaveAtLabel],
  );

  Map<String, dynamic> toJson() => {
    'fireAt': fireAt.toUtc().toIso8601String(),
    'leaveAt': leaveAt.toUtc().toIso8601String(),
    'lineName': lineName,
    'stopName': stopName,
    'destinationLabel': destinationLabel,
  };

  @override
  bool operator ==(Object other) =>
      other is DepartureAlert &&
      other.fireAt == fireAt &&
      other.leaveAt == leaveAt &&
      other.lineName == lineName &&
      other.stopName == stopName &&
      other.destinationLabel == destinationLabel;

  @override
  int get hashCode =>
      Object.hash(fireAt, leaveAt, lineName, stopName, destinationLabel);
}
