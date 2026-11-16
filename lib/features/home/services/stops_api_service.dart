import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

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
    return jsonDecode(response.body);
  }

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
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

  /// GET /stops
  ///
  /// L'API agrupa les parades per agencyId.
  Future<List<Stop>> fetchStops({
    double? latitude,
    double? longitude,
    double? radius,
  }) async {
    final query = <String, String>{};

    if (latitude != null && longitude != null) {
      query['lat'] = latitude.toString();
      query['lon'] = longitude.toString();
      if (radius != null) query['radius'] = radius.toString();
    }

    final decoded = await _getJson('/stops', queryParameters: query);
    final data = _asMap(decoded);
    final stops = <Stop>[];

    for (final entry in data.entries) {
      final agencyStops = entry.value;
      if (agencyStops is! List) continue;

      for (final item in agencyStops) {
        if (item is! Map) continue;

        // Alguns formats poden ometre agencyId dins de cada parada.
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
  ///
  /// Retorna el detall de la parada, incloses les línies.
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
  ///
  /// Converteix les sortides del backend al model que utilitza la interfície.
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

    final decoded = await _getJson(
      '/departures/${Uri.encodeComponent(agencyId)}/${Uri.encodeComponent(stopId)}',
      queryParameters: query,
    );

    final data = _asMap(decoded);
    final rawDepartures = data['departures'];

    if (rawDepartures is! List) return [];

    return rawDepartures.whereType<Map<dynamic, dynamic>>().map((item) {
      final json = Map<String, dynamic>.from(item);
      return LineArrival.fromJson(json);
    }).toList();
  }

  /// Combina el detall de la parada amb les arribades reals.
  ///
  /// Si falla la petició d'arribades, propaga l'error perquè la interfície
  /// pugui mostrar-lo; no crea dades fictícies.
  Future<Stop> fetchStopWithDetails(Stop stop) async {
    final agencyId = stop.agencyId;
    if (agencyId == null || agencyId.isEmpty) return stop;

    final details = await fetchStopDetails(agencyId, stop.id);

    // El detall preval sobre la parada resumida, especialment per a lines.
    final merged = <String, dynamic>{
      ...details,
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

    final result = Stop.fromJson(merged);
    final arrivals = await fetchDepartures(agencyId, stop.id);

    return result.copyWith(arrivals: arrivals);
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

  /// GET /paths/{agencyId}/{shapeId}
  ///
  /// Converteix les coordenades GeoJSON [lon, lat] a LatLng(lat, lon).
  Future<List<LatLng>> fetchShapePoints(String agencyId, String shapeId) async {
    final decoded = await _getJson(
      '/paths/${Uri.encodeComponent(agencyId)}/${Uri.encodeComponent(shapeId)}',
    );

    final data = _asMap(decoded);
    final geom = data['geom'];
    final coordinates = geom is Map ? geom['coordinates'] : null;

    if (coordinates is! List) return [];

    final points = <LatLng>[];

    for (final coordinate in coordinates) {
      if (coordinate is! List || coordinate.length < 2) continue;

      final longitude = _toDouble(coordinate[0]);
      final latitude = _toDouble(coordinate[1]);

      if (latitude == null || longitude == null) continue;
      points.add(LatLng(latitude, longitude));
    }

    return points;
  }

  double? _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
