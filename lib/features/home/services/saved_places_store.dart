import 'dart:convert';

import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Historial de cerques i llocs preferits del planificador.
///
/// Mentre no hi hagi comptes d'usuari es guarden al dispositiu. Quan existeixi
/// l'API de llocs guardats (Taiga #184) n'hi haurà una implementació remota.
abstract interface class SavedPlacesStore {
  Future<List<PlannerPlace>> loadRecents();
  Future<void> saveRecents(List<PlannerPlace> places);

  Future<Map<FavouriteSlot, PlannerPlace>> loadFavourites();
  Future<void> saveFavourites(Map<FavouriteSlot, PlannerPlace> favourites);
}

/// Desa els llocs al dispositiu amb `shared_preferences`.
class LocalSavedPlacesStore implements SavedPlacesStore {
  const LocalSavedPlacesStore();

  static const String recentsKey = 'planner.recent_places';
  static const String favouritesKey = 'planner.favourite_places';

  @override
  Future<List<PlannerPlace>> loadRecents() async {
    final raw = await _read(recentsKey);
    if (raw is! List) return [];
    return raw.map(PlannerPlace.fromJson).nonNulls.toList();
  }

  @override
  Future<void> saveRecents(List<PlannerPlace> places) {
    return _write(recentsKey, [for (final place in places) place.toJson()]);
  }

  @override
  Future<Map<FavouriteSlot, PlannerPlace>> loadFavourites() async {
    final raw = await _read(favouritesKey);
    if (raw is! Map) return {};

    final slots = FavouriteSlot.values.asNameMap();
    return {
      for (final MapEntry(:key, :value) in raw.entries)
        ?slots[key]: ?PlannerPlace.fromJson(value),
    };
  }

  @override
  Future<void> saveFavourites(Map<FavouriteSlot, PlannerPlace> favourites) {
    return _write(favouritesKey, {
      for (final MapEntry(:key, :value) in favourites.entries)
        key.name: value.toJson(),
    });
  }

  Future<Object?> _read(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = prefs.getString(key);
      return text == null ? null : jsonDecode(text);
    } on Object catch (error) {
      // Dades malmeses o emmagatzematge no disponible: comencem de zero.
      debugPrint('No s’han pogut llegir els llocs desats ($key): $error');
      return null;
    }
  }

  Future<void> _write(String key, Object value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(value));
    } on Object catch (error) {
      debugPrint('No s’han pogut desar els llocs ($key): $error');
    }
  }
}
