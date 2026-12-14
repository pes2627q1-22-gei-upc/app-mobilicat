import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/active_route/model/active_route.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:http/http.dart' as http;

/// No s'ha pogut iniciar, consultar o finalitzar la ruta activa.
class ActiveRouteException implements Exception {
  const ActiveRouteException(this.message);

  /// Per a l'usuari.
  final String message;

  @override
  String toString() => message;
}

/// La ruta que l'usuari està fent: `/me/active-route` (US #50).
class ActiveRouteApiService {
  ActiveRouteApiService({http.Client? client, SessionService? session})
    : _client = AuthenticatedClient(
        session ?? SessionService.instance,
        inner: client ?? http.Client(),
      );

  static const Duration _timeout = Duration(seconds: 25);

  final AuthenticatedClient _client;

  Uri get _uri {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base/me/active-route');
  }

  /// Si el backend pot seguir l'itinerari: ha de tenir algun tram de
  /// transport públic amb els ids de la línia i les parades. No en porten les
  /// rutes desades ni les compartides.
  static bool canFollow(Itinerary itinerary) =>
      itinerary.legs.any((leg) => leg.transitIds != null);

  /// `PUT`: inicia la ruta i substitueix la que hi hagués.
  Future<ActiveRoute> start(Itinerary itinerary) async {
    String iso(DateTime time) => time.toUtc().toIso8601String();
    final destination = itinerary.destination.name.trim();
    final response = await _send(
      () => _client.put(
        _uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'destinationName': destination.isEmpty
              ? tr('Destí')
              : destination.substring(0, destination.length.clamp(0, 200)),
          'endsAt': iso(itinerary.endTime),
          'stretches': [
            for (final (index, leg) in itinerary.legs.indexed)
              if (leg.transitIds case final ids?)
                {
                  'sequence': index,
                  'lineName': leg.line?.shortName ?? leg.mode.label,
                  'routeId': ids.routeId,
                  'fromStopId': ids.fromStopId,
                  'toStopId': ids.toStopId,
                  'intermediateStopIds': ids.intermediateStopIds,
                  'scheduledStartTime': iso(
                    leg.scheduledStartTime ?? leg.startTime,
                  ),
                  'endTime': iso(leg.endTime),
                },
          ],
        }),
      ),
    );
    if (response.statusCode != 200) throw _error();
    return _parse(response).withItinerary(itinerary);
  }

  /// `GET`: la ruta activa amb el que l'afecta ara, o null si no n'hi ha cap.
  Future<ActiveRoute?> fetch() async {
    final response = await _send(() => _client.get(_uri));
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) throw _error();
    return _parse(response);
  }

  /// `DELETE`: la finalitza.
  Future<void> finish() async {
    final response = await _send(() => _client.delete(_uri));
    if (response.statusCode != 204) throw _error();
  }

  ActiveRoute _parse(http.Response response) {
    try {
      return ActiveRoute.fromJson(jsonDecode(utf8.decode(response.bodyBytes)));
    } on FormatException {
      throw _error();
    }
  }

  ActiveRouteException _error() =>
      ActiveRouteException(tr('El servidor no respon ara mateix.'));

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(_timeout);
    } on Exception {
      throw ActiveRouteException(
        tr('No s’ha pogut connectar amb el servidor.'),
      );
    }
  }
}
