import 'package:app_mobilicat/features/home/model/expected_delay.dart';
import 'package:app_mobilicat/features/routes/model/arrival_estimate.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/route_congestion.dart';
import 'package:app_mobilicat/features/routes/model/route_reliability.dart';
import 'package:flutter/painting.dart';
import 'package:latlong2/latlong.dart';

/// Lectura de la resposta de `GET /routes` (Taiga #154).
///
/// Format (vegeu la documentació Swagger del backend):
///
/// ```json
/// { "routes": [ {
///     "startTime": "...Z", "endTime": "...Z", "transfers": 1,
///     "reliability": { "score", "level",
///                      "factors": [ { "factor", "value", "penalty" } ] }
///                    | null,
///     // només si s'ha enviat `targetArrival` (US #29):
///     "arrivalEstimate": { "level", "estimatedArrival", "marginSeconds",
///                          "transferRisk" },
///     // només si hi ha dades d'afluència (US #196):
///     "congestionLevel": "LOW" | "MEDIUM" | "HIGH",
///     "stretches": [ {
///       "mode": "WALK" | "BIKE" | "BIKE_SHARE" | "PUBLIC_TRANSPORT",
///       "startTime", "endTime", "distanceMeters",
///       "from": { "name": "Diagonal" | null, "point": GeoJSON Point,
///                 "stationId": estació de bici compartida | null },
///       "to": { ... },
///       "geometry": GeoJSON LineString,
///       // només PUBLIC_TRANSPORT:
///       "transitMode": "SUBWAY", "lineShortName": "L3",
///       "lineLongName", "color": "#1EB53A", "textColor": "#FFFFFF",
///       "headsign", "realtime", "scheduledStartTime",
///       "routeId", from/to/intermediateStops: "stopId",
///       "expectedDelay": { "seconds", "sampleSize" } | null,
///       // ids del planificador, per desar la ruta (#187):
///       "otpMode", "otpTripId", from/to: "otpStopId", "otpStationId",
///       "intermediateStops": [ { "name", "point" } ],
///       // només si hi ha dades d'afluència de la parada:
///       "boardingCongestion", "alightingCongestion":
///           { "level", "factor", "eventsCount" },
///       "alerts": [ { "header", "description" } ]
///     } ]
/// } ] }
/// ```
///
/// Les coordenades GeoJSON són `[longitud, latitud]` i les hores, ISO 8601
/// en UTC.

/// Rutes de la resposta, en l'ordre del backend (la millor primer). Es
/// descarten les que no es poden llegir.
List<Itinerary> parseRoutes(dynamic body) {
  final routes = body is Map ? body['routes'] : null;
  if (routes is! List) return const [];

  return [
    for (final route in routes)
      if (route is Map) ?parseRoute(Map<String, dynamic>.from(route)),
  ];
}

/// Una ruta, o null si no té cap tram vàlid o en té algun d'un mitjà que
/// l'app no ofereix (p. ex. `CAR`): sense aquell tram, la ruta no tindria
/// sentit.
Itinerary? parseRoute(Map<String, dynamic> json) {
  final rawStretches = json['stretches'];
  if (rawStretches is! List) return null;
  if (rawStretches.any((s) => s is Map && _streetMode(s['mode']) == null)) {
    return null;
  }

  final legs = [
    for (final stretch in rawStretches)
      if (stretch is Map) ?parseStretch(Map<String, dynamic>.from(stretch)),
  ];
  return legs.isEmpty
      ? null
      : Itinerary(
          legs: legs,
          reliability: RouteReliability.tryParse(json['reliability']),
          congestionLevel: CongestionLevel.tryParse(json['congestionLevel']),
          arrivalEstimate: ArrivalEstimate.tryParse(json['arrivalEstimate']),
        );
}

/// Un tram (`stretch`), o null si li falten les hores o els extrems.
ItineraryLeg? parseStretch(Map<String, dynamic> json) {
  final start = _time(json['startTime']);
  final end = _time(json['endTime']);
  final from = _place(json['from']);
  final to = _place(json['to']);
  if (start == null || end == null || from == null || to == null) return null;

  final isTransit = json['mode'] == 'PUBLIC_TRANSPORT';
  final LegMode mode;
  if (isTransit) {
    final transitMode = LegMode.fromApi(json['transitMode']?.toString());
    // Un tipus de línia desconegut no ha de convertir el tram en "a peu".
    mode = transitMode.isTransit ? transitMode : LegMode.bus;
  } else {
    final street = _streetMode(json['mode']);
    if (street == null) return null;
    mode = street;
  }

  return ItineraryLeg(
    mode: mode,
    from: from,
    to: to,
    startTime: start,
    endTime: end,
    otp: _otpRef(json),
    scheduledStartTime: isTransit ? _time(json['scheduledStartTime']) : null,
    isRealtime: isTransit && json['realtime'] == true,
    line: isTransit ? _line(json) : null,
    intermediateStops: isTransit ? _stops(json['intermediateStops']) : const [],
    points: _lineString(json['geometry']),
    distanceMeters: _double(json['distanceMeters']),
    alerts: isTransit ? _alerts(json['alerts']) : const [],
    expectedDelay: ExpectedDelay.tryParse(json['expectedDelay']),
    boardingCongestion: StopCongestion.tryParse(json['boardingCongestion']),
    alightingCongestion: StopCongestion.tryParse(json['alightingCongestion']),
    transitIds: isTransit ? _transitIds(json) : null,
  );
}

