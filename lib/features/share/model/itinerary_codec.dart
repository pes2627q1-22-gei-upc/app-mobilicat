import 'dart:convert';
import 'dart:math' as math;

import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:archive/archive.dart';
import 'package:flutter/painting.dart';
import 'package:latlong2/latlong.dart';

/// Itinerari sencer dins d'un enllaç (US #290): els trams, les línies, les
/// parades, les hores i el recorregut, comprimits en text per a una adreça.
///
/// No hi van les incidències ni el temps real: quan s'obre l'enllaç ja poden
/// haver canviat.
abstract final class ItineraryCodec {
  static const int _version = 1;
  static const int _maxLegs = 20;

  /// Els navegadors, els xats i el servidor accepten adreces més llargues.
  static const int maxLength = 6000;

  /// Metres que es pot apartar el recorregut dibuixat del real.
  static const double _toleranceMeters = 5;

  /// Null si passa de [limit] caràcters; per defecte, els d'un enllaç.
  static String? encode(Itinerary itinerary, {int limit = maxLength}) {
    final legs = itinerary.legs;
    if (legs.isEmpty || legs.length > _maxLegs) return null;
    final start = _seconds(itinerary.startTime);
    final json = jsonEncode([
      _version,
      start,
      for (final leg in legs) _leg(leg, start),
    ]);
    final bytes = const ZLibEncoder().encodeBytes(utf8.encode(json), level: 9);
    final text = base64Url.encode(bytes).replaceAll('=', '');
    return text.length > limit ? null : text;
  }

  /// Null si el text no és un itinerari vàlid: ve de fora i pot estar tallat.
  static Itinerary? tryDecode(String? text, {int limit = maxLength}) {
    if (text == null || text.isEmpty || text.length > limit) return null;
    try {
      final bytes = const ZLibDecoder().decodeBytes(
        base64Url.decode(base64Url.normalize(text)),
        verify: true,
      );
      final json = _list(jsonDecode(utf8.decode(bytes)), 3);
      if (json[0] != _version) return null;
      final start = _int(json[1]);
      final legs = [
        for (final leg in json.skip(2)) _readLeg(_list(leg, 10), start),
      ];
      if (legs.isEmpty || legs.length > _maxLegs) return null;
      return Itinerary(legs: legs);
    } on Object {
      return null;
    }
  }

  static int _seconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;

  static DateTime _time(int seconds) =>
      DateTime.fromMillisecondsSinceEpoch(seconds * 1000);

  // ── Lectura ──────────────────────────────────────────────────────────
  // A la web, la versió de producció no comprova ni els `as` ni els índexs:
  // s'ha de fer aquí.

  static List<dynamic> _list(Object? value, int minLength) =>
      value is List && value.length >= minLength
      ? value
      : throw const FormatException('Llista');

  static int _int(Object? value) =>
      value is int ? value : throw const FormatException('Nombre');

  static String _text(Object? value) =>
      value is String ? value : throw const FormatException('Text');

  static String? _textOrNull(Object? value) =>
      value == null ? null : _text(value);

  // ── Trams ────────────────────────────────────────────────────────────

  static List<Object?> _leg(ItineraryLeg leg, int start) {
    final line = leg.line;
    final otp = leg.otp;
    final ids = leg.transitIds;
    return [
      leg.mode.name,
      _seconds(leg.startTime) - start,
      _seconds(leg.endTime) - start,
      leg.distanceMeters?.round(),
      _place(leg.from),
      _place(leg.to),
      _polyline(_simplify(leg.points)),
      if (line == null)
        null
      else
        [
          line.shortName,
          line.color.toARGB32(),
          line.textColor.toARGB32(),
          line.headsign,
        ],
      [for (final stop in leg.intermediateStops) stop.name],
      _polyline([for (final stop in leg.intermediateStops) stop.point]),
      // Per poder desar la ruta rebuda (#187)
      if (otp != null)
        [
          otp.mode,
          otp.fromStopId,
          otp.toStopId,
          otp.fromStationId,
          otp.toStationId,
          otp.tripId,
        ]
      else if (ids != null)
        null,
      // La línia i les parades de la base de dades: amb elles es desa
      if (ids != null) [ids.routeId, ids.fromStopId, ids.toStopId],
    ];
  }

