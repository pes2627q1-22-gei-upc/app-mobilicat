import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/chat/model/chat_message.dart';
import 'package:app_mobilicat/features/chat/services/chat_exception.dart';
import 'package:app_mobilicat/features/moderation/services/moderation_api_service.dart';
import 'package:http/http.dart' as http;

/// Part REST del xat de les línies (US #153):
/// - `GET /chat/messages`: l'historial, per pàgines. És públic.
/// - `DELETE /chat/messages/{id}`: esborra un missatge propi.
///
/// Els missatges nous arriben pel socket (`ChatRealtime`).
class ChatApiService {
  ChatApiService({http.Client? client, SessionService? session})
    : _client = client ?? http.Client(),
      _ownsClient = client == null,
      _session = session ?? SessionService.instance {
    _authClient = AuthenticatedClient(_session, inner: _client);
  }

  static const String path = '/chat/messages';

  /// Missatges per pàgina (el backend en permet fins a 100).
  static const int pageSize = 30;

  static const Duration _timeout = Duration(seconds: 20);

  final http.Client _client;
  final bool _ownsClient;
  final SessionService _session;
  late final AuthenticatedClient _authClient;

  Uri _uri([String suffix = '', Map<String, String>? query]) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path$suffix').replace(queryParameters: query);
  }

  /// Una pàgina de l'historial de la línia [routeId], del més nou al més
  /// antic. Amb [before] (el `nextCursor` de la pàgina anterior), els
  /// missatges anteriors.
  Future<ChatPage> fetchPage(
    String routeId, {
    String? before,
    int limit = pageSize,
  }) async {
    final http.Response response;
    try {
      response = await _client
          .get(
            _uri('', {
              'routeId': routeId,
              'before': ?before,
              'limit': '$limit',
            }),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(_timeout);
    } on Object {
      throw ChatException(tr('No s’han pogut carregar els missatges.'));
    }

    if (response.statusCode == 404) {
      throw ChatException(
        tr('Aquesta línia no té xat.'),
        statusCode: 404,
        errorCode: 'chat_not_found',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ChatException(
        tr('No s’han pogut carregar els missatges.'),
        statusCode: response.statusCode,
      );
    }

    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final messages = body is Map ? body['messages'] : null;
    final cursor = body is Map ? body['nextCursor'] : null;
    return ChatPage(
      messages: [
        if (messages is List)
          for (final item in messages) ?ChatMessage.fromJson(item),
      ],
      nextCursor: cursor is String && cursor.isNotEmpty ? cursor : null,
    );
  }

  /// Esborra un missatge de l'usuari. El backend avisa la resta de la sala
  /// (`message:deleted`).
  Future<void> delete(String messageId) async {
    final http.Response response;
    try {
      response = await _authClient
          .delete(_uri('/${Uri.encodeComponent(messageId)}'))
          .timeout(_timeout);
    } on Object {
      throw ChatException(tr('No s’ha pogut esborrar el missatge.'));
    }
    // Ja no hi era: el resultat és el mateix.
    if (response.statusCode == 404) return;
    if (response.statusCode == 401) {
      throw ChatException(
        tr('La sessió ha caducat. Torna a iniciar sessió.'),
        statusCode: 401,
      );
    }
    final restriction = accountBlockedIn(response);
    if (restriction != null) {
      throw ChatException(
        tr('El teu compte està bloquejat.'),
        statusCode: 403,
        errorCode: accountBlockedErrorCode,
        restriction: restriction,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ChatException(
        tr('No s’ha pogut esborrar el missatge.'),
        statusCode: response.statusCode,
      );
    }
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
