
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class IncidentsService {
  IncidentsService._();

  static final IncidentsService instance = IncidentsService._();

  static const _incidentsPath = '/api/incidents';

  final List<IncidentReport> _storedIncidents = <IncidentReport>[];
  String? _accessToken;

// Es un método explícito para modificar el 
//token sin exponerlo mediante un getter.
// ignore: use_setters_to_change_properties
void setAccessToken(String? token) {
  _accessToken = token;
}

  /// Llista en memòria de les incidències enviades o consultades.
  List<IncidentReport> get submittedIncidents =>
      List<IncidentReport>.unmodifiable(_storedIncidents);

  Uri _buildUri({String? stopId, String? routeId}) {
    const rawBase = Env.apiUrl;
    final base = rawBase.endsWith('/')
        ? rawBase.substring(0, rawBase.length - 1)
        : rawBase;

    final queryParameters = <String, String>{
      if (stopId != null && stopId.isNotEmpty) 'stopId': stopId,
      if (routeId != null && routeId.isNotEmpty) 'routeId': routeId,
    };

    return Uri.parse('$base$_incidentsPath').replace(
      queryParameters: queryParameters.isEmpty ? null : queryParameters,
    );
  }

  Map<String, String> _headers() {
    return <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (_accessToken != null && _accessToken!.isNotEmpty)
        'Authorization': 'Bearer $_accessToken',
    };
  }

  /// Consulta totes les incidències d'una parada.
  Future<List<IncidentReport>> getStopIncidents(String stopId) {
    return _fetchIncidents(stopId: stopId);
  }

  /// Consulta totes les incidències d'una línia.
  Future<List<IncidentReport>> getLineIncidents(String routeId) {
    return _fetchIncidents(routeId: routeId);
  }

  Future<List<IncidentReport>> _fetchIncidents({
    String? stopId,
    String? routeId,
  }) async {
    try {
      final response = await http.get(
        _buildUri(stopId: stopId, routeId: routeId),
        headers: _headers(),
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);

        if (decoded is List) {
          final remoteIncidents = decoded
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (item) => IncidentReport.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList();

          return remoteIncidents;
        }
      }
    } on Object catch (error) {
      debugPrint(
        'Error en consultar incidències al backend: $error',
      );
    }

    // Fallback local filtrat per parada o línia.
    return _storedIncidents.where((item) {
      if (stopId != null && stopId.isNotEmpty) {
        return item.stopId == stopId;
      }

      if (routeId != null && routeId.isNotEmpty) {
        return item.routeId == routeId;
      }

      return true;
    }).toList();
  }

  /// Envia una incidència al backend.
  Future<void> reportIncident(
    IncidentReport report, {
    bool simulateError = false,
    Duration delay = const Duration(milliseconds: 400),
  }) async {
    if (simulateError) {
      throw Exception(
        tr('Error simulat del servidor en enviar la incidència.'),
      );
    }

    try {
      final response = await http.post(
        _buildUri(),
        headers: _headers(),
        body: jsonEncode(report.toJson()),
      );

      if (response.statusCode == 200 ||
          response.statusCode == 201) {
        _storedIncidents.add(report);
        return;
      }

      debugPrint(
        'POST $_incidentsPath ha retornat '
        '${response.statusCode}: ${response.body}',
      );
    } on Object catch (error) {
      debugPrint(
        'Error en enviar incidència al backend: $error',
      );
    }

    await Future<void>.delayed(delay);
    _storedIncidents.add(report);

    debugPrint(
      '[LOCAL IncidentsService] Incidència desada: '
      '${report.toJson()}',
    );
  }
}
