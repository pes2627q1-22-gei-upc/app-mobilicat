import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Llocs que coincideixen amb un text i d'on surten les dades.
@immutable
class PlaceSearchResult {
  const PlaceSearchResult(this.places, {this.attribution});

  static const PlaceSearchResult empty = PlaceSearchResult([]);

  final List<PlannerPlace> places;

  /// Font de les dades: s'ha de mostrar sota els resultats.
  final String? attribution;
}

/// Converteix el text que escriu l'usuari en llocs reals amb coordenades.
abstract interface class GeocoderService {
  /// Suggeriments per a un text parcial (cerca predictiva).
  ///
  /// Amb [near], els llocs propers a aquest punt surten primer si el
  /// geocodificador ho permet.
  Future<PlaceSearchResult> autocomplete(String text, {LatLng? near});

  void dispose();
}

/// Geocodificador de l'Institut Cartogràfic i Geològic de Catalunya.
///
/// Fa servir l'endpoint `autocompletar`, que retorna un GeoJSON amb adreces,
/// carrers, barris, municipis i topònims de Catalunya.
/// Documentació: <http://www.icgc.cat/ca/Eines-i-visors/Eines/Geocodificador-ICGC>.
class IcgcGeocoderService implements GeocoderService {
  IcgcGeocoderService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _ownsClient = client == null,
      _baseUrl = _trimSlash(baseUrl ?? Env.icgcGeocoderUrl);

  final http.Client _client;
  final bool _ownsClient;
  final String _baseUrl;

  /// L'API ignora el paràmetre `size`: retallem els resultats aquí.
  static const int maxResults = 8;

  static const Duration timeout = Duration(seconds: 8);

  static const String attribution =
      '© Institut Cartogràfic i Geològic de Catalunya (ICGC)';

  // L'ICGC afegeix aquest sufix a les adreces sense número concret.
  static final RegExp _labelNoise = RegExp(r'\s*-\s*\[[^\]]*\]\s*$');

  static String _trimSlash(String url) =>
      url.endsWith('/') ? url.substring(0, url.length - 1) : url;

  /// No té en compte [near]: l'ordre és el de l'ICGC.
  @override
  Future<PlaceSearchResult> autocomplete(String text, {LatLng? near}) async {
    final query = text.trim();
    if (query.isEmpty) return PlaceSearchResult.empty;

    final uri = Uri.parse('$_baseUrl/autocompletar')
        .replace(queryParameters: {'text': query});

    final response = await _client
        .get(uri, headers: const {'Accept': 'application/json'})
        .timeout(timeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Error HTTP ${response.statusCode} del geocodificador ICGC',
      );
    }

    // Llegim els bytes com a UTF-8: els noms porten accents.
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    return PlaceSearchResult(parseFeatures(body), attribution: attribution);
  }

  /// Transforma la resposta GeoJSON en llocs del planificador.
  ///
  /// Les entrades sense coordenades o sense nom es descarten, i també les
  /// repetides (mateix nom al mateix punt).
  static List<PlannerPlace> parseFeatures(Object? body) {
    if (body is! Map || body['features'] is! List) return const [];

    final places = <PlannerPlace>[];
    final seen = <String>{};

    for (final feature in body['features'] as List) {
      if (places.length >= maxResults) break;
      if (feature is! Map) continue;

      final place = _parseFeature(feature);
      if (place == null) continue;

      final key = '${place.label}|${place.point}';
      if (seen.add(key)) places.add(place);
    }

    return places;
  }

  static PlannerPlace? _parseFeature(Map<dynamic, dynamic> feature) {
    final geometry = feature['geometry'];
    final properties = feature['properties'];
    if (geometry is! Map || properties is! Map) return null;

    final coordinates = geometry['coordinates'];
    if (coordinates is! List || coordinates.length < 2) return null;
    final lon = coordinates[0];
    final lat = coordinates[1];
    if (lon is! num || lat is! num) return null;

    final rawLabel = (properties['etiqueta'] ?? properties['nom'])?.toString();
    final label = rawLabel?.replaceFirst(_labelNoise, '').trim() ?? '';
    if (label.isEmpty) return null;

    return PlannerPlace.address(
      label: label,
      point: LatLng(lat.toDouble(), lon.toDouble()),
      description: _description(properties),
    );
  }

  /// "Carrer · Barcelonès", "Barri · Bages", "Municipi · Selva"...
  static String? _description(Map<dynamic, dynamic> properties) {
    final addendum = properties['addendum'];
    final String? type;
    if (properties['layer'] == 'address') {
      type = tr('Adreça');
    } else if (addendum is Map && addendum['tipus'] is String) {
      type = addendum['tipus'] as String;
    } else {
      type = null;
    }

    final comarca = properties['comarca'];
    final parts = [
      if (type != null && type.isNotEmpty) type,
      if (comarca is String && comarca.isNotEmpty) comarca,
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  @override
  void dispose() {
    if (_ownsClient) _client.close();
  }
}
