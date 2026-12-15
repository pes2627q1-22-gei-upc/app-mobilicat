import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/profile/model/public_user_profile.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// No s'ha pogut carregar el perfil d'un altre usuari.
class PublicProfileException implements Exception {
  const PublicProfileException(this.message);

  /// Per a l'usuari.
  final String message;

  @override
  String toString() => message;
}

/// Perfil d'un altre usuari: `GET /users/{userId}` i la seva foto.
class PublicProfileApiService {
  PublicProfileApiService({http.Client? client, SessionService? session})
    : _client = AuthenticatedClient(
        session ?? SessionService.instance,
        inner: client ?? http.Client(),
      ),
      _avatars = AuthApiService(client: client, session: session);

  static const Duration _timeout = Duration(seconds: 20);

  final AuthenticatedClient _client;
  final AuthApiService _avatars;

  Uri _uri(String userId) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base/users/${Uri.encodeComponent(userId)}');
  }

  /// Llança [PublicProfileException] si no es pot carregar. Sense foto, si
  /// només falla la foto.
  Future<PublicUserProfile> fetch(String userId) async {
    final http.Response response;
    try {
      response = await _client
          .get(_uri(userId), headers: const {'Accept': 'application/json'})
          .timeout(_timeout);
    } on Object {
      throw PublicProfileException(
        tr('No s’ha pogut connectar amb el servidor.'),
      );
    }
    switch (response.statusCode) {
      case 200:
        break;
      case 404:
        throw PublicProfileException(tr('Aquest usuari ja no existeix.'));
      case 401:
        throw PublicProfileException(
          tr('Inicia sessió per veure el perfil dels altres usuaris.'),
        );
      default:
        throw PublicProfileException(tr('No s’ha pogut carregar el perfil.'));
    }

    final PublicUserProfile? profile;
    try {
      profile = PublicUserProfile.tryParse(
        jsonDecode(utf8.decode(response.bodyBytes)),
      );
    } on FormatException {
      throw PublicProfileException(tr('No s’ha pogut carregar el perfil.'));
    }
    if (profile == null) {
      throw PublicProfileException(tr('No s’ha pogut carregar el perfil.'));
    }

    try {
      return profile.withPicture(await _avatars.fetchAvatar(userId));
    } on Object catch (error) {
      debugPrint('No s’ha pogut carregar la foto de l’usuari: $error');
      return profile;
    }
  }

  void dispose() => _client.close();
}
