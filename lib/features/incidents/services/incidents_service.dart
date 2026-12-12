import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/incidents/model/incident_vote.dart';
import 'package:app_mobilicat/features/moderation/services/moderation_api_service.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Per què ha fallat una petició d'incidències.
enum IncidentsErrorKind {
  /// No hi ha sessió o el backend ha respost 401.
  sessionExpired,

  /// El backend encara no té l'endpoint (404 sense motiu concret).
  notAvailable,

  /// La incidència ja no existeix (404 que ho diu).
  notFound,

  /// L'usuari ha intentat valorar una incidència pròpia (403).
  ownIncident,

  /// El compte està bloquejat i no pot publicar ni valorar (403, US #276).
  accountBlocked,

  /// Cos invàlid (400).
  invalidRequest,

  /// Un altre error del servidor.
  server,

  /// Sense connexió o el servidor no respon a temps.
  connection,
}

class IncidentsException implements Exception {
  const IncidentsException(this.kind);

  final IncidentsErrorKind kind;

  /// Missatge per a l'usuari.
  String get message => switch (kind) {
    IncidentsErrorKind.sessionExpired => tr(
      'La sessió ha caducat. Torna a iniciar sessió.',
    ),
    IncidentsErrorKind.notAvailable => tr(
      'Aquesta funció encara no està disponible.',
    ),
    IncidentsErrorKind.notFound => tr('Aquesta incidència ja no existeix.'),
    IncidentsErrorKind.ownIncident => tr(
      'No pots valorar les teves pròpies incidències.',
    ),
    IncidentsErrorKind.accountBlocked => tr('El teu compte està bloquejat.'),
    IncidentsErrorKind.invalidRequest => tr(
      'Error en enviar la incidència. Torna-ho a provar.',
    ),
    IncidentsErrorKind.server => tr(
      'El servidor no respon ara mateix. Torna-ho a provar.',
    ),
    IncidentsErrorKind.connection => tr(
      'No s’ha pogut connectar amb el servidor.',
    ),
  };

  @override
  String toString() => message;
}

/// Incidències de parades i línies (`/incidents`): les dels usuaris i, quan
/// el backend en tingui, les oficials dels operadors.
///
/// Tot va al backend: si falla, es llança [IncidentsException] (no hi ha
/// cap còpia local de reserva). Consultar no demana sessió, però si n'hi ha
/// s'envia el token perquè el backend digui el vot de l'usuari. Publicar i
/// valorar sí que la demanen.
class IncidentsService {
  IncidentsService({http.Client? client, SessionService? session})
    : _client = client ?? http.Client(),
      _session = session ?? SessionService.instance {
    _authClient = AuthenticatedClient(_session, inner: _client);
  }

  /// Instància de l'app; els tests la poden substituir.
  static IncidentsService instance = IncidentsService();

  static const String path = '/incidents';

  static const Duration _timeout = Duration(seconds: 20);

  static const Map<String, String> _jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  final http.Client _client;
  final SessionService _session;
  late final AuthenticatedClient _authClient;

  /// Incidències que ha retornat el backend en les últimes consultes (per
  /// id). Les fan servir els avisos d'usuaris de les rutes.
  final Map<String, IncidentReport> _known = {};

  List<IncidentReport> get knownIncidents =>
      List<IncidentReport>.unmodifiable(_known.values);

