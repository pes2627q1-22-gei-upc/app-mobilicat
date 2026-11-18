import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/itinerary_json.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Per què no s'han pogut obtenir els itineraris.
enum ItinerariesErrorKind {
  /// El backend encara no té l'endpoint (404 o 501).
  notAvailable,

  /// Paràmetres invàlids, p. ex. un punt fora de Catalunya (400).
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
        return 'Les rutes en transport públic encara no estan disponibles.';
      case ItinerariesErrorKind.invalidRequest:
        return 'L’origen o el destí són fora de Catalunya.';
      case ItinerariesErrorKind.serviceUnavailable:
        return 'El servei de rutes no respon ara mateix. Torna-ho a provar.';
      case ItinerariesErrorKind.connection:
        return 'No s’ha pogut connectar amb el servidor.';
    }
  }

  @override
  String toString() => message;
}

/// Planificació d'itineraris en transport públic: `GET /itineraries`
/// (Taiga #154), que el backend calcula amb OpenTripPlanner.
class ItinerariesApiService {
  ItinerariesApiService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  /// Ruta de l'endpoint, acordada amb el backend a #154.
  static const String path = '/itineraries';

  static const Duration _timeout = Duration(seconds: 30);

  Uri _uri(Map<String, String> query) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path').replace(queryParameters: query);
  }

  /// Itineraris d'[origin] a [destination], del més ràpid al més lent tal
  /// com els ordeni el backend. Llista buida si no hi ha cap ruta.
  ///
  /// [at] és l'hora de sortida (o d'arribada si [arriveBy]); si és null, el
  /// backend fa servir l'hora actual.
  Future<List<Itinerary>> fetchItineraries({
    required LatLng origin,
    required LatLng destination,
    DateTime? at,
    bool arriveBy = false,
  }) async {
    final query = <String, String>{
      'fromLat': origin.latitude.toString(),
      'fromLon': origin.longitude.toString(),
      'toLat': destination.latitude.toString(),
      'toLon': destination.longitude.toString(),
      'arriveBy': arriveBy.toString(),
      'modes': 'TRANSIT,WALK',
    };
    if (at != null) {
      final local = at.toLocal();
      String two(int value) => value.toString().padLeft(2, '0');
      query['date'] = '${local.year}-${two(local.month)}-${two(local.day)}';
      query['time'] = '${two(local.hour)}:${two(local.minute)}';
    }

    final http.Response response;
    try {
      response = await _client
          .get(_uri(query), headers: const {'Accept': 'application/json'})
          .timeout(_timeout);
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
    return parseItineraries(body);
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
