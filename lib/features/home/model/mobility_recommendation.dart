import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/itinerary_json.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// Origen o destí d'una recomanació: el nom que veu l'usuari i, si se'n
/// coneix, el punt. Mateix format que els llocs dels trajectes programats
/// (`{"name": "...", "lat": 41.38, "lon": 2.17}`).
@immutable
class RecommendationPlace {
  const RecommendationPlace({required this.label, this.point});

  /// Retorna null si no hi ha nom.
  static RecommendationPlace? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    if (name is! String || name.trim().isEmpty) return null;
    final lat = json['lat'];
    final lon = json['lon'];
    return RecommendationPlace(
      label: name.trim(),
      point: lat is num && lon is num
          ? LatLng(lat.toDouble(), lon.toDouble())
          : null,
    );
  }

  final String label;
  final LatLng? point;
}

/// Què cal fer ara per fer el trajecte habitual: quan sortir i quina línia
/// agafar. Pot faltar a una recomanació (el backend ha detectat el patró però
/// encara no té cap sortida per proposar).
@immutable
class RecommendationSuggestion {
  const RecommendationSuggestion({
    required this.leaveAt,
    this.vehicleDeparture,
    this.lineName,
    this.lineColor,
    this.lineTextColor,
    this.stopName,
  });

  /// Retorna null si no hi ha una hora de sortir vàlida.
  static RecommendationSuggestion? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final leaveAt = _dateTime(json['leaveAt']);
    if (leaveAt == null) return null;

    final line = json['line'];
    final lineMap = line is Map ? line : const <Object?, Object?>{};
    final lineName = _text(lineMap['shortName']);
    final stopName = _text(json['stopName']);

    return RecommendationSuggestion(
      leaveAt: leaveAt,
      vehicleDeparture: _dateTime(json['vehicleDeparture']),
      lineName: lineName,
      lineColor: parseHexColor(lineMap['color']),
      lineTextColor: parseHexColor(lineMap['textColor']),
      stopName: stopName,
    );
  }

  /// Quan s'ha de sortir de l'origen.
  final DateTime leaveAt;

  /// Quan surt el vehicle de la parada.
  final DateTime? vehicleDeparture;

  /// Nom curt de la línia, p. ex. "L3".
  final String? lineName;
  final Color? lineColor;
  final Color? lineTextColor;

  /// Parada on s'agafa el vehicle.
  final String? stopName;

  /// Minuts que falten per sortir, arrodonits amunt (amb 4 min 10 s en
  /// queden 5). Zero o negatiu si ja és hora de sortir.
  int minutesUntilLeave(DateTime now) {
    final seconds = leaveAt.difference(now).inSeconds;
    return seconds <= 0 ? 0 : (seconds + 59) ~/ 60;
  }

  /// «Surt en 10 min», «Surt en 1 h 5 min» o «Surt ara».
  String headline(DateTime now) {
    final minutes = minutesUntilLeave(now);
    if (minutes <= 0) return tr('Surt ara');
    if (minutes >= 60) {
      return tr('Surt en {0} h {1} min', [minutes ~/ 60, minutes % 60]);
    }
    return tr('Surt en {0} min', [minutes]);
  }

  /// L'hora de sortir ja fa massa que ha passat: no té sentit mostrar-la.
  bool isStale(DateTime now, {Duration grace = const Duration(minutes: 5)}) =>
      now.difference(leaveAt) > grace;

  Map<String, dynamic> toJson() => {
    'leaveAt': leaveAt.toUtc().toIso8601String(),
    'vehicleDeparture': ?vehicleDeparture?.toUtc().toIso8601String(),
    if (lineName != null)
      'line': {
        'shortName': lineName,
        if (lineColor != null) 'color': _hex(lineColor!),
        if (lineTextColor != null) 'textColor': _hex(lineTextColor!),
      },
    if (stopName != null) 'stopName': stopName,
  };
}

