import 'dart:convert';

import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// On es guarden les preferències de ruta per defecte de l'usuari.
abstract interface class RoutePreferencesStore {
  /// Preferències que no ha canviat aquesta pantalla (p. ex. les del compte
  /// en iniciar sessió): qui les mostri les ha d'actualitzar.
  Stream<RoutePreferences> get changes;

  Future<RoutePreferences> load();
  Future<void> save(RoutePreferences preferences);
}

/// Desa les preferències al dispositiu amb `shared_preferences`.
///
/// És la còpia que es llegeix sempre. AccountRoutePreferencesStore la manté
/// igual que la del compte quan hi ha sessió (Taiga #301).
class LocalRoutePreferencesStore implements RoutePreferencesStore {
  const LocalRoutePreferencesStore();

  static const String storageKey = 'planner.route_preferences';

  @override
  Stream<RoutePreferences> get changes => const Stream.empty();

  @override
  Future<RoutePreferences> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = prefs.getString(storageKey);
      if (text == null) return RoutePreferences.defaults;
      return RoutePreferences.fromJson(jsonDecode(text));
    } on Object catch (error) {
      // Dades malmeses o emmagatzematge no disponible: les per defecte.
      debugPrint('No s’han pogut llegir les preferències de ruta: $error');
      return RoutePreferences.defaults;
    }
  }

  @override
  Future<void> save(RoutePreferences preferences) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonEncode(preferences.toJson()));
    } on Object catch (error) {
      debugPrint('No s’han pogut desar les preferències de ruta: $error');
    }
  }
}
