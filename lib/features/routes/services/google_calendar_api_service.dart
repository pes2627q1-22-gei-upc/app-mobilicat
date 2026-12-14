import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Per què ha fallat una operació amb Google Calendar.
enum GoogleCalendarErrorKind {
  /// No hi ha sessió o el backend ha respost 401: cal tornar a entrar.
  sessionExpired,

  /// L'usuari no ha donat permís per escriure al calendari (403).
  accessDenied,

  /// Google no ha donat cap codi, o no és vàlid (400).
  google,

  /// Un altre error del servidor, o no té Google Calendar configurat.
  server,

  /// Sense connexió o el servidor no respon a temps.
  connection,
}

class GoogleCalendarException implements Exception {
  const GoogleCalendarException(this.kind);

  final GoogleCalendarErrorKind kind;

  /// Missatge per a l'usuari.
  String get message => switch (kind) {
    GoogleCalendarErrorKind.sessionExpired => tr(
      'La sessió ha caducat. Torna a iniciar sessió.',
    ),
    GoogleCalendarErrorKind.accessDenied => tr(
      'Cal que donis permís a MobiliCat per afegir esdeveniments al teu '
      'calendari.',
    ),
    GoogleCalendarErrorKind.google => tr(
      'No s’ha pogut connectar amb Google. Torna-ho a provar.',
    ),
    GoogleCalendarErrorKind.server => tr(
      'El servidor no respon ara mateix. Torna-ho a provar.',
    ),
    GoogleCalendarErrorKind.connection => tr(
      'No s’ha pogut connectar amb el servidor.',
    ),
  };

  @override
  String toString() => message;
}

/// Si el backend pot escriure al Google Calendar de l'usuari.
@immutable
class GoogleCalendarStatus {
  const GoogleCalendarStatus({
    required this.available,
    required this.connected,
    this.account,
  });

  factory GoogleCalendarStatus.fromJson(Map<String, dynamic> json) =>
      GoogleCalendarStatus(
        available: json['available'] == true,
        connected: json['connected'] == true,
        account: json['account'] as String?,
      );

  /// Encara no se sap, o no hi ha sessió.
  static const unknown = GoogleCalendarStatus(
    available: false,
    connected: false,
  );

  /// Si el backend ho té configurat; si no, no es mostra res de Google.
  final bool available;
  final bool connected;

  /// Correu del compte de Google connectat, si se sap.
  final String? account;
}

/// Connexió amb Google Calendar: `/me/google-calendar` (#275). Totes les
/// peticions necessiten la sessió.
class GoogleCalendarApiService {
  GoogleCalendarApiService({http.Client? client, SessionService? session})
    : _client = client ?? http.Client(),
      _sessionOverride = session;

  final http.Client _client;
  final SessionService? _sessionOverride;

  // Es resol tard perquè els tests puguin substituir la sessió global.
  SessionService get _session => _sessionOverride ?? SessionService.instance;

  static const String path = '/me/google-calendar';

  // Connectar copia els trajectes que esperaven: pot trigar.
  static const Duration _timeout = Duration(seconds: 30);

  static const _jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  /// Plataforma on s'ha demanat el codi: Google l'ha de rebre al backend.
  static String get _platform {
    if (kIsWeb) return 'WEB';
    return defaultTargetPlatform == TargetPlatform.iOS ? 'IOS' : 'ANDROID';
  }

  Uri get _uri {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path');
  }

  /// GET /me/google-calendar
  Future<GoogleCalendarStatus> fetchStatus() async =>
      _status(await _send((client) => client.get(_uri, headers: _jsonHeaders)));

  /// PUT /me/google-calendar, amb el codi d'autorització de Google.
  Future<GoogleCalendarStatus> connect(String code) async => _status(
    await _send(
      (client) => client.put(
        _uri,
        headers: _jsonHeaders,
        body: jsonEncode({'code': code, 'platform': _platform}),
      ),
    ),
  );

  /// DELETE /me/google-calendar
  Future<void> disconnect() async {
    await _send((client) => client.delete(_uri, headers: _jsonHeaders));
  }

  GoogleCalendarStatus _status(http.Response response) {
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is Map<String, dynamic>) {
        return GoogleCalendarStatus.fromJson(body);
      }
    } on FormatException {
      // No és JSON: es tracta com un error del servidor.
    }
    throw const GoogleCalendarException(GoogleCalendarErrorKind.server);
  }

  /// Envia la petició i converteix els errors en [GoogleCalendarException].
  Future<http.Response> _send(
    Future<http.Response> Function(http.Client client) request,
  ) async {
    final session = _session;
    if (await session.accessToken == null) {
      throw const GoogleCalendarException(
        GoogleCalendarErrorKind.sessionExpired,
      );
    }

    final http.Response response;
    try {
      response = await request(AuthenticatedClient(session, inner: _client))
          .timeout(_timeout);
    } on Exception {
      // Sense connexió, fora de temps o sense poder renovar la sessió.
      throw const GoogleCalendarException(GoogleCalendarErrorKind.connection);
    }

    final status = response.statusCode;
    if (status >= 200 && status < 300) return response;
    throw GoogleCalendarException(switch (status) {
      400 => GoogleCalendarErrorKind.google,
      401 => GoogleCalendarErrorKind.sessionExpired,
      403 => GoogleCalendarErrorKind.accessDenied,
      _ => GoogleCalendarErrorKind.server,
    });
  }
}
