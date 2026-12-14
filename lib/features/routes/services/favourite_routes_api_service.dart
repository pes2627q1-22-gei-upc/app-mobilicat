import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Per què ha fallat una operació amb les rutes desades.
enum FavouriteRoutesErrorKind {
  /// No hi ha sessió o el backend ha respost 401: cal tornar a entrar.
  sessionExpired,

  /// El backend encara no té l'endpoint (404 sense motiu concret).
  notAvailable,

  /// Un trajecte o parada de l'itinerari no és a la base de dades (404).
  unknownTripOrStop,

  /// La ruta desada no existeix o no és de l'usuari (404 en PATCH/DELETE).
  notFound,

  /// Cos o itinerari invàlids (400).
  invalidRequest,

  /// Un altre error del servidor.
  server,

  /// Sense connexió o el servidor no respon a temps.
  connection,
}

class FavouriteRoutesException implements Exception {
  const FavouriteRoutesException(this.kind);

  final FavouriteRoutesErrorKind kind;

  /// Missatge per a l'usuari.
  String get message {
    switch (kind) {
      case FavouriteRoutesErrorKind.sessionExpired:
        return tr('La sessió ha caducat. Torna a iniciar sessió.');
      case FavouriteRoutesErrorKind.notAvailable:
        return tr('Desar rutes encara no està disponible.');
      case FavouriteRoutesErrorKind.unknownTripOrStop:
        return tr(
          'Aquesta ruta té trajectes o parades que encara no podem desar.',
        );
      case FavouriteRoutesErrorKind.notFound:
        return tr('Aquesta ruta desada ja no existeix.');
      case FavouriteRoutesErrorKind.invalidRequest:
        return tr('No s’ha pogut desar aquesta ruta.');
      case FavouriteRoutesErrorKind.server:
        return tr('El servidor no respon ara mateix. Torna-ho a provar.');
      case FavouriteRoutesErrorKind.connection:
        return tr('No s’ha pogut connectar amb el servidor.');
    }
  }

  @override
  String toString() => message;
}

/// Rutes desades de l'usuari: `/me/favourite-routes` (#187). Totes les
/// peticions necessiten la sessió.
class FavouriteRoutesApiService {
  FavouriteRoutesApiService({http.Client? client, SessionService? session})
    : _client = client ?? http.Client(),
      _ownsClient = client == null,
      _session = session ?? SessionService.instance {
    _authClient = AuthenticatedClient(_session, inner: _client);
  }

  final http.Client _client;
  final bool _ownsClient;
  final SessionService _session;
  late final AuthenticatedClient _authClient;

  static const String path = '/me/favourite-routes';

  /// Augmenta cada cop que es desa una ruta nova, perquè la pantalla de rutes
  /// desades es refresqui sense que l'usuari ho demani.
  static final ValueNotifier<int> createdCount = ValueNotifier(0);

  /// Rutes que el backend no ha pogut desar (p. ex. perquè encara no té el
  /// viatge a la base de dades) i que es guarden al dispositiu mentre l'app
  /// és oberta, perquè l'usuari les vegi igualment a Rutes.
  static final List<FavouriteRoute> _localRoutes = [];

  static List<FavouriteRoute> get localRoutes =>
      List.unmodifiable(_localRoutes);

  /// Desa [route] només al dispositiu i avisa la pantalla de rutes.
  static void saveLocally(FavouriteRoute route) {
    _localRoutes.insert(0, route);
    createdCount.value++;
  }

  /// En tancar la sessió, les rutes locals d'aquell usuari desapareixen.
  static void clearLocal() => _localRoutes.clear();

  static const Duration _timeout = Duration(seconds: 30);

