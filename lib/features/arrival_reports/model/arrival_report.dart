import 'package:app_mobilicat/core/l10n/l10n.dart';

/// Cos de `POST /arrival-reports`: l'usuari diu que un vehicle de [routeId]
/// acaba d'arribar a [stopId]. L'usuari surt del token, l'hora del rellotge
/// del servidor i el viatge el troba el servidor.
class ArrivalReportRequest {
  const ArrivalReportRequest({
    required this.stopId,
    required this.routeId,
    this.directionId,
  });

  final String stopId;
  final String routeId;

  /// Pista per a parades servides en els dos sentits; opcional.
  final bool? directionId;

  Map<String, dynamic> toJson() => {
    'stopId': stopId,
    'routeId': routeId,
    if (directionId != null) 'directionId': directionId,
  };
}

/// Estat d'un report segons el backend.
enum ArrivalReportStatus {
  /// Ja hi ha prou reports d'usuaris: es publica.
  published,

  /// Encara cal que altres usuaris ho confirmin.
  pending;

  /// Null si el valor és desconegut.
  static ArrivalReportStatus? fromApi(Object? value) =>
      switch (value?.toString().trim().toUpperCase()) {
        'PUBLISHED' => ArrivalReportStatus.published,
        'PENDING' => ArrivalReportStatus.pending,
        _ => null,
      };
}

/// Resposta 201 de `POST /arrival-reports`. Tots els camps poden faltar.
class ArrivalReportResult {
  const ArrivalReportResult({
    this.reportId,
    this.tripSourceId,
    this.serviceDate,
    this.stopSequence,
    this.headsign,
    this.scheduledArrival,
    this.observedAt,
    this.delaySeconds,
    this.status,
    this.isAmbiguous = false,
  });

  /// Null si [json] no és un objecte. Mai no llança.
  static ArrivalReportResult? tryParse(Object? json) {
    if (json is! Map) return null;
    return ArrivalReportResult(
      reportId: _string(json['reportId']),
      tripSourceId: _string(json['tripSourceId']),
      serviceDate: _string(json['serviceDate']),
      stopSequence: _int(json['stopSequence']),
      headsign: _string(json['headsign']),
      scheduledArrival: _date(json['scheduledArrival']),
      observedAt: _date(json['observedAt']),
      delaySeconds: _int(json['delaySeconds']),
      status: ArrivalReportStatus.fromApi(json['status']),
      isAmbiguous: json['isAmbiguous'] == true,
    );
  }

  final String? reportId;
  final String? tripSourceId;
  final String? serviceDate;
  final int? stopSequence;
  final String? headsign;

  /// Hora teòrica d'arribada del viatge (en hora local).
  final DateTime? scheduledArrival;

  /// Hora en què el servidor ha rebut el report (en hora local).
  final DateTime? observedAt;

  /// Retard en segons (negatiu = avançat).
  final int? delaySeconds;
  final ArrivalReportStatus? status;

  /// Un altre vehicle de la línia era esperat quasi igual de a prop: el report
  /// podria ser d'aquell.
  final bool isAmbiguous;

  /// Retard arrodonit a minuts, o null si no es coneix.
  int? get delayMinutes {
    final seconds = delaySeconds;
    if (seconds == null) return null;
    return (seconds / 60).round();
  }

  /// «+4 min», «puntual» (menys d'un minut de diferència) o «1 min avançat».
  String? get delayText {
    final seconds = delaySeconds;
    if (seconds == null) return null;
    if (seconds.abs() < 60) return tr('puntual');
    final minutes = delayMinutes!;
    if (minutes > 0) return tr('+{0} min', [minutes]);
    return tr('{0} min avançat', [minutes.abs()]);
  }

  /// Resum per a l'usuari: «Reportat: 08:05 cap a Igualada, +4 min».
  ///
  /// Si el backend no ha retornat l'hora o el destí, es fan servir
  /// [fallbackDestination] (el de la sortida triada) o [fallbackLine].
  String summary({String? fallbackDestination, String? fallbackLine}) {
    final time = scheduledArrival == null
        ? null
        : formatReportTime(scheduledArrival!);
    final destination = headsign ?? fallbackDestination;

    final String place;
    if (time != null && destination != null) {
      place = tr('{0} cap a {1}', [time, destination]);
    } else if (destination != null) {
      place = tr('cap a {0}', [destination]);
    } else if (time != null) {
      place = time;
    } else {
      place = fallbackLine ?? '';
    }

    final parts = [if (place.isNotEmpty) place, ?delayText];
    if (parts.isEmpty) return tr('Reportat');
    return tr('Reportat: {0}', [parts.join(', ')]);
  }

  static String? _string(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static int? _int(Object? value) {
    if (value is num) return value.isFinite ? value.round() : null;
    return int.tryParse(value?.toString() ?? '');
  }

  static DateTime? _date(Object? value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString())?.toLocal();
  }
}

/// Hora en format HH:mm, en l'hora local del dispositiu.
String formatReportTime(DateTime time) {
  final local = time.toLocal();
  final hours = local.hour.toString().padLeft(2, '0');
  final minutes = local.minute.toString().padLeft(2, '0');
  return '$hours:$minutes';
}
