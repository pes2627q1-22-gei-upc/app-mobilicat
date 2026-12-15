import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/line_path.dart';
import 'package:app_mobilicat/features/home/model/stop_kind.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/model/stop_platforms.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class StopsApiService {
  StopsApiService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  Uri _uri(String path, [Map<String, String>? queryParameters]) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;

    return Uri.parse('$base$path').replace(
      queryParameters: queryParameters == null || queryParameters.isEmpty
          ? null
          : queryParameters,
    );
  }

  Future<dynamic> _getJson(
    String path, {
    Map<String, String>? queryParameters,
  }) async {
    final response = await _client.get(
      _uri(path, queryParameters),
      headers: const {'Accept': 'application/json'},
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Error HTTP ${response.statusCode} en $path'
        '${response.body.isNotEmpty ? ': ${response.body}' : ''}',
      );
    }

    if (response.body.trim().isEmpty) return null;

    // Els noms de parades i destinacions porten accents.
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    throw const FormatException('La resposta de l’API no és un objecte JSON.');
  }

  /// GET /providers: agencyId -> sourceId de cada operador (p. ex. `tmb:tmb`).
  ///
  /// Serveix per saber el tipus de transport de cada parada (vegeu
  /// StopKind.classify), ja que `GET /stops` no l'inclou.
  Future<Map<String, String>> fetchAgencySourceIds() async {
    final data = _asMap(await _getJson('/providers'));
    final result = <String, String>{};

    for (final entry in data.entries) {
      final agency = entry.value;
      if (agency is! Map) continue;
      final sourceId = agency['sourceId']?.toString();
      if (sourceId != null && sourceId.isNotEmpty) {
        result[entry.key] = sourceId;
      }
    }
    return result;
  }

  /// Operadors ja demanats per [fetchStation]; null si no o si ha fallat.
  Future<Map<String, String>>? _agencySourceIds;

  Future<Map<String, String>> _loadAgencySourceIds() async {
    final request = _agencySourceIds ??= fetchAgencySourceIds();
    try {
      return await request;
    } on Object {
      if (identical(_agencySourceIds, request)) _agencySourceIds = null;
      rethrow;
    }
  }

  /// La parada amb tots els andens de la seva estació (vegeu
  /// [groupPlatforms]), per a les que no venen del mapa: les desades, les
  /// compartides o les d'una incidència només porten l'id d'un andà.
  ///
  /// Si no se'n troben més, o no es poden demanar, retorna [stop].
  Future<Stop> fetchStation(Stop stop) async {
    final agencyId = stop.agencyId;
    if (agencyId == null ||
        agencyId.isEmpty ||
        stop.platformIds.isNotEmpty ||
        (stop.latitude == 0 && stop.longitude == 0)) {
      return stop;
    }

    try {
      final agencySourceIds = await _loadAgencySourceIds();
      StopKind kindOf(Stop stop) => StopKind.classify(
        agencySourceId: agencySourceIds[stop.agencyId],
        stopSourceId: stop.sourceId,
      );
      if (!kindOf(stop).hasPlatforms) return stop;

      final nearby = await fetchStops(
        latitude: stop.latitude,
        longitude: stop.longitude,
        radius: maxPlatformDistanceMeters,
      );
      return groupPlatforms(nearby, kindOf).firstWhere(
        (station) =>
            station.agencyId == agencyId && station.allIds.contains(stop.id),
        orElse: () => stop,
      );
    } on Object catch (error) {
      debugPrint('No s’han pogut buscar els andens de ${stop.name}: $error');
      return stop;
    }
  }

  /// GET /stops
  Future<List<Stop>> fetchStops({
    double? latitude,
    double? longitude,
    double? radius,
  }) async {
    final query = <String, String>{};

    if (latitude != null && longitude != null) {
      query['lat'] = latitude.toString();
      query['lon'] = longitude.toString();

      if (radius != null) {
        // El backend només accepta metres enters.
        query['radius'] = radius.round().toString();
      }
    }

    final decoded = await _getJson('/stops', queryParameters: query);

    final data = _asMap(decoded);
    final stops = <Stop>[];

    for (final entry in data.entries) {
      final agencyStops = entry.value;

      if (agencyStops is! List) continue;

      for (final item in agencyStops) {
        if (item is! Map) continue;

        final json = Map<String, dynamic>.from(item)
          ..putIfAbsent('agencyId', () => entry.key);

        final stop = Stop.fromJson(json);

        if (stop.latitude != 0 || stop.longitude != 0) {
          stops.add(stop);
        }
      }
    }

    return stops;
  }

  /// GET /stops/{agencyId}/{stopId}
  Future<Map<String, dynamic>> fetchStopDetails(
    String agencyId,
    String stopId,
  ) async {
    final decoded = await _getJson(
      '/stops/${Uri.encodeComponent(agencyId)}/${Uri.encodeComponent(stopId)}',
    );

    return _asMap(decoded);
  }

  /// GET /departures/{agencyId}/{stopId}
  Future<List<LineArrival>> fetchDepartures(
    String agencyId,
    String stopId, {
    DateTime? at,
    int windowMinutes = 120,
    int limit = 50,
    String? routeId,
    bool? directionId,
    String? cursor,
  }) async {
    final query = <String, String>{
      'windowMinutes': windowMinutes.toString(),
      'limit': limit.toString(),
    };

    if (at != null) {
      query['at'] = at.toUtc().toIso8601String();
    }

    if (routeId != null && routeId.isNotEmpty) {
      query['routeId'] = routeId;
    }

    if (directionId != null) {
      query['directionId'] = directionId.toString();
    }

    if (cursor != null && cursor.isNotEmpty) {
      query['cursor'] = cursor;
    }

    final path =
        '/departures/${Uri.encodeComponent(agencyId)}'
        '/${Uri.encodeComponent(stopId)}';

    final data = _asMap(await _getJson(path, queryParameters: query));
    final rawDepartures = data['departures'];

    if (rawDepartures is! List) return [];

    return rawDepartures
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => LineArrival.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  /// Sortides reals d'una parada amb el nom de cada línia resolt. Si té
  /// diversos andens, les de tots, per ordre d'hora.
  ///
  /// [stop] ha de portar les línies del detall (GET /stops/{agencyId}/{id})
  /// perquè `/departures` només retorna el routeId.
  Future<List<LineArrival>> fetchArrivalsForStop(
    Stop stop, {
    String? routeId,
  }) async {
    final agencyId = stop.agencyId;
    if (agencyId == null || agencyId.isEmpty) return [];

    final platforms = await Future.wait([
      for (final id in stop.allIds)
        fetchDepartures(agencyId, id, routeId: routeId),
    ]);
    if (platforms.length == 1) return stop.nameArrivals(platforms.single);
    return stop.nameArrivals(
      [for (final arrivals in platforms) ...arrivals]
        ..sort(LineArrival.compareByTime),
    );
  }

  /// Combina el detall de la parada (amb les línies de tots els seus andens)
  /// amb les sortides reals.
  Future<Stop> fetchStopWithDetails(Stop stop) async {
    final agencyId = stop.agencyId;

    if (agencyId == null || agencyId.isEmpty) {
      return stop;
    }

    final platforms = await Future.wait([
      for (final id in stop.allIds) fetchStopDetails(agencyId, id),
    ]);
    final details = platforms.first;

    final merged = <String, dynamic>{
      ...details,
      if (platforms.length > 1) 'lines': _linesOfAll(platforms),
      'stopId': details['stopId'] ?? stop.id,
      'stopName': details['stopName'] ?? stop.name,
      'agencyId': details['agencyId'] ?? agencyId,
      'latitude': details['latitude'] ?? stop.latitude,
      'longitude': details['longitude'] ?? stop.longitude,
      'geom':
          details['geom'] ??
          {
            'type': 'Point',
            'coordinates': [stop.longitude, stop.latitude],
          },
    };

    final result = Stop.fromJson(merged)
        .copyWith(platformIds: stop.platformIds);
    final arrivals = await fetchArrivalsForStop(result);

    return result.copyWith(arrivals: arrivals);
  }

  /// Les línies de tots els andens, per nom i sense repetir-ne cap.
  List<Map<dynamic, dynamic>> _linesOfAll(
    List<Map<String, dynamic>> platforms,
  ) {
    final byRoute = <String, Map<dynamic, dynamic>>{};
    for (final platform in platforms) {
      final lines = platform['lines'];
      if (lines is! List) continue;
      for (final line in lines.whereType<Map<dynamic, dynamic>>()) {
        byRoute.putIfAbsent('${line['routeId']}', () => line);
      }
    }
    String nameOf(Map<dynamic, dynamic> line) =>
        '${line['routeShortName'] ?? line['routeLongName'] ?? ''}';
    return byRoute.values.toList()
      ..sort((a, b) => nameOf(a).compareTo(nameOf(b)));
  }

  /// GET /lines/{agencyId}
  Future<List<Map<String, dynamic>>> fetchLines(String agencyId) async {
    final decoded = await _getJson('/lines/${Uri.encodeComponent(agencyId)}');

    if (decoded is! List) return [];

    return decoded
        .whereType<Map<dynamic, dynamic>>()
        .map(Map<String, dynamic>.from)
        .toList();
  }

  /// GET /lines/{agencyId}/{routeId}
  Future<Map<String, dynamic>> fetchLineDetails(
    String agencyId,
    String routeId,
  ) async {
    final decoded = await _getJson(
      '/lines/${Uri.encodeComponent(agencyId)}/${Uri.encodeComponent(routeId)}',
    );

    return _asMap(decoded);
  }

  /// GET /delays/{agencyId}/{routeId}: puntualitat d'una línia per dia de la
  /// setmana (US #34). Només hi ha els dies amb prou dades.
  Future<List<PunctualityDay>> fetchLinePunctuality(
    String agencyId,
    String routeId,
  ) async {
    final data = _asMap(
      await _getJson(
        '/delays/${Uri.encodeComponent(agencyId)}/'
        '${Uri.encodeComponent(routeId)}',
      ),
    );
    final days = data['days'];
    if (days is! List) return [];
    return [
      for (final day in days)
        if (day is Map) ?_punctualityDay(day),
    ];
  }

  PunctualityDay? _punctualityDay(Map<dynamic, dynamic> json) {
    final percentage = _toDouble(json['onTimePercentage']);
    final label = switch (json['weekday']) {
      1 => (tr('Dilluns'), tr('Dl.')),
      2 => (tr('Dimarts'), tr('Dt.')),
      3 => (tr('Dimecres'), tr('Dc.')),
      4 => (tr('Dijous'), tr('Dj.')),
      5 => (tr('Divendres'), tr('Dv.')),
      6 => (tr('Dissabte'), tr('Ds.')),
      7 => (tr('Diumenge'), tr('Dg.')),
      _ => null,
    };
    if (label == null || percentage == null) return null;
    return PunctualityDay(
      dayLabel: label.$1,
      shortLabel: label.$2,
      percentage: percentage.clamp(0, 100).toDouble(),
    );
  }

  /// GET /lines/{agencyId}/{routeId}/geometry: el traçat de cada sentit, en
  /// el mateix ordre que a [fetchLineDetails]. Pot ser buit.
  Future<List<LinePath>> fetchLinePaths(String agencyId, String routeId) async {
    final data = _asMap(
      await _getJson(
        '/lines/${Uri.encodeComponent(agencyId)}/'
        '${Uri.encodeComponent(routeId)}/geometry',
      ),
    );
    final features = data['features'];
    if (features is! List) return [];
    return [
      for (final feature in features)
        LinePath.fromJson(
          feature is Map ? Map<String, dynamic>.from(feature) : const {},
        ),
    ];
  }

  double? _toDouble(dynamic value) {
    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(value?.toString() ?? '');
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