  static const _jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  Uri _uri([String suffix = '']) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path$suffix');
  }

  /// GET /me/favourite-routes, més les rutes desades només al dispositiu
  /// (primer). Si el backend falla però n'hi ha de locals, es mostren
  /// aquestes.
  Future<List<FavouriteRoute>> fetchAll() async {
    final List<FavouriteRoute> remote;
    try {
      final response = await _send(
        (client) => client.get(_uri(), headers: _jsonHeaders),
      );
      _check(response, notFound: FavouriteRoutesErrorKind.notAvailable);

      final body = _decode(response);
      remote = body is! List
          ? const []
          : body
                .whereType<Map<dynamic, dynamic>>()
                .map(
                  (item) =>
                      FavouriteRoute.fromJson(Map<String, dynamic>.from(item)),
                )
                .toList();
    } on FavouriteRoutesException catch (error) {
      if (error.kind == FavouriteRoutesErrorKind.sessionExpired ||
          _localRoutes.isEmpty) {
        rethrow;
      }
      return localRoutes;
    }
    return [...localRoutes, ...remote];
  }

  /// POST /me/favourite-routes: desa [itinerary] (el que retorna
  /// `Itinerary.toFavouritePayload`) amb el nom i l'horari habitual.
  Future<FavouriteRoute> create({
    required String name,
    required Map<String, dynamic> itinerary,
    required Set<Weekday> weekdays,
    required String targetTime,
    required TimePreference timePreference,
  }) async {
    final response = await _send(
      (client) => client.post(
        _uri(),
        headers: _jsonHeaders,
        body: jsonEncode({
          'name': name,
          'itinerary': itinerary,
          'weekdays': _weekdaysJson(weekdays),
          'targetTime': targetTime,
          'timePreference': timePreference.apiValue,
        }),
      ),
    );
    _check(response, notFound: FavouriteRoutesErrorKind.notAvailable);
    final route = _route(response);
    createdCount.value++;
    return route;
  }

  /// PATCH /me/favourite-routes/{id}: només canvia els camps indicats.
  Future<FavouriteRoute> update(
    String favouriteRouteId, {
    String? name,
    Set<Weekday>? weekdays,
    String? targetTime,
    TimePreference? timePreference,
  }) async {
    final localIndex = _localRoutes.indexWhere(
      (route) => route.favouriteRouteId == favouriteRouteId,
    );
    if (localIndex >= 0) {
      final current = _localRoutes[localIndex];
      final updated = FavouriteRoute(
        favouriteRouteId: current.favouriteRouteId,
        personalizedRouteId: current.personalizedRouteId,
        name: name ?? current.name,
        weekdays: weekdays == null
            ? current.weekdays
            : [
                for (final day in Weekday.values)
                  if (weekdays.contains(day)) day,
              ],
        targetTime: targetTime ?? current.targetTime,
        timePreference: timePreference ?? current.timePreference,
        route: current.route,
      );
      _localRoutes[localIndex] = updated;
      return updated;
    }

    final response = await _send(
      (client) => client.patch(
        _uri('/${Uri.encodeComponent(favouriteRouteId)}'),
        headers: _jsonHeaders,
        body: jsonEncode({
          'name': ?name,
          if (weekdays != null) 'weekdays': _weekdaysJson(weekdays),
          'targetTime': ?targetTime,
          if (timePreference != null) 'timePreference': timePreference.apiValue,
        }),
      ),
    );
    _check(response, notFound: FavouriteRoutesErrorKind.notFound);
    return _route(response);
  }

  /// DELETE /me/favourite-routes/{id}
  Future<void> delete(String favouriteRouteId) async {
    final before = _localRoutes.length;
    _localRoutes.removeWhere(
      (route) => route.favouriteRouteId == favouriteRouteId,
    );
    if (_localRoutes.length != before) return;

    final response = await _send(
      (client) => client.delete(
        _uri('/${Uri.encodeComponent(favouriteRouteId)}'),
        headers: const {'Accept': 'application/json'},
      ),
    );
    _check(response, notFound: FavouriteRoutesErrorKind.notFound);
  }

  List<String> _weekdaysJson(Set<Weekday> weekdays) => [
    // Sempre en ordre de setmana i sense repetits.
    for (final day in Weekday.values)
      if (weekdays.contains(day)) day.apiValue,
  ];

  Future<http.Response> _send(
    Future<http.Response> Function(http.Client client) request,
  ) async {
    if (await _session.accessToken == null) {
      throw const FavouriteRoutesException(
        FavouriteRoutesErrorKind.sessionExpired,
      );
    }

    try {
      return await request(_authClient).timeout(_timeout);
    } on TimeoutException {
      throw const FavouriteRoutesException(FavouriteRoutesErrorKind.connection);
    } on http.ClientException {
      throw const FavouriteRoutesException(FavouriteRoutesErrorKind.connection);
    }
  }

  /// Converteix els errors HTTP en [FavouriteRoutesException]. [notFound] és
  /// el que significa un 404 sense missatge sobre un viatge o una parada.
  void _check(
    http.Response response, {
    required FavouriteRoutesErrorKind notFound,
  }) {
    final status = response.statusCode;
    if (status >= 200 && status < 300) return;

    if (status == 401) {
      throw const FavouriteRoutesException(
        FavouriteRoutesErrorKind.sessionExpired,
      );
    }
    if (status == 404) {
      throw FavouriteRoutesException(
        _mentionsTripOrStop(response)
            ? FavouriteRoutesErrorKind.unknownTripOrStop
            : notFound,
      );
    }
    if (status == 400) {
      throw const FavouriteRoutesException(
        FavouriteRoutesErrorKind.invalidRequest,
      );
    }
    throw const FavouriteRoutesException(FavouriteRoutesErrorKind.server);
  }

  /// El 404 d'un itinerari amb un viatge o parada desconeguts du un
  /// `message` que ho explica; un endpoint no desplegat, no.
  bool _mentionsTripOrStop(http.Response response) {
    final body = _decode(response);
    if (body is! Map) return false;
    final message = body['message'];
    final text = message is List ? message.join(' ') : message?.toString();
    if (text == null) return false;
    return RegExp(
      r'\b(trip|stop|viatge|parada)',
      caseSensitive: false,
    ).hasMatch(text);
  }

  dynamic _decode(http.Response response) {
    if (response.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      return null;
    }
  }

  FavouriteRoute _route(http.Response response) {
    final body = _decode(response);
    if (body is! Map) {
      throw const FavouriteRoutesException(FavouriteRoutesErrorKind.server);
    }
    return FavouriteRoute.fromJson(Map<String, dynamic>.from(body));
  }

  void dispose() {
    _authClient.close();
    if (_ownsClient) _client.close();
  }
}
