import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/features/home/model/bike_station_model.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class BikeStationsApiService {
  BikeStationsApiService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  Uri _uri(String path) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;

    return Uri.parse('$base$path');
  }

  Future<dynamic> _getJson(String path) async {
    final response = await _client.get(
      _uri(path),
      headers: const {'Accept': 'application/json'},
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Error HTTP ${response.statusCode} en $path'
        '${response.body.isNotEmpty ? ': ${response.body}' : ''}',
      );
    }

    if (response.body.trim().isEmpty) return null;

    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    throw const FormatException('La resposta de l’API no és un objecte JSON.');
  }

  /// GET /stations
  ///
  /// L'API agrupa les estacions per agencyId.
  /// Converteix la resposta en una única llista.
  Future<List<BikeStation>> fetchStations() async {
    final decoded = await _getJson('/stations');
    debugPrint('Resposta /stations: ${jsonEncode(decoded)}');
    final data = _asMap(decoded);

    final stations = <BikeStation>[];

    for (final entry in data.entries) {
      final agencyStations = entry.value;

      if (agencyStations is! List) continue;

      for (final item in agencyStations) {
        if (item is! Map) continue;

        // Utilitza l'agència de l'objecte o,
        // si falta, la clau de l'agrupació de l'API.
        final json = Map<String, dynamic>.from(item)
          ..putIfAbsent('agencyId', () => entry.key);

        final station = BikeStation.fromJson(json);

        debugPrint(
          'Estació: ${json['name']}, '
          'geom: ${json['geom']}, '
          'coordenades vàlides: ${station.hasValidCoordinates}',
        );
        if (station.hasValidCoordinates) {
          stations.add(station);
        }
      }
    }
    debugPrint('Nombre d’estacions vàlides: ${stations.length}');
    return stations;
  }

  /// GET /stations/{agencyId}
  ///
  /// Retorna les estacions d'una agència.
  Future<List<BikeStation>> fetchStationsByAgency(String agencyId) async {
    final path = '/stations/${Uri.encodeComponent(agencyId)}';

    final decoded = await _getJson(path);

    if (decoded is! List) {
      throw const FormatException(
        'La resposta de les estacions no és una llista.',
      );
    }

    final stations = <BikeStation>[];

    for (final item in decoded) {
      if (item is! Map) continue;

      final json = Map<String, dynamic>.from(item)
        ..putIfAbsent('agencyId', () => agencyId);

      final station = BikeStation.fromJson(json);

      if (station.hasValidCoordinates) {
        stations.add(station);
      }
    }

    return stations;
  }

  /// GET /stations/{agencyId}/{stationId}
  ///
  /// Retorna una estació concreta.
  Future<BikeStation> fetchStationDetails(
    String agencyId,
    String stationId,
  ) async {
    final path =
        '/stations/${Uri.encodeComponent(agencyId)}'
        '/${Uri.encodeComponent(stationId)}';

    final decoded = await _getJson(path);
    final json = _asMap(decoded)
      ..putIfAbsent('agencyId', () => agencyId)
      ..putIfAbsent('stationId', () => stationId);

    return BikeStation.fromJson(json);
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
