import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/model/mobility_recommendation.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Recomanacions de trajectes de l'usuari (US #30).
///
/// `GET /users/me/recommendations`, amb el JSON de [MobilityRecommendation].
/// L'endpoint encara no existeix al backend (#331–#333), així que aquest
/// servei mai no falla: un 404 (també el «Cannot GET» de Nest), qualsevol
/// altre error del servidor, una resposta il·legible o la manca de xarxa vol
/// dir «cap recomanació». L'usuari no ha de veure mai un error per això.
class RecommendationsApiService {
  RecommendationsApiService({http.Client? client, SessionService? session})
    : _client = AuthenticatedClient(
        session ?? SessionService.instance,
        inner: client ?? http.Client(),
      );

  static const String path = '/users/me/recommendations';

  static const Duration _timeout = Duration(seconds: 15);

  final AuthenticatedClient _client;

  Uri get _uri {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path');
  }

  /// Recomanacions per mostrar ara, de més a menys rellevant; buida si no
  /// n'hi ha o no es poden obtenir.
  Future<List<MobilityRecommendation>> fetch() async {
    final http.Response response;
    try {
      response = await _client
          .get(_uri, headers: const {'Accept': 'application/json'})
          .timeout(_timeout);
    } on Object catch (error) {
      debugPrint('No s’han pogut carregar les recomanacions: $error');
      return const [];
    }

    // 404: l'endpoint encara no existeix (o l'usuari no en té). Sense soroll.
    if (response.statusCode == 404) return const [];
    if (response.statusCode < 200 || response.statusCode >= 300) {
      debugPrint(
        'Recomanacions: el servidor ha respost ${response.statusCode}',
      );
      return const [];
    }

    try {
      return MobilityRecommendation.listFromJson(
        jsonDecode(utf8.decode(response.bodyBytes)),
      );
    } on Object catch (error) {
      debugPrint('Recomanacions: resposta il·legible: $error');
      return const [];
    }
  }

  void dispose() => _client.close();
}
