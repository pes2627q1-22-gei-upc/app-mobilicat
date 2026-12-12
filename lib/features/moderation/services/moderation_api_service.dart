import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// `errorCode` del 403 que retorna el guard als comptes bloquejats (#280).
const String accountBlockedErrorCode = 'account_blocked';

/// Si [response] és el 403 d'un compte bloquejat, el bloqueig; si no, null.
///
/// El cos esperat és `{ statusCode: 403, errorCode: "account_blocked",
/// message, restriction?: { reason, blockedAt, blockedUntil } }`.
AccountRestriction? accountBlockedIn(http.Response response) {
  if (response.statusCode != 403) return null;
  final body = _decodeBody(response);
  if (body is! Map || body['errorCode'] != accountBlockedErrorCode) {
    return null;
  }
  return AccountRestriction.tryParse(body['restriction']) ??
      const AccountRestriction();
}

enum ModerationErrorKind {
  /// No hi ha sessió o el backend ha respost 401.
  sessionExpired,

  /// El compte està bloquejat per a la part social (403 `account_blocked`).
  accountBlocked,

  /// L'usuari ha intentat denunciar un contingut seu (403).
  ownContent,

  /// Ja havia denunciat aquest contingut (409).
  alreadyReported,

  /// Ja té una sol·licitud pendent (409).
  alreadyAppealed,

  /// El contingut ja no existeix (404 que ho diu).
  notFound,

  /// Vol recórrer un bloqueig que ja no hi és (409).
  notBlocked,

  /// Cos invàlid (400).
  invalidRequest,

  /// Un altre error del servidor.
  server,

  /// Sense connexió o el servidor no respon a temps.
  connection,
}

class ModerationException implements Exception {
  const ModerationException(this.kind, {this.restriction});

  final ModerationErrorKind kind;

  /// El bloqueig, si [kind] és [ModerationErrorKind.accountBlocked].
  final AccountRestriction? restriction;

  String get message => switch (kind) {
    ModerationErrorKind.sessionExpired => tr(
      'La sessió ha caducat. Torna a iniciar sessió.',
    ),
    ModerationErrorKind.accountBlocked => tr(
      'El teu compte està bloquejat per participar a la comunitat.',
    ),
    ModerationErrorKind.ownContent => tr(
      'No pots denunciar el teu propi contingut.',
    ),
    ModerationErrorKind.alreadyReported => tr(
      'Ja havies denunciat aquest contingut.',
    ),
    ModerationErrorKind.alreadyAppealed => tr(
      'Ja tens una sol·licitud pendent de resposta.',
    ),
    ModerationErrorKind.notFound => tr('Aquest contingut ja no existeix.'),
    ModerationErrorKind.notBlocked => tr('El teu compte ja no està bloquejat'),
    ModerationErrorKind.invalidRequest => tr(
      'No s’ha pogut enviar. Revisa el que has escrit.',
    ),
    ModerationErrorKind.server => tr(
      'El servidor no respon ara mateix. Torna-ho a provar.',
    ),
    ModerationErrorKind.connection => tr(
      'No s’ha pogut connectar amb el servidor.',
    ),
  };

  @override
  String toString() => message;
}

/// Denúncies de contingut i bloqueig del compte (US #276). Tot demana
/// sessió.
///
/// - `POST /reports`: denunciar un missatge del xat o una incidència.
/// - `GET /me/moderation`: si el compte està bloquejat i la sol·licitud
///   per treure el bloqueig.
/// - `POST /me/block-appeal`: demanar que treguin el bloqueig.
class ModerationApiService {
  ModerationApiService({http.Client? client, SessionService? session})
    : _session = session ?? SessionService.instance {
    _client = AuthenticatedClient(_session, inner: client ?? http.Client());
  }

  static const String reportsPath = '/reports';
  static const String statusPath = '/me/moderation';
  static const String appealPath = '/me/block-appeal';

  static const Duration _timeout = Duration(seconds: 20);

