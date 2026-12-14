import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_station.dart';
import 'package:http/http.dart' as http;

/// Error en desar o consultar les parades desades.
class FavouriteStationsException implements Exception {
  const FavouriteStationsException(this.message, {this.sessionExpired = false});

  /// Missatge per a l'usuari.
  final String message;

  /// No hi ha sessió o ha caducat: cal tornar a entrar.
  final bool sessionExpired;

  @override
  String toString() => message;
}

/// Parades desades de l'usuari: `/me/favourite-stations`. Totes les
/// peticions necessiten la sessió.
class FavouriteStationsApiService {
  FavouriteStationsApiService({http.Client? client, SessionService? session})
    : _client = client ?? http.Client(),
      _ownsClient = client == null,
      _session = session ?? SessionService.instance {
    _authClient = AuthenticatedClient(_session, inner: _client);
  }

  final http.Client _client;
  final bool _ownsClient;
  final SessionService _session;
  late final AuthenticatedClient _authClient;

  static const String path = '/me/favourite-stations';

  /// Color per defecte de les parades desades (0xRRGGBBAA).
  static const int defaultColor = 0x2B3A67FF;

  /// Llargada màxima del nom que accepta el backend.
  static const int maxNameLength = 50;

  static const Duration _timeout = Duration(seconds: 20);

  static FavouriteStationsException get _session401 =>
      FavouriteStationsException(
        tr('La sessió ha caducat. Torna a iniciar sessió.'),
        sessionExpired: true,
      );

  Uri _uri([String suffix = '']) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path$suffix');
  }

  /// GET /me/favourite-stations
  Future<List<FavouriteStation>> fetchAll() async {
    final response = await _send(
      (client) =>
          client.get(_uri(), headers: const {'Accept': 'application/json'}),
    );
    _check(response, tr('No s’han pogut carregar les parades desades.'));

    final body = _decode(response);
    if (body is! List) return const [];
    return [
      for (final item in body.whereType<Map<dynamic, dynamic>>())
        FavouriteStation.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  /// POST /me/favourite-stations: desa la parada [stationId] amb [name].
  Future<FavouriteStation> create({
    required String stationId,
    required String name,
    int color = defaultColor,
  }) async {
    final trimmed = name.trim();
    final response = await _send(
      (client) => client.post(
        _uri(),
        headers: const {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'stationId': stationId,
          'name': trimmed.length > maxNameLength
              ? trimmed.substring(0, maxNameLength)
              : trimmed,
          'color': color,
        }),
      ),
    );
    _check(response, tr('No s’ha pogut desar la parada.'));

    final body = _decode(response);
    if (body is! Map) {
      throw FavouriteStationsException(tr('No s’ha pogut desar la parada.'));
    }
    return FavouriteStation.fromJson(Map<String, dynamic>.from(body));
  }

  /// DELETE /me/favourite-stations/{stationId}
  Future<void> delete(String stationId) async {
    final response = await _send(
      (client) => client.delete(
        _uri('/${Uri.encodeComponent(stationId)}'),
        headers: const {'Accept': 'application/json'},
      ),
    );
    _check(response, tr('No s’ha pogut treure la parada de les desades.'));
  }

  Future<http.Response> _send(
    Future<http.Response> Function(http.Client client) request,
  ) async {
    if (await _session.accessToken == null) throw _session401;

    try {
      return await request(_authClient).timeout(_timeout);
    } on TimeoutException {
      throw FavouriteStationsException(
        tr('No s’ha pogut connectar amb el servidor.'),
      );
    } on http.ClientException {
      throw FavouriteStationsException(
        tr('No s’ha pogut connectar amb el servidor.'),
      );
    }
  }

  void _check(http.Response response, String message) {
    final status = response.statusCode;
    if (status >= 200 && status < 300) return;
    if (status == 401) throw _session401;
    throw FavouriteStationsException(message);
  }

  dynamic _decode(http.Response response) {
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