  Uri _uri([String suffix = '', Map<String, String>? query]) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse(
      '$base$path$suffix',
    ).replace(queryParameters: query == null || query.isEmpty ? null : query);
  }

  /// `GET /incidents?stopId=…` (per defecte, les actives ara).
  Future<List<IncidentReport>> getStopIncidents(String stopId) {
    return _fetchIncidents({'stopId': stopId});
  }

  /// `GET /incidents?routeId=…` (per defecte, les actives ara).
  Future<List<IncidentReport>> getLineIncidents(String routeId) {
    return _fetchIncidents({'routeId': routeId});
  }

  /// `GET /incidents/{id}`, en qualsevol estat.
  Future<IncidentReport> getIncident(String incidentId) async {
    final response = await _send(
      () => _authClient.get(
        _uri('/${Uri.encodeComponent(incidentId)}'),
        headers: _jsonHeaders,
      ),
    );
    // Un id mal copiat (400) tampoc no existeix.
    if (response.statusCode == 400) {
      throw const IncidentsException(IncidentsErrorKind.notFound);
    }
    _throwIfFailed(response);
    final decoded = _decode(response);
    if (decoded is! Map) {
      throw const IncidentsException(IncidentsErrorKind.server);
    }
    return IncidentReport.fromJson(Map<String, dynamic>.from(decoded));
  }

  Future<List<IncidentReport>> _fetchIncidents(
    Map<String, String> query,
  ) async {
    final response = await _send(
      () => _authClient.get(_uri('', query), headers: _jsonHeaders),
    );
    _throwIfFailed(response);

    final decoded = _decode(response);
    if (decoded is! List) {
      throw const IncidentsException(IncidentsErrorKind.server);
    }

    final incidents = decoded
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => IncidentReport.fromJson(Map<String, dynamic>.from(item)))
        .toList();
    _remember(incidents);
    return incidents;
  }

  /// `POST /incidents`. Retorna la incidència creada si el backend la torna.
  Future<IncidentReport?> reportIncident(IncidentReport report) async {
    await _requireSession();

    final response = await _send(
      () => _authClient.post(
        _uri(),
        headers: _jsonHeaders,
        body: jsonEncode(report.toJson()),
      ),
    );
    _throwIfFailed(response);

    final decoded = _decode(response);
    if (decoded is! Map) return null;
    final created = IncidentReport.fromJson(Map<String, dynamic>.from(decoded));
    _remember([created]);
    return created;
  }

  /// Vota la incidència [incidentId] (`PUT /incidents/{id}/vote`) o en
  /// treu el vot amb [vote] null (`DELETE`). Retorna el recompte que ha
  /// recalculat el backend, o null si no l'ha retornat.
  Future<IncidentVotes?> vote(String incidentId, IncidentVote? vote) async {
    await _requireSession();

    final uri = _uri('/${Uri.encodeComponent(incidentId)}/vote');
    final response = await _send(
      () => vote == null
          ? _authClient.delete(uri, headers: _jsonHeaders)
          : _authClient.put(
              uri,
              headers: _jsonHeaders,
              body: jsonEncode({'vote': vote.apiValue}),
            ),
    );
    _throwIfFailed(response);

    final decoded = _decode(response);
    if (decoded is! Map) return null;
    final votes = IncidentVotes.fromJson(Map<String, dynamic>.from(decoded));
    final known = _known[incidentId];
    if (known != null) _known[incidentId] = known.copyWithVotes(votes);
    return votes;
  }

  Future<void> _requireSession() async {
    if (await _session.accessToken == null) {
      throw const IncidentsException(IncidentsErrorKind.sessionExpired);
    }
  }

  void _remember(List<IncidentReport> incidents) {
    for (final incident in incidents) {
      final id = incident.id;
      if (id != null && id.isNotEmpty) _known[id] = incident;
    }
  }

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(_timeout);
    } on TimeoutException {
      throw const IncidentsException(IncidentsErrorKind.connection);
    } on http.ClientException catch (error) {
      debugPrint('Error de connexió amb $path: $error');
      throw const IncidentsException(IncidentsErrorKind.connection);
    }
  }

  void _throwIfFailed(http.Response response) {
    final status = response.statusCode;
    if (status >= 200 && status < 300) return;

    debugPrint('$path ha retornat $status: ${response.body}');
    final restriction = accountBlockedIn(response);
    if (restriction != null) {
      ModerationStore.instance.markBlocked(restriction);
      throw const IncidentsException(IncidentsErrorKind.accountBlocked);
    }
    throw IncidentsException(switch (status) {
      401 => IncidentsErrorKind.sessionExpired,
      403 => IncidentsErrorKind.ownIncident,
      404 when _mentionsIncident(response) => IncidentsErrorKind.notFound,
      404 => IncidentsErrorKind.notAvailable,
      400 => IncidentsErrorKind.invalidRequest,
      _ => IncidentsErrorKind.server,
    });
  }

  /// El 404 d'una incidència que no existeix du un `message` que ho diu;
  /// un endpoint no desplegat («Cannot PUT …»), no.
  bool _mentionsIncident(http.Response response) {
    final body = _decode(response);
    if (body is! Map) return false;
    final message = body['message'];
    final text = message is List ? message.join(' ') : message?.toString();
    if (text == null || text.startsWith('Cannot ')) return false;
    return RegExp(r'\bincident', caseSensitive: false).hasMatch(text);
  }

  Object? _decode(http.Response response) {
    if (response.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      return null;
    }
  }
}
