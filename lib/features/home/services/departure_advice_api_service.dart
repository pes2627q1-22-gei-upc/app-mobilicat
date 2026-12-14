import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/features/home/model/departure_advice.dart';
import 'package:app_mobilicat/features/routes/services/itineraries_api_service.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// "A quina hora he de sortir?" (Taiga #28): `GET /departure-advice`, que
/// calcula el backend (#139, #140). És públic: no cal iniciar sessió.
class DepartureAdviceApiService {
  DepartureAdviceApiService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  static const String path = '/departure-advice';

  /// Màxim de sortides que accepta el backend. Es demanen totes perquè la
  /// targeta passi a la següent quan se'n perd una.
  static const int maxDepartures = 5;

  /// Calcular rutes pot trigar uns segons.
  static const Duration _timeout = Duration(seconds: 45);

  Uri _uri(Map<String, String> query) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path').replace(queryParameters: query);
  }

  /// Les pròximes sortides d'[origin] a [destination]. Llista buida si no hi
  /// ha transport públic. Llança [ItinerariesException] si falla: el càlcul
  /// el fa el mateix servei de rutes.
  Future<List<DepartureAdvice>> fetch({
    required LatLng origin,
    required LatLng destination,
  }) async {
    final http.Response response;
    try {
      response = await _client
          .get(
            _uri({
              'from': '${origin.latitude},${origin.longitude}',
              'to': '${destination.latitude},${destination.longitude}',
              'limit': '$maxDepartures',
            }),
            headers: const {'Accept': 'application/json'},
          )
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

    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final departures = body is Map ? body['departures'] : null;
    if (departures is! List) {
      throw const FormatException('Resposta sense la llista de sortides.');
    }
    return [
      for (final departure in departures) ?DepartureAdvice.tryParse(departure),
    ];
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
