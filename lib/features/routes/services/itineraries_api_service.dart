import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/itinerary_json.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Per què no s'han pogut obtenir els itineraris.
enum ItinerariesErrorKind {
  /// El backend encara no té l'endpoint (404 o 501).
  notAvailable,

  /// El backend no accepta la petició (400), p. ex. un punt mal format.
  invalidRequest,

  /// OTP no respon (503) o un altre error del servidor.
  serviceUnavailable,

  /// Sense connexió o el servidor no respon a temps.
  connection,
}

class ItinerariesException implements Exception {
  const ItinerariesException(this.kind);

  final ItinerariesErrorKind kind;

  /// Missatge per a l'usuari.
  String get message {
    switch (kind) {
      case ItinerariesErrorKind.notAvailable:
        return tr('Les rutes en transport públic encara no estan disponibles.');
      case ItinerariesErrorKind.invalidRequest:
        return tr('No s’ha pogut calcular la ruta entre aquests punts.');
      case ItinerariesErrorKind.serviceUnavailable:
        return tr(
          'El servei de rutes no respon ara mateix. Torna-ho a provar.',
        );
      case ItinerariesErrorKind.connection:
        return tr('No s’ha pogut connectar amb el servidor.');
    }
  }

  @override
  String toString() => message;
}

/// Planificació d'itineraris en transport públic: `GET /routes` (Taiga
/// #154), que el backend calcula amb OpenTripPlanner.
class ItinerariesApiService {
  ItinerariesApiService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  /// Endpoint de planificació del backend (#154).
  static const String path = '/routes';

  /// Màxim d'itineraris que accepta el backend.
  static const int maxRoutes = 5;

  /// Calcular rutes pot trigar uns segons.
  static const Duration defaultTimeout = Duration(seconds: 45);

  Uri _uri(Map<String, String> query) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path').replace(queryParameters: query);
  }

  /// Itineraris d'[origin] a [destination], el millor primer (ordre del
  /// backend): a peu, en transport públic i, si les [preferences] ho diuen,
  /// en bicicleta pròpia o compartida, sola o combinada amb el transport
  /// públic. Llista buida si no hi ha cap ruta.
  ///
  /// [at] és l'hora de sortida (o d'arribada si [arriveBy]); si és null, el
  /// backend fa servir l'hora actual.
  ///
  /// Amb [targetArrival], cada ruta porta si s'arriba a aquella hora (US
  /// #29). No canvia les rutes que es busquen.
  ///
  /// [modes] substitueix el valor de `modes` (p. ex. `WALK` o `BIKE` per a la
  /// ruta pels carrers): llavors de les preferències només s'envia
  /// l'accessibilitat, no els mitjans de transport públic ni la prioritat.
  /// [timeout] canvia el temps d'espera.
  ///
  /// [preferences] afegeix els paràmetres de preferència de ruta (#299); el
  /// backend ignora els que encara no entén.
  Future<List<Itinerary>> fetchItineraries({
    required LatLng origin,
    required LatLng destination,
    DateTime? at,
    bool arriveBy = false,
    RoutePreferences preferences = RoutePreferences.defaults,
    DateTime? targetArrival,
    String? modes,
    Duration? timeout,
  }) async {
    final query = <String, String>{
      // `lat,lon` (al revés que el GeoJSON de la resposta).
      'from': '${origin.latitude},${origin.longitude}',
      'to': '${destination.latitude},${destination.longitude}',
      // A peu i transport públic, i les bicicletes triades (US #21).
      'modes': modes ?? preferences.apiModes,
      'timePreference': arriveBy ? 'ARRIVE_BY' : 'DEPART_AT',
      'limit': '$maxRoutes',
      // ISO 8601 amb zona horària: el backend la necessita.
      if (at != null) 'time': at.toUtc().toIso8601String(),
      if (targetArrival != null)
        'targetArrival': targetArrival.toUtc().toIso8601String(),
      if (modes == null)
        ...preferences.toQueryParameters()
      else if (preferences.wheelchairAccessible)
        'wheelchair': 'true',
    };

    final http.Response response;
    try {
      response = await _client
          .get(_uri(query), headers: const {'Accept': 'application/json'})
          .timeout(timeout ?? defaultTimeout);
    } on TimeoutException {
      throw const ItinerariesException(ItinerariesErrorKind.connection);
    } on http.ClientException {
      throw const ItinerariesException(ItinerariesErrorKind.connection);
    }

    final status = response.statusCode;
    if (status == 404 || status == 501) {
      throw const ItinerariesException(ItinerariesErrorKind.notAvailable);
    }
    if (status == 400) {
      throw const ItinerariesException(ItinerariesErrorKind.invalidRequest);
    }
    if (status < 200 || status >= 300) {
      throw const ItinerariesException(ItinerariesErrorKind.serviceUnavailable);
    }

    final body = response.bodyBytes.isEmpty
        ? null
        : jsonDecode(utf8.decode(response.bodyBytes));
    return parseRoutes(body);
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
