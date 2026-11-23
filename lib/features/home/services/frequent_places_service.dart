import 'dart:convert';

import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Emmagatzematge local dels llocs freqüents.
class FrequentPlacesService {
  FrequentPlacesService._();
  static final FrequentPlacesService instance = FrequentPlacesService._();
  static const String _storageKey = 'home.frequent_places.v1';

  List<FrequentPlace>? _cache;

  Future<List<FrequentPlace>> getPlaces() async {
    if (_cache != null) return List.unmodifiable(_cache!);
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null) {
        // Primera execució: no inventem coordenades; comencem sense llocs.
        _cache = <FrequentPlace>[];
      } else {
        final decoded = jsonDecode(raw);
        _cache = decoded is List
            ? decoded
                  .map((item) {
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
      debugPrint('No s’han pogut carregar els llocs freqüents: $error');
      _cache ??= <FrequentPlace>[];
    }
    return List.unmodifiable(_cache!);
  }

  Future<void> savePlace(FrequentPlace place) async {
    final places = (await getPlaces()).toList();
    final index = places.indexWhere((item) => item.id == place.id);
    if (index < 0) {
      places.add(place);
    } else {
      places[index] = place;
    }
    _cache = places;
    await _persist();
  }

  Future<void> deletePlace(String id) async {
    final places = (await getPlaces()).where((item) => item.id != id).toList();
    _cache = places;
    await _persist();
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode(_cache!.map((place) => place.toJson()).toList()),
      );
    } on Object catch (error) {
      debugPrint('No s’han pogut desar els llocs freqüents: $error');
      rethrow;
    }
  }
}
