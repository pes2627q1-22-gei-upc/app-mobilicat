import 'dart:convert';

import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// On es desen els trajectes programats de cada compte (US #269).
///
/// El servei (`ScheduledTripsService`) només coneix aquesta interfície:
/// quan existeixin els endpoints `/users/me/scheduled-trips` (#271), n'hi
/// haurà prou amb escriure un `ApiScheduledTripsStore` i fer-lo servir al
/// servei de l'app en lloc del local.
abstract interface class ScheduledTripsStore {
  /// Els trajectes de l'usuari. Si les dades no es poden llegir, una llista
  /// buida; si l'emmagatzematge falla, llença una excepció.
  Future<List<ScheduledTrip>> load(String userId);

  /// Substitueix tots els trajectes de l'usuari per [trips].
  Future<void> save(String userId, List<ScheduledTrip> trips);
}

/// Desa els trajectes al dispositiu (SharedPreferences), una llista per
/// compte, mentre el backend no en guarda.
///
/// El JSON és el mateix que es proposa per al backend (vegeu
/// `ScheduledTrip`), de manera que les dades es podran pujar tal com són.
class LocalScheduledTripsStore implements ScheduledTripsStore {
  const LocalScheduledTripsStore();

  /// Cada compte té la seva llista: `routes.scheduled_trips.v1.<userId>`.
  static String keyFor(String userId) => 'routes.scheduled_trips.v1.$userId';

  @override
  Future<List<ScheduledTrip>> load(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(keyFor(userId));
    if (raw == null) return [];
    try {
      return ScheduledTrip.listFromJson(jsonDecode(raw));
    } on FormatException {
      // Dades malmeses: s'ignoren (la propera vegada que es desi, es
      // sobreescriuen).
      return [];
    }
  }

  @override
  Future<void> save(String userId, List<ScheduledTrip> trips) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      keyFor(userId),
      jsonEncode([for (final trip in trips) trip.toJson()]),
    );
  }
}