/// Trajecte que l'usuari fa sovint, detectat pel backend a partir dels
/// trajectes que busca i fa (US #30), amb la proposta per a ara.
///
/// Tots els camps encaixen amb un trajecte programat (US #269): origen i
/// destí amb nom i punt, dies de la setmana, hora del dia i si és de sortida
/// o d'arribada. Així «Programa'l» (#336) només ha de copiar-los.
///
/// ## Proposta de JSON per al backend (#333)
///
/// `GET /users/me/recommendations` retorna les recomanacions que toca
/// mostrar ara, de més a menys rellevant (llista buida si no n'hi ha o si
/// l'usuari les té desactivades). `suggestion` és `null` quan hi ha el patró
/// però no hi ha cap sortida per proposar. `type` és `home`, `work`,
/// `university` o `custom`; `timeMode`, `DEPART_AT` o `ARRIVE_BY`.
///
/// ```json
/// {
///   "recommendations": [
///     {
///       "id": "rec_42",
///       "origin": {"name": "Casa", "lat": 41.387, "lon": 2.17},
///       "destination": {
///         "name": "Feina", "type": "work", "lat": 41.4, "lon": 2.19
///       },
///       "pattern": {
///         "weekdays": ["monday", "tuesday", "wednesday"],
///         "time": "08:30",
///         "timeMode": "DEPART_AT",
///         "timesSeen": 12,
///         "confidence": 0.85
///       },
///       "suggestion": {
///         "leaveAt": "2026-12-14T07:20:00Z",
///         "vehicleDeparture": "2026-12-14T07:28:00Z",
///         "line": {
///           "shortName": "L3", "color": "#33A02C", "textColor": "#FFFFFF"
///         },
///         "stopName": "Plaça Catalunya"
///       },
///       "reason": "Hi vas els feiners cap a les 08:30"
///     }
///   ]
/// }
/// ```
///
/// Els dies i hores del patró són locals de l'usuari; les de `suggestion`,
/// instants ISO 8601. Descartar («Ara no» i «No m'ho tornis a suggerir»)
/// quedaria per a un `POST /users/me/recommendations/{id}/dismiss`.
@immutable
class MobilityRecommendation {
  const MobilityRecommendation({
    required this.id,
    required this.origin,
    required this.destination,
    required this.weekdays,
    required this.usualMinuteOfDay,
    this.destinationKind = FrequentPlaceType.custom,
    this.timePreference = TimePreference.departAt,
    this.timesSeen = 0,
    this.confidence,
    this.suggestion,
    this.reason,
  });

  /// Llegeix una recomanació; retorna null si falta alguna cosa essencial
  /// (id, origen, destí, dies o hora), perquè no es pinti una targeta
  /// a mitges.
  static MobilityRecommendation? tryFromJson(Object? json) {
    if (json is! Map) return null;

    final id = json['id']?.toString().trim() ?? '';
    final origin = RecommendationPlace.tryFromJson(json['origin']);
    final destination = RecommendationPlace.tryFromJson(json['destination']);
    final pattern = json['pattern'];
    if (id.isEmpty ||
        origin == null ||
        destination == null ||
        pattern is! Map) {
      return null;
    }

    final days = pattern['weekdays'];
    final weekdays = <Weekday>{
      if (days is List)
        for (final day in days) ?Weekday.fromApi(day),
    };
    final minute = _minuteOfDay(pattern['time']);
    if (weekdays.isEmpty || minute == null) return null;

    final type = (json['destination'] as Map)['type'];
    final confidence = pattern['confidence'];
    final timesSeen = pattern['timesSeen'];
    final reason = _text(json['reason']);

    return MobilityRecommendation(
      id: id,
      origin: origin,
      destination: destination,
      destinationKind: FrequentPlaceType.values.firstWhere(
        (kind) => kind.apiValue == type,
        orElse: () => FrequentPlaceType.custom,
      ),
      weekdays: [
        for (final day in Weekday.values)
          if (weekdays.contains(day)) day,
      ],
      usualMinuteOfDay: minute,
      timePreference:
          TimePreference.fromApi(pattern['timeMode']) ??
          TimePreference.departAt,
      timesSeen: timesSeen is int && timesSeen > 0 ? timesSeen : 0,
      confidence: confidence is num
          ? confidence.toDouble().clamp(0.0, 1.0)
          : null,
      suggestion: RecommendationSuggestion.tryFromJson(json['suggestion']),
      reason: reason,
    );
  }

