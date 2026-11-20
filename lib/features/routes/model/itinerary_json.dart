import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

// Lectura de la resposta de `GET /itineraries` (Taiga #154) al model
// Itinerary.
//
// El format de resposta és el de #149, que encara no està publicat a Swagger.
// Per no dependre'n, s'accepten els noms de camp més probables: els del
// nostre backend (colors com a enter 0xRRGGBBAA, hores ISO, GeoJSON) i els
// d'OTP, d'on surten les dades (hores en mil·lisegons, colors en hexadecimal,
// geometria en polilínia codificada). Si el backend tria uns altres noms,
// només cal canviar aquest fitxer.

const _defaultLineColor = Color(0xFF2B3A67);

/// Llegeix la resposta sencera: `{"itineraries": [...]}` o directament una
/// llista. Els itineraris sense trams vàlids es descarten.
List<Itinerary> parseItineraries(dynamic body) {
  final raw = body is Map ? (body['itineraries'] ?? body['plans']) : body;
  if (raw is! List) return const [];

  return raw
      .whereType<Map<dynamic, dynamic>>()
      .map((item) => parseItinerary(Map<String, dynamic>.from(item)))
      .nonNulls
      .toList();
}

/// Un itinerari, o null si no té cap tram vàlid.
Itinerary? parseItinerary(Map<String, dynamic> json) {
  final rawLegs = json['legs'];
  if (rawLegs is! List) return null;

  final legs = rawLegs
      .whereType<Map<dynamic, dynamic>>()
      .map((item) => parseLeg(Map<String, dynamic>.from(item)))
      .nonNulls
      .toList();

  return legs.isEmpty ? null : Itinerary(legs: legs);
}

/// Un tram, o null si li falten el mode, els llocs o les hores.
ItineraryLeg? parseLeg(Map<String, dynamic> json) {
  final from = _place(json['from']);
  final to = _place(json['to']);
  final start = _time(json['startTime'] ?? json['start'] ?? json['departure']);
  final end = _time(json['endTime'] ?? json['end'] ?? json['arrival']);
  if (from == null || to == null || start == null || end == null) return null;

  final mode = LegMode.fromApi(json['mode']?.toString());

  var scheduled = _time(
    json['scheduledStartTime'] ?? json['scheduledDeparture'],
  );
  // OTP no dona l'hora teòrica sinó el retard en segons.
  final delaySeconds = _number(json['departureDelay']);
  if (scheduled == null && delaySeconds != null && delaySeconds != 0) {
    scheduled = start.subtract(Duration(seconds: delaySeconds.round()));
  }

  final realtime =
      json['realtime'] == true ||
      json['isRealtime'] == true ||
      json['realTime'] == true ||
      json['timeSource']?.toString().toUpperCase() == 'REALTIME';

  return ItineraryLeg(
    mode: mode,
    from: from,
    to: to,
    startTime: start,
    endTime: end,
    otp: _otpRef(json),
    scheduledStartTime: scheduled,
    isRealtime: realtime,
    line: mode.isTransit ? _line(json) : null,
    intermediateStops: _stops(json['intermediateStops'] ?? json['stops']),
    points: _geometry(
      json['geometry'] ?? json['legGeometry'] ?? json['geom'] ?? json['points'],
    ),
    distanceMeters: _number(json['distanceMeters'] ?? json['distance']),
    alerts: _alerts(json['alerts']),
  );
}

/// Identificadors d'OTP del tram, o null si no hi ha ni el mode.
OtpLegRef? _otpRef(Map<String, dynamic> json) {
  final mode = _text(json['mode']);
  if (mode == null) return null;

  final from = json['from'];
  final to = json['to'];
  final trip = json['trip'];

  return OtpLegRef(
    mode: mode,
    fromStopId: _stopId(from),
    toStopId: _stopId(to),
    fromStationId: _stationId(from),
    toStationId: _stationId(to),
    tripId: trip is Map
        ? _text(trip['gtfsId'] ?? trip['id'])
        : _text(json['tripId'] ?? json['tripGtfsId']),
  );
}

String? _stopId(dynamic place) {
  if (place is! Map) return null;
  final stop = place['stop'];
  if (stop is Map) return _text(stop['gtfsId'] ?? stop['id']);
  return _text(place['stopId'] ?? place['gtfsId']);
}

String? _stationId(dynamic place) {
  if (place is! Map) return null;
  final station = place['vehicleRentalStation'];
  if (station is Map) return _text(station['stationId'] ?? station['id']);
  return _text(place['stationId']);
}

String? _text(dynamic value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}

ItineraryPlace? _place(dynamic value) {
  if (value is! Map) return null;
  final point = _point(value);
  if (point == null) return null;
  final name = value['name']?.toString().trim();
  return ItineraryPlace(
    name: name == null || name.isEmpty ? 'Punt del mapa' : name,
    point: point,
  );
}

/// Punt d'un lloc: `lat`/`lon`, `latitude`/`longitude` o GeoJSON `geom`.
LatLng? _point(Map<dynamic, dynamic> value) {
  final lat = _number(value['lat'] ?? value['latitude']);
  final lon = _number(value['lon'] ?? value['lng'] ?? value['longitude']);
  if (lat != null && lon != null) return LatLng(lat, lon);

  final geom = value['geom'] ?? value['position'];
  final coordinates = geom is Map ? geom['coordinates'] : null;
  if (coordinates is List && coordinates.length >= 2) {
    final geoLon = _number(coordinates[0]);
    final geoLat = _number(coordinates[1]);
    if (geoLat != null && geoLon != null) return LatLng(geoLat, geoLon);
  }
  return null;
}