/// Mitjà d'un tram que no és de transport públic. Sense `mode`, a peu (com
/// feia el backend abans); null si és un mitjà que l'app no ofereix.
/// `PUBLIC_TRANSPORT` també retorna un valor, perquè no és «no ofert».
LegMode? _streetMode(dynamic value) => switch (value) {
  null || 'WALK' || 'PUBLIC_TRANSPORT' => LegMode.walk,
  'BIKE' => LegMode.bike,
  'BIKE_SHARE' => LegMode.bikeShare,
  _ => null,
};

/// Línia i parades del tram a la base de dades del backend.
TransitIds? _transitIds(Map<String, dynamic> json) {
  String? stopId(dynamic place) =>
      place is Map ? _string(place['stopId']) : null;

  final routeId = _string(json['routeId']);
  final from = stopId(json['from']);
  final to = stopId(json['to']);
  if (routeId == null || from == null || to == null) return null;
  final stops = json['intermediateStops'];
  return TransitIds(
    routeId: routeId,
    fromStopId: from,
    toStopId: to,
    intermediateStopIds: [
      if (stops is List)
        for (final stop in stops) ?stopId(stop),
    ],
  );
}

/// Identificadors del planificador (OTP) d'un tram, necessaris per desar la
/// ruta a `/me/favourite-routes` (#187): `otpMode`, `otpTripId` i, a cada
/// extrem, `otpStopId` i `otpStationId`. Null si l'API no envia `otpMode`.
OtpLegRef? _otpRef(Map<String, dynamic> json) {
  final mode = _string(json['otpMode']);
  if (mode == null) return null;

  String? placeId(String place, String key) {
    final value = json[place];
    return value is Map ? _string(value[key]) : null;
  }

  return OtpLegRef(
    mode: mode,
    fromStopId: placeId('from', 'otpStopId'),
    toStopId: placeId('to', 'otpStopId'),
    fromStationId: placeId('from', 'otpStationId'),
    toStationId: placeId('to', 'otpStationId'),
    tripId: _string(json['otpTripId']),
  );
}

/// Color de línia de l'API: hexadecimal `#RRGGBB`. Null si no n'hi ha.
Color? parseHexColor(dynamic value) {
  if (value is! String) return null;
  final hex = value.startsWith('#') ? value.substring(1) : value;
  if (hex.length != 6) return null;
  final rgb = int.tryParse(hex, radix: 16);
  return rgb == null ? null : Color(0xFF000000 | rgb);
}

/// Color neutre per a les línies sense color al feed.
const Color _neutralLineColor = Color(0xFF5A6072);

ItineraryLine _line(Map<String, dynamic> json) {
  final shortName = _string(json['lineShortName']);
  final longName = _string(json['lineLongName']);

  return ItineraryLine(
    // Algunes línies només tenen nom llarg.
    shortName: shortName ?? longName ?? '?',
    color: parseHexColor(json['color']) ?? _neutralLineColor,
    textColor: parseHexColor(json['textColor']) ?? const Color(0xFFFFFFFF),
    headsign: _string(json['headsign']),
  );
}

/// Extrem d'un tram. Sense nom (l'origen i el destí demanats) queda buit:
/// el nom el posa l'app amb [Itinerary.withEndpointNames].
ItineraryPlace? _place(dynamic value) {
  if (value is! Map) return null;
  final point = _point(value['point']);
  if (point == null) return null;
  return ItineraryPlace(
    name: _string(value['name']) ?? '',
    point: point,
    stationId: _string(value['stationId']),
  );
}

List<ItineraryStop> _stops(dynamic value) {
  if (value is! List) return const [];
  return [
    for (final stop in value)
      if (stop is Map && _point(stop['point']) != null)
        ItineraryStop(
          name: _string(stop['name']) ?? 'Parada',
          point: _point(stop['point'])!,
        ),
  ];
}

List<ItineraryAlert> _alerts(dynamic value) {
  if (value is! List) return const [];

  // Una mateixa incidència pot afectar diversos trams: el backend la repeteix
  // sencera a cada un, amb el mateix id.
  return [
    for (final alert in value)
      if (alert is Map)
        if (_string(alert['header']) ?? _string(alert['description'])
            case final title?)
          ItineraryAlert(
            id: _string(alert['id']),
            title: title,
            description: _string(alert['header']) == null
                ? null
                : _string(alert['description']),
          ),
  ];
}

/// GeoJSON Point `[lon, lat]`.
LatLng? _point(dynamic value) {
  final coordinates = value is Map ? value['coordinates'] : null;
  return _position(coordinates);
}

/// GeoJSON LineString `[[lon, lat], ...]`.
List<LatLng> _lineString(dynamic value) {
  final coordinates = value is Map ? value['coordinates'] : null;
  if (coordinates is! List) return const [];
  return [for (final position in coordinates) ?_position(position)];
}

LatLng? _position(dynamic value) {
  if (value is! List || value.length < 2) return null;
  final lon = _double(value[0]);
  final lat = _double(value[1]);
  return lon == null || lat == null ? null : LatLng(lat, lon);
}

DateTime? _time(dynamic value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

double? _double(dynamic value) => value is num ? value.toDouble() : null;

String? _string(dynamic value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
