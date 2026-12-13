import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:http/http.dart' as http;

/// Dispositius on l'usuari rep les notificacions push (US #276, #279).
class DevicesApiService {
  DevicesApiService({http.Client? client, SessionService? session})
    : _client = AuthenticatedClient(
        session ?? SessionService.instance,
        inner: client ?? http.Client(),
      );

  static const Duration _timeout = Duration(seconds: 20);

  final AuthenticatedClient _client;

  Uri _uri(String token) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base/me/devices/${Uri.encodeComponent(token)}');
  }

  /// `PUT /me/devices/{token}`: el compte rebrà les notificacions aquí. Si
  /// el dispositiu era d'un altre compte, aquell deixa de rebre-les-hi.
  Future<void> register(String token) async {
    final response = await _client
        .put(
          _uri(token),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'platform': 'ANDROID'}),
        )
        .timeout(_timeout);
    _check(response);
  }

  /// `DELETE /me/devices/{token}`: deixa de rebre-les.
  Future<void> remove(String token) async {
    _check(await _client.delete(_uri(token)).timeout(_timeout));
  }

  void _check(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    throw http.ClientException(
      'El servidor ha respost ${response.statusCode} a /me/devices',
    );
  }
}
