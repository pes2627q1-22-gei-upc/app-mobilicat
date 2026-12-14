import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/arrival_reports/model/arrival_report.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/moderation/services/moderation_api_service.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:http/http.dart' as http;

/// Per què no s'ha pogut enviar un report d'arribada.
enum ArrivalReportErrorKind {
  /// No hi ha sessió o el backend ha respost 401.
  sessionExpired,

  /// El backend encara no té l'endpoint (404 sense motiu concret).
  notAvailable,

  /// La parada o la línia no existeixen (404 amb missatge).
  unknownTarget,

  /// La línia no para en aquesta parada (422).
  routeNotAtStop,

  /// L'operador encara no està cobert (422).
  agencyNotCovered,

  /// Cap viatge d'aquesta línia coincideix ara amb la parada (422,
  /// `NO_MATCHING_TRIP`).
  noMatchingTrip,

  /// L'usuari ja ha reportat aquest viatge en aquesta parada (409).
  alreadyReported,

  /// Massa reports en poc temps (429).
  tooSoon,

  /// El compte està bloquejat (403 `account_blocked`).
  accountBlocked,

  /// Cos invàlid (400).
  invalidRequest,

  /// Un altre error del servidor.
  server,

  /// Sense connexió o el servidor no respon a temps.
  connection,
}

class ArrivalReportException implements Exception {
  const ArrivalReportException(this.kind);

  final ArrivalReportErrorKind kind;

  /// Missatge per a l'usuari.
  String get message => switch (kind) {
    ArrivalReportErrorKind.sessionExpired => tr(
      'La sessió ha caducat. Torna a iniciar sessió.',
    ),
    ArrivalReportErrorKind.notAvailable => tr(
      'Reportar l’arribada encara no està disponible.',
    ),
    ArrivalReportErrorKind.unknownTarget => tr(
      'No coneixem aquesta parada o aquesta línia.',
    ),
    ArrivalReportErrorKind.routeNotAtStop => tr(
      'Aquesta línia no passa per aquesta parada.',
    ),
    ArrivalReportErrorKind.agencyNotCovered => tr(
      'Encara no podem rebre reports d’aquest operador.',
    ),
    ArrivalReportErrorKind.noMatchingTrip => tr(
      'No hem trobat cap vehicle d’aquesta línia que passi ara per aquí.',
    ),
    ArrivalReportErrorKind.alreadyReported => tr(
      'Ja has reportat l’arribada d’aquest vehicle en aquesta parada.',
    ),
    ArrivalReportErrorKind.tooSoon => tr(
      'Has enviat massa reports. Torna-ho a provar d’aquí a uns minuts.',
    ),
    ArrivalReportErrorKind.accountBlocked => tr(
      'El teu compte està bloquejat.',
    ),
    ArrivalReportErrorKind.invalidRequest => tr(
      'No s’ha pogut enviar el report.',
    ),
    ArrivalReportErrorKind.server => tr(
      'El servidor no respon ara mateix. Torna-ho a provar.',
    ),
    ArrivalReportErrorKind.connection => tr(
      'No s’ha pogut connectar amb el servidor.',
    ),
  };

  @override
  String toString() => message;
}

/// Reports d'arribada dels usuaris: `POST /arrival-reports` (US #37).
/// Cal haver iniciat sessió.
class ArrivalReportsApiService {
  ArrivalReportsApiService({http.Client? client, SessionService? session})
    : _client = client ?? http.Client(),
      _ownsClient = client == null,
      _session = session ?? SessionService.instance {
    _authClient = AuthenticatedClient(_session, inner: _client);
  }

  final http.Client _client;
  final bool _ownsClient;
  final SessionService _session;
  late final AuthenticatedClient _authClient;

  static const String path = '/arrival-reports';

  static const Duration _timeout = Duration(seconds: 20);

  Uri get _uri {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path');
  }

  /// Envia [request]. Retorna el que el backend ha enregistrat; si la
  /// resposta no es pot llegir, un resultat buit.
  Future<ArrivalReportResult> report(ArrivalReportRequest request) async {
    if (await _session.accessToken == null) {
      throw const ArrivalReportException(ArrivalReportErrorKind.sessionExpired);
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
            body: jsonEncode(request.toJson()),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const ArrivalReportException(ArrivalReportErrorKind.connection);
    } on http.ClientException {
      throw const ArrivalReportException(ArrivalReportErrorKind.connection);
    }

    final status = response.statusCode;
    final body = _decode(response);
    if (status >= 200 && status < 300) {
      return ArrivalReportResult.tryParse(body) ?? const ArrivalReportResult();
    }

    final restriction = accountBlockedIn(response);
    if (restriction != null) {
      ModerationStore.instance.markBlocked(restriction);
      throw const ArrivalReportException(ArrivalReportErrorKind.accountBlocked);
    }

    final byCode = _kindFromErrorCode(body);
    if (byCode != null) throw ArrivalReportException(byCode);

    final text = _errorText(body);
    throw ArrivalReportException(switch (status) {
      401 => ArrivalReportErrorKind.sessionExpired,
      404 when _mentionsStopOrRoute(text) =>
        ArrivalReportErrorKind.unknownTarget,
      404 => ArrivalReportErrorKind.notAvailable,
      422 => _unprocessableKind(text),
      409 => ArrivalReportErrorKind.alreadyReported,
      429 => ArrivalReportErrorKind.tooSoon,
      400 => ArrivalReportErrorKind.invalidRequest,
      _ => ArrivalReportErrorKind.server,
    });
  }

  /// El motiu exacte que envia el backend a `errorCode`, si el coneixem.
  static ArrivalReportErrorKind? _kindFromErrorCode(Object? body) {
    if (body is! Map) return null;
    return switch (body['errorCode']) {
      'route_not_at_stop' => ArrivalReportErrorKind.routeNotAtStop,
      'agency_not_supported' => ArrivalReportErrorKind.agencyNotCovered,
      'no_matching_trip' => ArrivalReportErrorKind.noMatchingTrip,
      'already_reported' => ArrivalReportErrorKind.alreadyReported,
      'rate_limited' => ArrivalReportErrorKind.tooSoon,
      _ => null,
    };
  }

  /// El 404 d'una parada o línia desconegudes du un `message` que ho
  /// explica; un endpoint no desplegat («Cannot POST /arrival-reports»), no.
  static bool _mentionsStopOrRoute(String text) =>
      RegExp(r'\b(stop|route|line)', caseSensitive: false).hasMatch(text);

  /// Els tres motius del 422; si no se'n reconeix cap, la línia que no
  /// para a la parada.
  static ArrivalReportErrorKind _unprocessableKind(String text) {
    if (text.contains('NO_MATCHING_TRIP')) {
      return ArrivalReportErrorKind.noMatchingTrip;
    }
    if (RegExp(
      'agenc|operator|cover|not supported|phase',
      caseSensitive: false,
    ).hasMatch(text)) {
      return ArrivalReportErrorKind.agencyNotCovered;
    }
    return ArrivalReportErrorKind.routeNotAtStop;
  }

  /// Text de l'error de NestJS: `message` (text o llista), `code` i `error`
  /// junts. Buit si el cos no és un objecte.
  static String _errorText(Object? body) {
    if (body is! Map) return '';
    final message = body['message'];
    return [
      if (message is List) message.join(' ') else message,
      body['code'],
      body['error'],
    ].where((part) => part != null).join(' ');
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