  static const Map<String, String> _jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  final SessionService _session;
  late final AuthenticatedClient _client;

  Uri _uri(String path) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path');
  }

  /// Envia la denúncia [report].
  Future<void> report(ContentReport report) async {
    await _requireSession();
    final response = await _send(
      () => _client.post(
        _uri(reportsPath),
        headers: _jsonHeaders,
        body: jsonEncode(report.toJson()),
      ),
    );
    _throwIfFailed(response, conflict: ModerationErrorKind.alreadyReported);
  }

  /// L'estat de moderació de l'usuari.
  Future<ModerationStatus> fetchStatus() async {
    await _requireSession();
    final response = await _send(
      () => _client.get(_uri(statusPath), headers: _jsonHeaders),
    );
    _throwIfFailed(response, conflict: ModerationErrorKind.server);
    final body = _decodeBody(response);
    return body is Map
        ? ModerationStatus.fromJson(Map<String, dynamic>.from(body))
        : const ModerationStatus();
  }

  /// Demana que treguin el bloqueig, explicant-ho amb [message].
  Future<BlockAppeal> appealBlock(String message) async {
    await _requireSession();
    final response = await _send(
      () => _client.post(
        _uri(appealPath),
        headers: _jsonHeaders,
        body: jsonEncode({'message': message.trim()}),
      ),
    );
    // El 409 vol dir dues coses: ja n'hi ha una de pendent, o el compte ja
    // no està bloquejat («Your account is not blocked»).
    _throwIfFailed(
      response,
      conflict: _messageOf(response).contains('not blocked')
          ? ModerationErrorKind.notBlocked
          : ModerationErrorKind.alreadyAppealed,
    );
    return BlockAppeal.tryParse(_decodeBody(response)) ??
        BlockAppeal(
          status: AppealStatus.pending,
          message: message.trim(),
          createdAt: DateTime.now(),
        );
  }

  Future<void> _requireSession() async {
    if (await _session.accessToken == null) {
      throw const ModerationException(ModerationErrorKind.sessionExpired);
    }
  }

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(_timeout);
    } on TimeoutException {
      throw const ModerationException(ModerationErrorKind.connection);
    } on http.ClientException catch (error) {
      debugPrint('Error de connexió (moderació): $error');
      throw const ModerationException(ModerationErrorKind.connection);
    }
  }

  void _throwIfFailed(
    http.Response response, {
    required ModerationErrorKind conflict,
  }) {
    final status = response.statusCode;
    if (status >= 200 && status < 300) return;

    final restriction = accountBlockedIn(response);
    if (restriction != null) {
      throw ModerationException(
        ModerationErrorKind.accountBlocked,
        restriction: restriction,
      );
    }
    throw ModerationException(switch (status) {
      401 => ModerationErrorKind.sessionExpired,
      403 => ModerationErrorKind.ownContent,
      409 => conflict,
      404 when _mentionsContent(response) => ModerationErrorKind.notFound,
      400 => ModerationErrorKind.invalidRequest,
      _ => ModerationErrorKind.server,
    });
  }

  /// El 404 d'un contingut que no existeix du un `message` que ho diu; si
  /// no, la ruta no existeix («Cannot POST …») i és un error del servidor.
  bool _mentionsContent(http.Response response) {
    final text = _messageOf(response);
    if (text.startsWith('Cannot ')) return false;
    return RegExp(r'\b(message|incident)', caseSensitive: false).hasMatch(text);
  }

  /// El `message` d'un error del backend, o '' si no en porta.
  String _messageOf(http.Response response) {
    final body = _decodeBody(response);
    final message = body is Map ? body['message'] : null;
    return message is List ? message.join(' ') : message?.toString() ?? '';
  }
}

Object? _decodeBody(http.Response response) {
  if (response.bodyBytes.isEmpty) return null;
  try {
    return jsonDecode(utf8.decode(response.bodyBytes));
  } on FormatException {
    return null;
  }
}
