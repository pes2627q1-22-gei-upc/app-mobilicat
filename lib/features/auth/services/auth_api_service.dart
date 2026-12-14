import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:http/http.dart' as http;

class AuthApiService {
  AuthApiService({http.Client? client, SessionService? session})
    : _client = client ?? http.Client(),
      _ownsClient = client == null,
      _session = session ?? SessionService.instance {
    // Mateix client de base: als tests, una sola resposta simulada per a tot.
    _authClient = AuthenticatedClient(_session, inner: _client);
  }

  /// Per a les peticions públiques (login, registre).
  final http.Client _client;
  final bool _ownsClient;
  final SessionService _session;

  /// Per a les peticions que necessiten la sessió (afegeix el token).
  late final AuthenticatedClient _authClient;

  static const Duration _timeout = Duration(seconds: 20);

  Uri _uri(String path) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path');
  }

  /// POST públic amb un cos JSON. Sense connexió, o si el servidor no respon
  /// a temps, llança un missatge per a l'usuari en lloc de l'error del client
  /// HTTP (p. ex. "ClientException: Failed to fetch").
  Future<http.Response> _postJson(
    String path,
    Object body, {
    String? accessToken,
  }) async {
    try {
      return await _client
          .post(
            _uri(path),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              if (accessToken != null) 'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode(body),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw Exception(tr('No s’ha pogut connectar amb el servidor.'));
    } on http.ClientException {
      throw Exception(tr('No s’ha pogut connectar amb el servidor.'));
    }
  }

  /// POST /auth/register
  Future<void> register({
    required String nickname,
    required String email,
    required String password,
    String? preferredName,
  }) async {
    final response = await _postJson('/auth/register', {
      'nickname': nickname,
      'email': email,
      'password': password,
      if (preferredName != null && preferredName.isNotEmpty)
        'preferredName': preferredName,
    });

    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 409) {
        throw Exception(
          tr('El nickname o el correu electrònic ja estan en ús.'),
        );
      }
      throw Exception(tr('No s’ha pogut completar el registre.'));
    }

    await _startSession(response);
  }

  /// POST /auth/google. Inicia la sessió i retorna null.
  ///
  /// Si el compte encara no té contrasenya, no la inicia: retorna els tokens,
  /// que cal passar a [createPassword] amb la contrasenya que triï l'usuari.
  Future<SessionTokens?> loginWithGoogle({required String idToken}) async {
    final response = await _postJson('/auth/google', {'idToken': idToken});

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(tr('No s’ha pogut iniciar sessió amb Google.'));
    }

    final data = _decodeObject(response, '/auth/google');
    if (data['hasPassword'] == false) return SessionTokens.fromJson(data);

    await _startSession(response);
    return null;
  }

  /// POST /auth/password: crea la contrasenya d'un compte de Google que no en
  /// tenia i inicia la sessió amb els [tokens] de [loginWithGoogle].
  Future<void> createPassword({
    required SessionTokens tokens,
    required String password,
  }) async {
    final response = await _postJson('/auth/password', {
      'password': password,
    }, accessToken: tokens.accessToken);

    if (response.statusCode == 401) throw const SessionExpiredException();
    if (response.statusCode == 409) {
      throw Exception(
        tr('Aquest compte ja té contrasenya. Torna a entrar amb Google.'),
      );
    }
    if (!_isSuccess(response)) {
      throw Exception(tr('No s’ha pogut desar la contrasenya.'));
    }

    await _session.signIn(
      accessToken: tokens.accessToken,
      refreshToken: tokens.refreshToken,
    );
  }

  /// POST /auth/password/forgot: envia un correu, en l'idioma de l'app, amb
  /// l'enllaç per canviar la contrasenya. No diu si el correu té compte.
  Future<void> requestPasswordReset({required String email}) async {
    final response = await _postJson('/auth/password/forgot', {
      'email': email,
      'language': AppLanguage.code,
    });

    if (response.statusCode == 429) {
      throw Exception(
        tr('Ja has demanat un enllaç fa poc. Espera uns minuts.'),
      );
    }
    if (!_isSuccess(response)) {
      throw Exception(tr('No s’ha pogut enviar el correu.'));
    }
  }

  /// POST /auth/password/reset: canvia la contrasenya amb el [token] de
  /// l'enllaç. Tanca la sessió a tots els dispositius i no n'inicia cap.
  Future<void> resetPassword({
    required String token,
    required String password,
  }) async {
    final response = await _postJson('/auth/password/reset', {
      'token': token,
      'password': password,
    });

    if (response.statusCode == 401) throw const ResetLinkExpiredException();
    if (!_isSuccess(response)) {
      throw Exception(tr('No s’ha pogut desar la contrasenya.'));
    }
  }

  /// POST /auth/login
  Future<void> login({
    required String identifier,
    required String password,
  }) async {
    final response = await _postJson('/auth/login', {
      'identifier': identifier,
      'password': password,
    });

    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 401) {
        throw Exception(tr('Credencials incorrectes.'));
      }
      throw Exception(tr('Error en l’inici de sessió.'));
    }

    await _startSession(response);
  }

  /// Petició que necessita la sessió, amb el mateix límit de temps que les
  /// públiques. Sense token, o si el backend respon 401 i no es pot renovar,
  /// llança SessionExpiredException.
  Future<http.Response> _sendAuthenticated(
    Future<http.Response> Function(http.Client client) send,
  ) async {
    if (await _session.accessToken == null) {
      throw const SessionExpiredException();
    }

    final http.Response response;
    try {
      response = await send(_authClient).timeout(_timeout);
    } on TimeoutException {
      throw Exception(tr('No s’ha pogut connectar amb el servidor.'));
    } on http.ClientException {
      throw Exception(tr('No s’ha pogut connectar amb el servidor.'));
    }

    if (response.statusCode == 401) {
      throw const SessionExpiredException();
    }
    return response;
  }

  static bool _isSuccess(http.Response response) =>
      response.statusCode >= 200 && response.statusCode < 300;

  Map<String, dynamic> _decodeObject(http.Response response, String what) {
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! Map<String, dynamic>) {
      throw FormatException('La resposta de $what no és vàlida.');
    }
    return data;
  }

  /// GET /me: dades del compte de l'usuari identificat.
  Future<Map<String, dynamic>> fetchMe() async {
    final response = await _sendAuthenticated(
      (client) =>
          client.get(_uri('/me'), headers: {'Accept': 'application/json'}),
    );

    if (!_isSuccess(response)) {
      throw Exception(tr('No s’han pogut carregar les dades del perfil.'));
    }

    return _decodeObject(response, '/me');
  }

  /// PATCH /me: canvia només els camps de [changes] i retorna el compte
  /// sencer. Una `bio` o una `birthDate` a null s'esborren.
  Future<Map<String, dynamic>> updateMe(Map<String, Object?> changes) async {
    final response = await _sendAuthenticated(
      (client) => client.patch(
        _uri('/me'),
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode(changes),
      ),
    );

    if (response.statusCode == 409) {
      // "Nickname already in use" o "Email already in use"
      final message = _errorMessage(response) ?? '';
      if (message.startsWith('Nickname')) {
        throw ProfileUpdateException(
          tr('Aquest nom d’usuari ja està en ús.'),
          field: ProfileField.nickname,
        );
      }
      if (message.startsWith('Email')) {
        throw ProfileUpdateException(
          tr('Aquest correu ja està en ús.'),
          field: ProfileField.email,
        );
      }
      throw ProfileUpdateException(
        tr('El nickname o el correu electrònic ja estan en ús.'),
      );
    }
    if (response.statusCode == 400) {
      throw ProfileUpdateException(tr('Hi ha dades no vàlides.'));
    }
    if (!_isSuccess(response)) {
      throw ProfileUpdateException(tr('No s’ha pogut desar el perfil.'));
    }

    return _decodeObject(response, '/me');
  }

  /// GET /users/{userId}/avatar: la foto de perfil, o null si no en té.
  Future<Uint8List?> fetchAvatar(String userId) async {
    final response = await _sendAuthenticated(
      (client) =>
          client.get(_uri('/users/${Uri.encodeComponent(userId)}/avatar')),
    );

    if (response.statusCode == 404) return null;
    if (!_isSuccess(response)) {
      throw Exception(tr('No s’ha pogut carregar la foto de perfil.'));
    }
    final bytes = response.bodyBytes;
    return bytes.isEmpty ? null : bytes;
  }

  /// PUT /me/avatar: desa [picture] com a foto de perfil. El cos és la
  /// imatge mateixa, amb el seu tipus com a Content-Type.
  Future<void> uploadAvatar(Uint8List picture) async {
    final contentType = imageContentType(picture);
    if (contentType == null) {
      throw ProfileUpdateException(tr('Format d’imatge no admès.'));
    }

    final response = await _sendAuthenticated(
      (client) => client.put(
        _uri('/me/avatar'),
        headers: {'Content-Type': contentType},
        body: picture,
      ),
    );

    switch (response.statusCode) {
      case 413:
        throw ProfileUpdateException(tr('La foto és massa gran.'));
      case 400 || 415:
        throw ProfileUpdateException(tr('Format d’imatge no admès.'));
    }
    if (!_isSuccess(response)) {
      throw ProfileUpdateException(tr('No s’ha pogut desar la foto.'));
    }
  }

  /// DELETE /me/avatar: treu la foto de perfil.
  Future<void> deleteAvatar() async {
    final response = await _sendAuthenticated(
      (client) => client.delete(_uri('/me/avatar')),
    );

    if (!_isSuccess(response)) {
      throw ProfileUpdateException(tr('No s’ha pogut eliminar la foto.'));
    }
  }

  /// DELETE /me: elimina el compte de l'usuari actual (#211).
  Future<void> deleteAccount() async {
    final response = await _sendAuthenticated(
      (client) =>
          client.delete(_uri('/me'), headers: {'Accept': 'application/json'}),
    );

    if (!_isSuccess(response)) {
      throw Exception(tr('No s’ha pogut eliminar el compte.'));
    }

    // Tanca la sessió localment un cop eliminat al servidor.
    await logout();
  }

  /// GET /me/export-data: descarrega les dades personals (#212).
  Future<Map<String, dynamic>> exportUserData() async {
    final response = await _sendAuthenticated(
      (client) => client.get(
        _uri('/me/export-data'),
        headers: {'Accept': 'application/json'},
      ),
    );

    if (!_isSuccess(response)) {
      throw Exception(tr('No s’han pogut exportar les dades personals.'));
    }

    return _decodeObject(response, '/me/export-data');
  }

  /// El `message` d'una resposta d'error del backend, si n'és un text.
  static String? _errorMessage(http.Response response) {
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      final message = data is Map<String, dynamic> ? data['message'] : null;
      return message is String ? message : null;
    } on FormatException {
      return null;
    }
  }

  /// Tanca la sessió al servidor i al dispositiu.
  Future<void> logout() => _session.signOut();

  Future<void> _startSession(http.Response response) async {
    final tokens = SessionTokens.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );

    await _session.signIn(
      accessToken: tokens.accessToken,
      refreshToken: tokens.refreshToken,
    );
  }

  void dispose() {
    _authClient.close();

    if (_ownsClient) {
      _client.close();
    }
  }
}

