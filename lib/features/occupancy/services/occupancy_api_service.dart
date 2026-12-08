import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/occupancy/model/occupancy.dart';
import 'package:http/http.dart' as http;

/// Per què no s'ha pogut enviar un informe d'ocupació.
enum OccupancyErrorKind {
  /// No hi ha sessió o el backend ha respost 401.
  sessionExpired,

  /// El backend encara no té l'endpoint (404 sense motiu concret).
  notAvailable,

  /// La línia o el viatge no són a la base de dades (404).
  unknownTrip,

  /// L'usuari ja n'ha informat fa poc (429).
  tooSoon,

  /// Cos invàlid (400).
  invalidRequest,

  /// Un altre error del servidor.
  server,

  /// Sense connexió o el servidor no respon a temps.
  connection,
}

class OccupancyException implements Exception {
  const OccupancyException(this.kind);

  final OccupancyErrorKind kind;

  /// Missatge per a l'usuari.
  String get message => switch (kind) {
    OccupancyErrorKind.sessionExpired => tr(
      'La sessió ha caducat. Torna a iniciar sessió.',
    ),
    OccupancyErrorKind.notAvailable => tr(
      'Informar de l’ocupació encara no està disponible.',
    ),
    OccupancyErrorKind.unknownTrip => tr(
      'No podem rebre informes d’aquest vehicle.',
    ),
    OccupancyErrorKind.tooSoon => tr(
      'Ja n’has informat fa poc. Torna-ho a provar d’aquí a uns minuts.',
    ),
    OccupancyErrorKind.invalidRequest => tr('No s’ha pogut enviar l’informe.'),
    OccupancyErrorKind.server => tr(
      'El servidor no respon ara mateix. Torna-ho a provar.',
    ),
    OccupancyErrorKind.connection => tr(
      'No s’ha pogut connectar amb el servidor.',
    ),
  };

  @override
  String toString() => message;
}

/// Informes d'ocupació dels usuaris: `POST /occupancy-reports` (#317).
/// Cal haver iniciat sessió.
class OccupancyApiService {
  OccupancyApiService({http.Client? client, SessionService? session})
    : _client = client ?? http.Client(),
      _ownsClient = client == null,
      _session = session ?? SessionService.instance {
    _authClient = AuthenticatedClient(_session, inner: _client);
  }

  final http.Client _client;
  final bool _ownsClient;
  final SessionService _session;
  late final AuthenticatedClient _authClient;

  static const String path = '/occupancy-reports';

  static const Duration _timeout = Duration(seconds: 20);

  Uri get _uri {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path');
  }

  /// Envia [report]. Retorna l'ocupació estimada que el backend ha recalculat,
  /// o null si no l'ha retornada.
  Future<OccupancyEstimate?> report(OccupancyReport report) async {
    if (await _session.accessToken == null) {
      throw const OccupancyException(OccupancyErrorKind.sessionExpired);
    }

    final http.Response response;
    try {
      response = await _authClient
          .post(
            _uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(report.toJson()),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const OccupancyException(OccupancyErrorKind.connection);
    } on http.ClientException {
      throw const OccupancyException(OccupancyErrorKind.connection);
    }

    final status = response.statusCode;
    if (status >= 200 && status < 300) {
      return OccupancyEstimate.tryParse(_decode(response));
    }

    throw OccupancyException(switch (status) {
      401 => OccupancyErrorKind.sessionExpired,
      404 when _mentionsTrip(response) => OccupancyErrorKind.unknownTrip,
      404 => OccupancyErrorKind.notAvailable,
      429 => OccupancyErrorKind.tooSoon,
      400 => OccupancyErrorKind.invalidRequest,
      _ => OccupancyErrorKind.server,
    });
  }

  /// El 404 d'una línia o un viatge desconeguts du un `message` que ho
  /// explica; un endpoint no desplegat, no.
  bool _mentionsTrip(http.Response response) {
    final body = _decode(response);
    if (body is! Map) return false;
    final message = body['message'];
    final text = message is List ? message.join(' ') : message?.toString();
    if (text == null) return false;
    return RegExp(
      r'\b(route|journey|trip|line|vehicle)',
      caseSensitive: false,
    ).hasMatch(text);
  }

  Object? _decode(http.Response response) {
    if (response.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      return null;
    }
  }

  void dispose() {
    _authClient.close();
    if (_ownsClient) _client.close();
  }
}
