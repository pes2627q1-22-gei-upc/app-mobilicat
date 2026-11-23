import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Servei per gestionar els llocs freqüents amb l'API i cache local.
class FrequentPlacesService {
  FrequentPlacesService._();
  static final FrequentPlacesService instance = FrequentPlacesService._();

  static const String _storageKey = 'home.frequent_places.v1';
  static const String _endpointPath = '/me/frequent-places';

  List<FrequentPlace>? _cache;
  String? _accessToken;

  void setAccessToken(String? token) {
    _accessToken = token;
  }

  Uri _buildUri([String? placeId]) {
    final String rawBase = Env.apiBaseUrl;
    final String base = rawBase.endsWith('/')
        ? rawBase.substring(0, rawBase.length - 1)
        : rawBase;
    final String path = placeId == null
        ? _endpointPath
        : '$_endpointPath/$placeId';
    return Uri.parse('$base$path');
  }

  Map<String, String> _headers() {
    return <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (_accessToken != null && _accessToken!.isNotEmpty)
        'Authorization': 'Bearer $_accessToken',
    };
  }

  /// GET /me/frequent-places
  Future<List<FrequentPlace>> getPlaces({bool forceRefresh = false}) async {
    if (_cache != null && !forceRefresh) {
      return List<FrequentPlace>.unmodifiable(_cache!);
    }

    try {
      final http.Response response = await http.get(
        _buildUri(),
        headers: _headers(),
      );
      if (response.statusCode == 200) {
        final Object? decoded = jsonDecode(response.body);
        if (decoded is List) {
          _cache = decoded.whereType > ().map(_fromApiJson).toList();
          await _persist();
          return List<FrequentPlace>.unmodifiable(_cache!);
        }
      } else {
        debugPrint(
          'GET $_endpointPath ha retornat ${response.statusCode}: ${response.body}',
        );
      }
    } on Object catch (error) {
      debugPrint('Error a GET $_endpointPath: $error');
    }

    return _loadFromPrefs();
  }

  /// POST /me/frequent-places
  Future<FrequentPlace> createPlace(FrequentPlace place) async {
    try {
      final http.Response response = await http.post(
        _buildUri(),
        headers: _headers(),
        body: jsonEncode(_toApiPayload(place)),
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        final Object? decoded = jsonDecode(response.body);
        final FrequentPlace created = decoded is Map<String, dynamic>
            ? _fromApiJson(decoded, fallback: place)
            : place;
        await savePlace(created);
        return created;
      }

      debugPrint(
        'POST $_endpointPath ha retornat ${response.statusCode}: ${response.body}',
      );
    } on Object catch (error) {
      debugPrint('Error a POST $_endpointPath: $error');
    }

    // Si falla la xarxa o l'API encara no està desplegada, dessem en local.
    await savePlace(place);
    return place;
  }

  /// PATCH /me/frequent-places/{placeId}
  Future<FrequentPlace> updatePlace(FrequentPlace place) async {
    try {
      final http.Response response = await http.patch(
        _buildUri(place.id),
        headers: _headers(),
        body: jsonEncode(_toApiPayload(place)),
      );

      if (response.statusCode == 200) {
        final Object? decoded = jsonDecode(response.body);
        final FrequentPlace updated = decoded is Map<String, dynamic>
            ? _fromApiJson(decoded, fallback: place)
            : place;
        await savePlace(updated);
        return updated;
      }

      debugPrint(
        'PATCH $_endpointPath/${place.id} ha retornat ${response.statusCode}: ${response.body}',
      );
    } on Object catch (error) {
      debugPrint('Error a PATCH $_endpointPath/${place.id}: $error');
    }

    await savePlace(place);
    return place;
  }

  /// DELETE /me/frequent-places/{placeId}
  Future<void> deletePlace(String id) async {
    try {
      final http.Response response = await http.delete(
        _buildUri(id),
        headers: _headers(),
      );
      if (response.statusCode != 204 &&
          response.statusCode != 200 &&
          response.statusCode != 404) {
        debugPrint(
          'DELETE $_endpointPath/$id ha retornat ${response.statusCode}',
        );
      }
    } on Object catch (error) {
      debugPrint('Error a DELETE $_endpointPath/$id: $error');
    }

    final List<FrequentPlace> updatedPlaces = (await getPlaces())
        .where((FrequentPlace item) => item.id != id)
        .toList();
    _cache = updatedPlaces;
    await _persist();
  }

  Future<void> savePlace(FrequentPlace place) async {
    final List<FrequentPlace> places = (await getPlaces()).toList();
    final int index = places.indexWhere(
      (FrequentPlace item) => item.id == place.id,
    );
    if (index < 0) {
      places.add(place);
    } else {
      places[index] = place;
    }
    _cache = places;
    await _persist();
  }

  Map<String, dynamic> _toApiPayload(FrequentPlace place) {
    return <String, dynamic>{
      'label': place.label,
      'type': place.type.name,
      if (place.address != null) 'address': place.address,
      'geom': <String, dynamic>{
        'type': 'Point',
        'coordinates': <double>[
          place.location.longitude,
          place.location.latitude,
        ],
      },
    };
  }

  FrequentPlace _fromApiJson(
    Map<String, dynamic> json, {
    FrequentPlace? fallback,
  }) {
    double lat = fallback?.location.latitude ?? 41.3851;
    double lon = fallback?.location.longitude ?? 2.1734;

    final Object? geom = json['geom'];
    if (geom is Map<String, dynamic>) {
      final Object? coords = geom['coordinates'];
      if (coords is List && coords.length >= 2) {
        final Object? rawLon = coords[0];
        final Object? rawLat = coords[1];
        if (rawLon is num && rawLat is num) {
          lon = rawLon.toDouble();
          lat = rawLat.toDouble();
        }
      }
    }

    final FrequentPlaceType parsedType = FrequentPlaceType.values.firstWhere(
      (FrequentPlaceType t) => t.name == json['type'],
      orElse: () => fallback?.type ?? FrequentPlaceType.custom,
    );

    final String id =
        (json['id'] as String?) ??
        (json['placeId'] as String?) ??
        fallback?.id ??
        'place_${DateTime.now().microsecondsSinceEpoch}';

    final String label = (json['label'] as String?)?.trim().isNotEmpty == true
        ? (json['label'] as String).trim()
        : (fallback?.label ?? parsedType.labelCa);

    final String? address =
        (json['address'] as String?)?.trim().isNotEmpty == true
        ? (json['address'] as String).trim()
        : fallback?.address;

    return FrequentPlace(
      id: id,
      label: label,
      type: parsedType,
      location: LatLng(lat, lon),
      address: address,
    );
  }

  Future<List<FrequentPlace>> _loadFromPrefs() async {
    if (_cache != null) return List<FrequentPlace>.unmodifiable(_cache!);
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_storageKey);
      if (raw == null) {
        _cache = <FrequentPlace>[];
      } else {
        final Object? decoded = jsonDecode(raw);
        _cache = decoded is List
            ? decoded
                  .map((Object? item) {
                    try {
                      return FrequentPlace.fromJson(item);
                    } on Object catch (_) {
                      return null;
                    }
                  })
                  .whereType<FrequentPlace>()
                  .toList()
            : <FrequentPlace>[];
      }
    } on Object catch (error) {
      debugPrint('No s’han pogut carregar els llocs freqüents locals: $error');
      _cache ??= <FrequentPlace>[];
    }
    return List<FrequentPlace>.unmodifiable(_cache!);
  }

  Future<void> _persist() async {
    if (_cache == null) return;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode(
          _cache!.map((FrequentPlace place) => place.toJson()).toList(),
        ),
      );
    } on Object catch (error) {
      debugPrint('No s’han pogut desar els llocs freqüents locals: $error');
      rethrow;
    }
  }
}