  /// Llegeix la resposta del backend (`{"recommendations": [...]}` o
  /// directament la llista) i se salta les que no són vàlides.
  static List<MobilityRecommendation> listFromJson(Object? json) {
    final items = json is Map ? json['recommendations'] : json;
    if (items is! List) return const [];
    return [for (final item in items) ?tryFromJson(item)];
  }

  final String id;
  final RecommendationPlace origin;
  final RecommendationPlace destination;

  /// Tipus del destí, per a la icona i el títol («Cap a la feina?»).
  final FrequentPlaceType destinationKind;

  /// Dies de la setmana en què sol fer el trajecte, en ordre de setmana.
  final List<Weekday> weekdays;

  /// Hora habitual, en minuts des de mitjanit (8:30 → 510).
  final int usualMinuteOfDay;

  /// Si l'hora habitual és de sortida o d'arribada.
  final TimePreference timePreference;

  /// Quantes vegades ha fet el trajecte en aquest patró.
  final int timesSeen;

  /// Seguretat del patró, de 0 a 1, si el backend la dóna.
  final double? confidence;

  /// Proposta per a ara; null si encara no hi ha cap sortida.
  final RecommendationSuggestion? suggestion;

  /// Explicació escrita pel backend; només es fa servir si no es pot
  /// generar la del patró.
  final String? reason;

  /// Hora habitual com a «08:30».
  String get usualTimeLabel {
    final hours = (usualMinuteOfDay ~/ 60).toString().padLeft(2, '0');
    final minutes = (usualMinuteOfDay % 60).toString().padLeft(2, '0');
    return '$hours:$minutes';
  }

  /// Títol de la targeta, en forma de pregunta: «Cap a la feina?», «Cap a
  /// casa?»... Per a la resta de llocs, amb el seu nom.
  String get title => switch (destinationKind) {
    FrequentPlaceType.home => tr('Cap a casa?'),
    FrequentPlaceType.work => tr('Cap a la feina?'),
    FrequentPlaceType.university => tr('Cap a la universitat?'),
    FrequentPlaceType.custom => tr('Cap a {0}?', [destination.label]),
  };

  /// «Feiners cap a les 08:30», «Cada dia cap a les 08:30», «Dl Dc cap a les
  /// 08:30»; si l'hora és d'arribada, «... arribant a les 08:30».
  String get patternText => tr(
    timePreference == TimePreference.arriveBy
        ? '{0} arribant a les {1}'
        : '{0} cap a les {1}',
    [weekdaysLabel(weekdays), usualTimeLabel],
  );

  /// Per què es proposa: «Ho fas habitualment: Feiners cap a les 08:30».
  String get explanation => tr('Ho fas habitualment: {0}', [patternText]);

  /// «Hi acostumes a anar: Feiners cap a les 08:30», per a la targeta sense
  /// sortida (el títol ja diu cap on).
  String get compactText => tr('Hi acostumes a anar: {0}', [patternText]);

  Map<String, dynamic> toJson() => {
    'id': id,
    'origin': _placeJson(origin),
    'destination': {
      ..._placeJson(destination),
      'type': destinationKind.apiValue,
    },
    'pattern': {
      'weekdays': [for (final day in weekdays) day.apiValue],
      'time': usualTimeLabel,
      'timeMode': timePreference.apiValue,
      'timesSeen': timesSeen,
      if (confidence != null) 'confidence': confidence,
    },
    'suggestion': ?suggestion?.toJson(),
    'reason': ?reason,
  };
}

Map<String, dynamic> _placeJson(RecommendationPlace place) => {
  'name': place.label,
  if (place.point != null) 'lat': place.point!.latitude,
  if (place.point != null) 'lon': place.point!.longitude,
};

String? _text(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}

DateTime? _dateTime(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

/// «08:30» → 510. Null si no és una hora vàlida.
int? _minuteOfDay(Object? value) {
  if (value is! String) return null;
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
  if (match == null) return null;
  final hours = int.parse(match.group(1)!);
  final minutes = int.parse(match.group(2)!);
  if (hours > 23 || minutes > 59) return null;
  return hours * 60 + minutes;
}

String _hex(Color color) {
  final rgb = color.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}