  static ItineraryLeg _readLeg(List<dynamic> json, int start) {
    final startTime = _time(start + _int(json[1]));
    final endTime = _time(start + _int(json[2]));
    if (endTime.isBefore(startTime)) throw const FormatException('Hores');
    final line = json[7] == null ? null : _list(json[7], 4);
    final names = _list(json[8], 0);
    final points = _readPolyline(_text(json[9]));
    if (points.length != names.length) throw const FormatException('Parades');
    final otp = json.length > 10 && json[10] != null
        ? _list(json[10], 6)
        : null;
    final ids = json.length > 11 ? _list(json[11], 3) : null;
    return ItineraryLeg(
      mode: LegMode.values.byName(_text(json[0])),
      startTime: startTime,
      endTime: endTime,
      distanceMeters: json[3] == null ? null : _int(json[3]).toDouble(),
      from: _readPlace(_list(json[4], 2)),
      to: _readPlace(_list(json[5], 2)),
      points: _readPolyline(_text(json[6])),
      line: line == null
          ? null
          : ItineraryLine(
              shortName: _text(line[0]),
              color: Color(_int(line[1])),
              textColor: Color(_int(line[2])),
              headsign: _textOrNull(line[3]),
            ),
      intermediateStops: [
        for (final (i, name) in names.indexed)
          ItineraryStop(name: _text(name), point: points[i]),
      ],
      otp: otp == null
          ? null
          : OtpLegRef(
              mode: _text(otp[0]),
              fromStopId: _textOrNull(otp[1]),
              toStopId: _textOrNull(otp[2]),
              fromStationId: _textOrNull(otp[3]),
              toStationId: _textOrNull(otp[4]),
              tripId: _textOrNull(otp[5]),
            ),
      transitIds: ids == null
          ? null
          : TransitIds(
              routeId: _text(ids[0]),
              fromStopId: _text(ids[1]),
              toStopId: _text(ids[2]),
            ),
    );
  }

  static List<Object?> _place(ItineraryPlace place) => [
    place.name,
    _polyline([place.point]),
    if (place.stationId != null) place.stationId,
  ];

  static ItineraryPlace _readPlace(List<dynamic> json) => ItineraryPlace(
    name: _text(json[0]),
    point: _readPolyline(_text(json[1])).single,
    stationId: json.length > 2 ? _text(json[2]) : null,
  );

  // ── Recorreguts ──────────────────────────────────────────────────────

  /// Format «encoded polyline» amb 5 decimals (un metre).
  static String _polyline(List<LatLng> points) {
    final out = StringBuffer();
    void write(int delta) {
      var value = delta < 0 ? -delta * 2 - 1 : delta * 2;
      while (value >= 32) {
        out.writeCharCode(value % 32 + 32 + 63);
        value ~/= 32;
      }
      out.writeCharCode(value + 63);
    }

    var lat = 0;
    var lon = 0;
    for (final point in points) {
      final nextLat = (point.latitude * 1e5).round();
      final nextLon = (point.longitude * 1e5).round();
      write(nextLat - lat);
      write(nextLon - lon);
      lat = nextLat;
      lon = nextLon;
    }
    return out.toString();
  }

  static List<LatLng> _readPolyline(String text) {
    final points = <LatLng>[];
    var index = 0;
    int read() {
      var value = 0;
      var factor = 1;
      while (true) {
        if (index >= text.length || factor > 1 << 30) {
          throw const FormatException('Recorregut');
        }
        final part = text.codeUnitAt(index++) - 63;
        if (part < 0 || part > 63) throw const FormatException('Recorregut');
        value += part % 32 * factor;
        if (part < 32) break;
        factor *= 32;
      }
      return value.isOdd ? -(value + 1) ~/ 2 : value ~/ 2;
    }

    var lat = 0;
    var lon = 0;
    while (index < text.length) {
      lat += read();
      lon += read();
      if (lat.abs() > 90 * 1e5 || lon.abs() > 180 * 1e5) {
        throw const FormatException('Coordenades');
      }
      points.add(LatLng(lat / 1e5, lon / 1e5));
    }
    return points;
  }

  /// Treu els punts que no canvien el dibuix (Douglas-Peucker).
  static List<LatLng> _simplify(List<LatLng> points) {
    if (points.length < 3) return points;
    final keep = {0, points.length - 1};
    final pending = [(0, points.length - 1)];
    while (pending.isNotEmpty) {
      final (first, last) = pending.removeLast();
      var farthest = 0.0;
      var at = first;
      for (var i = first + 1; i < last; i++) {
        final distance = _metersToSegment(
          points[i],
          points[first],
          points[last],
        );
        if (distance > farthest) {
          farthest = distance;
          at = i;
        }
      }
      if (farthest <= _toleranceMeters) continue;
      keep.add(at);
      pending
        ..add((first, at))
        ..add((at, last));
    }
    return [
      for (final (i, point) in points.indexed)
        if (keep.contains(i)) point,
    ];
  }

  static double _metersToSegment(LatLng point, LatLng a, LatLng b) {
    const metersPerDegree = 111320.0;
    final scale = math.cos(a.latitudeInRad) * metersPerDegree;
    final px = (point.longitude - a.longitude) * scale;
    final py = (point.latitude - a.latitude) * metersPerDegree;
    final bx = (b.longitude - a.longitude) * scale;
    final by = (b.latitude - a.latitude) * metersPerDegree;
    final length = bx * bx + by * by;
    final t = length == 0
        ? 0.0
        : ((px * bx + py * by) / length).clamp(0.0, 1.0);
    final dx = px - t * bx;
    final dy = py - t * by;
    return math.sqrt(dx * dx + dy * dy);
  }
}
