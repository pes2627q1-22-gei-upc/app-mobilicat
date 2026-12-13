import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:http/http.dart' as http;

/// Preferències que el backend desa per a cada compte.
class PreferencesApiService {
  PreferencesApiService({http.Client? client, SessionService? session})
    : _client = AuthenticatedClient(
        session ?? SessionService.instance,
        inner: client ?? http.Client(),
      );

  static const Duration _timeout = Duration(seconds: 20);

  final AuthenticatedClient _client;

  Uri get _uri {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base/me/preferences');
  }

  /// `PATCH /me/preferences`: canvia només l'idioma (`ca`, `es` o `en`).
  Future<void> updateLanguage(String code) async {
    final response = await _client
        .patch(
          _uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'language': code}),
        )
        .timeout(_timeout);
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    throw http.ClientException(
      'El servidor ha respost ${response.statusCode} a /me/preferences',
    );
  }
}
