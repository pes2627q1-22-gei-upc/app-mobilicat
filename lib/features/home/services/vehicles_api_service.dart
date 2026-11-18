import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/features/home/model/vehicle_model.dart';
import 'package:http/http.dart' as http;

/// Accés als endpoints de vehicles en temps real del backend.
class VehiclesApiService {
  VehiclesApiService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  static const Duration _timeout = Duration(seconds: 20);

  Uri _uri(String path) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;

    return Uri.parse('$base$path');
  }

  Future<dynamic> _getJson(String path) async {
    final response = await _client
        .get(_uri(path), headers: const {'Accept': 'application/json'})
        .timeout(_timeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Error HTTP ${response.statusCode} en $path');
    }

    if (response.body.trim().isEmpty) return null;
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  /// GET /vehicles
  ///
  /// L'API agrupa els vehicles per agencyId; es retornen en una sola llista,
  /// sense duplicats i descartant els que no tenen posició vàlida.
  Future<List<Vehicle>> fetchVehicles() async {
    final decoded = await _getJson('/vehicles');
    if (decoded is! Map) {
      throw const FormatException('La resposta de /vehicles no és un objecte.');
    }

    final vehicles = <String, Vehicle>{};

    for (final entry in decoded.entries) {
      final agencyVehicles = entry.value;
      if (agencyVehicles is! List) continue;

      for (final item in agencyVehicles) {
        if (item is! Map) continue;

        final json = Map<String, dynamic>.from(item)
          ..putIfAbsent('agencyId', entry.key.toString);

        final vehicle = Vehicle.tryParse(json);
        if (vehicle != null) vehicles[vehicle.key] = vehicle;
      }
    }

    return vehicles.values.toList();
  }

  /// GET /stops/{agencyId}/{stopId}
  ///
  /// `/lines` encara no està implementat al backend, però el detall d'una
  /// parada inclou les línies que hi passen amb nom i color. Es fa servir la
  /// parada actual del vehicle per conèixer la seva línia.
  Future<StopLinesInfo> fetchStopLines(String agencyId, String stopId) async {
    final decoded = await _getJson(
      '/stops/${Uri.encodeComponent(agencyId)}/${Uri.encodeComponent(stopId)}',
    );
    if (decoded is! Map) {
      throw const FormatException('La resposta de la parada no és un objecte.');
    }

    final rawLines = decoded['lines'];
    final lines = rawLines is List
        ? rawLines
              .whereType<Map<dynamic, dynamic>>()
              .map((item) => VehicleLine.fromJson(Map.from(item)))
              .where((line) => line.routeId.isNotEmpty)
              .toList()
        : <VehicleLine>[];

    final name = decoded['stopName']?.toString().trim();

    return StopLinesInfo(
      stopName: name == null || name.isEmpty ? null : name,
      lines: lines,
    );
  }

  /// GET /providers/{agencyId}: nom de l'operador.
  Future<String?> fetchAgencyName(String agencyId) async {
    final decoded = await _getJson(
      '/providers/${Uri.encodeComponent(agencyId)}',
    );
    if (decoded is! Map) return null;

    final name = decoded['agencyName']?.toString().trim();
    return name == null || name.isEmpty ? null : name;
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

/// Nom d'una parada i les línies que hi passen.
class StopLinesInfo {
  const StopLinesInfo({required this.stopName, required this.lines});

  final String? stopName;
  final List<VehicleLine> lines;
}