/// No hi ha cap sessió vàlida: cal tornar a iniciar sessió.
class SessionExpiredException implements Exception {
  const SessionExpiredException();

  @override
  String toString() => tr('La sessió ha caducat. Torna a iniciar sessió.');
}

/// L'enllaç per canviar la contrasenya no és vàlid, ha caducat o ja s'ha fet
/// servir.
class ResetLinkExpiredException implements Exception {
  const ResetLinkExpiredException();

  @override
  String toString() => tr('Aquest enllaç ja no serveix');
}

/// Camp del perfil al qual es refereix un error, per mostrar-lo al costat.
enum ProfileField { nickname, email }

/// No s'ha pogut desar el perfil o la foto. El missatge és per a l'usuari.
class ProfileUpdateException implements Exception {
  const ProfileUpdateException(this.message, {this.field});

  final String message;

  /// El camp que cal corregir, si l'error és d'un camp concret.
  final ProfileField? field;

  @override
  String toString() => message;
}

/// Tipus d'una imatge segons els primers bytes (el que comprova el
/// backend), o null si no és JPEG, PNG ni WebP.
String? imageContentType(Uint8List bytes) {
  bool startsWith(List<int> prefix, [int offset = 0]) {
    if (bytes.length < offset + prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[offset + i] != prefix[i]) return false;
    }
    return true;
  }

  if (startsWith(const [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (startsWith(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return 'image/png';
  }
  // "RIFF", la mida (4 bytes) i "WEBP".
  if (startsWith(ascii.encode('RIFF')) && startsWith(ascii.encode('WEBP'), 8)) {
    return 'image/webp';
  }
  return null;
}
