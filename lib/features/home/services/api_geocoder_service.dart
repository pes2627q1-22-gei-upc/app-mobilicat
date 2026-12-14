import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/services/geocoder_service.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// El backend ha respost la cerca amb un error.
class ApiGeocoderException implements Exception {
  const ApiGeocoderException(this.statusCode);

  final int statusCode;

  @override
  String toString() => 'Error HTTP $statusCode del geocodificador de l’API';
}

/// Cerca de llocs del nostre backend: `GET /geocoding/autocomplete` (TG-344).
///
/// Ordena millor que l'ICGC: amb un punt de referència, de dues
/// coincidències iguals surt primer la més propera. Cal haver iniciat sessió.
class ApiGeocoderService implements GeocoderService {
  ApiGeocoderService({
    http.Client? client,
    SessionService? session,
    this.timeout = defaultTimeout,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null {
    _authClient = AuthenticatedClient(
      session ?? SessionService.instance,
      inner: _client,
    );
  }

  final http.Client _client;
  final bool _ownsClient;
  late final AuthenticatedClient _authClient;

  static const String path = '/geocoding/autocomplete';

  /// Llargada del text que accepta el backend (si no, respon 400).
  static const int minTextLength = 3;
  static const int maxTextLength = 100;

  /// Resultats que es demanen (el backend n'accepta fins a 10).
  static const int maxResults = 8;

  /// Espera curta: si el backend no respon, encara cal preguntar a l'ICGC.
  static const Duration defaultTimeout = Duration(milliseconds: 2500);

  final Duration timeout;

  // Zona de servei del backend: un punt de fora fa que respongui 400.
  static const double _minLat = 40.3;
  static const double _maxLat = 43.1;
  static const double _minLon = -0.05;
  static const double _maxLon = 3.55;

  // El backend també treu els caràcters de control i els espais repetits
  // abans de comptar la llargada.
  static final RegExp _blanks = RegExp(r'[\x00-\x1F\x7F-\x9F\s]+');

  static String _clean(String text) => text.replaceAll(_blanks, ' ').trim();

  /// Si el backend accepta aquest text.
  static bool acceptsText(String text) {
    final length = _clean(text).length;
    return length >= minTextLength && length <= maxTextLength;
  }

  static bool isInServiceArea(LatLng point) =>
      point.latitude >= _minLat &&
      point.latitude <= _maxLat &&
      point.longitude >= _minLon &&
      point.longitude <= _maxLon;

  Uri _uri(String text, LatLng? near) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path').replace(
      queryParameters: {
        'q': _clean(text),
        if (near != null && isInServiceArea(near)) ...{
          'lat': near.latitude.toStringAsFixed(5),
          'lon': near.longitude.toStringAsFixed(5),
        },
        'limit': '$maxResults',
      },
    );
  }

  @override
  Future<PlaceSearchResult> autocomplete(String text, {LatLng? near}) async {
    final response = await _authClient
        .get(_uri(text, near), headers: const {'Accept': 'application/json'})
        .timeout(timeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiGeocoderException(response.statusCode);
    }
    return parseResponse(jsonDecode(utf8.decode(response.bodyBytes)));
  }

  /// Transforma la resposta en llocs del planificador.
  ///
  /// Els resultats sense text o sense coordenades es descarten. Si la
  /// resposta no té el format esperat, llança una [FormatException].
  static PlaceSearchResult parseResponse(Object? body) {
    if (body is! Map || body['results'] is! List) {
      throw const FormatException('Resposta del geocodificador no vàlida');
    }

    final places = <PlannerPlace>[];
    for (final result in body['results'] as List) {
      final place = result is Map ? _parseResult(result) : null;
      if (place != null && !places.any(place.isSamePlace)) places.add(place);
    }

    final attribution = body['attribution'];
    return PlaceSearchResult(
      places,
      attribution: attribution is String && attribution.isNotEmpty
          ? attribution
          : null,
    );
  }

  static PlannerPlace? _parseResult(Map<dynamic, dynamic> result) {
    final geom = result['geom'];
    final coordinates = geom is Map ? geom['coordinates'] : null;
    if (coordinates is! List || coordinates.length < 2) return null;
    final lon = coordinates[0];
    final lat = coordinates[1];
    if (lon is! num || lat is! num) return null;

    // El text complet ("Carrer Major 10, Girona") distingeix els llocs amb
    // el mateix nom, també a l'historial i als llocs freqüents.
    final label = _text(result['label']) ?? _text(result['name']);
    if (label == null) return null;

    final municipality = _text(result['municipality']);
    final description = [
      ?_typeLabel(result['type']),
      if (municipality != null && !label.contains(municipality)) municipality,
    ].join(' · ');

    final distance = result['distance'];
    return PlannerPlace.address(
      label: label,
      point: LatLng(lat.toDouble(), lon.toDouble()),
      description: description.isEmpty ? null : description,
      distanceMeters: distance is num ? distance.toDouble() : null,
    );
  }

  static String? _text(Object? value) {
    final text = value is String ? value.trim() : '';
    return text.isEmpty ? null : text;
  }

  static String? _typeLabel(Object? type) => switch (type) {
    'ADDRESS' || 'STREET' => tr('Adreça'),
    'LOCALITY' => tr('Població o barri'),
    'PLACE' => tr('Lloc'),
    'ROAD_KM' => tr('Punt quilomètric'),
    _ => null,
  };

  @override
  void dispose() {
    _authClient.close();
    if (_ownsClient) _client.close();
  }
}