ItineraryLine _line(Map<String, dynamic> json) {
  final route = json['route'] ?? json['line'];
  final source = route is Map ? Map<String, dynamic>.from(route) : json;

  final name =
      (source['shortName'] ??
              source['routeShortName'] ??
              json['routeShortName'] ??
              source['longName'] ??
              source['routeLongName'] ??
              '')
          .toString()
          .trim();

  final headsign =
      (json['headsign'] ??
              json['tripHeadsign'] ??
              (json['trip'] is Map
                  ? (json['trip'] as Map)['tripHeadsign']
                  : null))
          ?.toString()
          .trim();

  return ItineraryLine(
    shortName: name.isEmpty ? '?' : name,
    color:
        parseLineColor(
          source['color'] ?? source['routeColor'] ?? json['routeColor'],
        ) ??
        _defaultLineColor,
    textColor:
        parseLineColor(
          source['textColor'] ??
              source['routeTextColor'] ??
              json['routeTextColor'],
        ) ??
        Colors.white,
    headsign: headsign == null || headsign.isEmpty ? null : headsign,
  );
}

/// Color d'una línia: enter 0xRRGGBBAA (el nostre backend) o text en
/// hexadecimal, amb `#` o sense ("E02B28", com a OTP i GTFS).
Color? parseLineColor(dynamic value) {
  int? rgba;
  if (value is int) {
    rgba = value;
  } else if (value is String) {
    final text = value.trim().replaceFirst('#', '');
    final isHex = RegExp(r'^[0-9a-fA-F]+$').hasMatch(text);
    if (isHex && text.length == 6) {
      rgba = (int.parse(text, radix: 16) << 8) | 0xFF;
    } else if (isHex && text.length == 8) {
      rgba = int.parse(text, radix: 16);
    } else {
      rgba = int.tryParse(text);
    }
  }
  if (rgba == null) return null;

  final alpha = rgba & 0xFF;
  if (alpha == 0) return null;
  return Color((alpha << 24) | ((rgba >> 8) & 0xFFFFFF));
}

List<ItineraryStop> _stops(dynamic value) {
  if (value is! List) return const [];
  final stops = <ItineraryStop>[];
  for (final item in value) {
    if (item is! Map) continue;
    final point = _point(item);
    if (point == null) continue;
    final name = item['name']?.toString().trim();
    stops.add(
      ItineraryStop(
        name: name == null || name.isEmpty ? 'Parada' : name,
        point: point,
        time: _time(item['arrival'] ?? item['time'] ?? item['departure']),
      ),
    );
  }
  return stops;
}

/// Recorregut: GeoJSON LineString, llista de `[lon, lat]` o polilínia
/// codificada d'OTP (`{"points": "..."}` o el text directament).
List<LatLng> _geometry(dynamic value) {
  if (value is String) return decodePolyline(value);
  if (value is Map) {
    final points = value['points'];
    if (points is String) return decodePolyline(points);
    return _geometry(value['coordinates']);
  }
  if (value is List) {
    final result = <LatLng>[];
    for (final item in value) {
      if (item is List && item.length >= 2) {
        final lon = _number(item[0]);
        final lat = _number(item[1]);
        if (lat != null && lon != null) result.add(LatLng(lat, lon));
      } else if (item is Map) {
        final point = _point(item);
        if (point != null) result.add(point);
      }
    }
    return result;
  }
  return const [];
}

/// Descodifica una polilínia de Google/OTP (precisió 5).
List<LatLng> decodePolyline(String encoded) {
  final points = <LatLng>[];
  var index = 0;
  var lat = 0;
  var lon = 0;

  /// Següent valor, o null si la polilínia s'acaba a mitges.
  int? next() {
    var result = 0;
    var shift = 0;
    while (index < encoded.length) {
      final byte = encoded.codeUnitAt(index++) - 63;
      result |= (byte & 0x1F) << shift;
      shift += 5;
      if (byte < 0x20) {
        return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
      }
    }
    return null;
  }

  while (index < encoded.length) {
    final dLat = next();
    final dLon = next();
    // Polilínia incompleta: es retorna el que s'ha pogut llegir.
    if (dLat == null || dLon == null) break;
    lat += dLat;
    lon += dLon;
    points.add(LatLng(lat / 1e5, lon / 1e5));
  }
  return points;
}

List<ItineraryAlert> _alerts(dynamic value) {
  if (value is! List) return const [];
  final alerts = <ItineraryAlert>[];
  for (final item in value) {
    if (item is! Map) continue;
    final title =
        (item['header'] ??
                item['title'] ??
                item['alertHeaderText'] ??
                item['headerText'])
            ?.toString()
            .trim();
    if (title == null || title.isEmpty) continue;
    final description = (item['description'] ?? item['alertDescriptionText'])
        ?.toString()
        .trim();
    alerts.add(
      ItineraryAlert(
        title: title,
        description: description == null || description.isEmpty
            ? null
            : description,
      ),
    );
  }
  return alerts;
}

/// Hora: text ISO 8601 o mil·lisegons des de 1970 (com a OTP).
DateTime? _time(dynamic value) {
  if (value is num) {
    return DateTime.fromMillisecondsSinceEpoch(value.toInt()).toLocal();
  }
  if (value is String) return DateTime.tryParse(value)?.toLocal();
  return null;
}

double? _number(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}
