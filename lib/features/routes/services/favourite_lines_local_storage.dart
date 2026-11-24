import 'dart:convert';

import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Línies desades al dispositiu, una llista JSON per compte a
/// SharedPreferences.
class FavouriteLinesLocalStorage {
  const FavouriteLinesLocalStorage();

  /// Cada compte té la seva llista: `routes.favourite_lines.v1.<userId>`.
  static String keyFor(String userId) => 'routes.favourite_lines.v1.$userId';

  /// Llegeix les línies desades. Salta les entrades malformades, però si no
  /// es pot llegir res (error d'E/S o contingut il·legible) llança l'error,
  /// perquè no es confongui amb «no hi ha cap línia desada».
  Future<List<FavouriteLine>> load(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.get(keyFor(userId));
    if (raw == null) return [];
    if (raw is! String) {
      throw const FormatException('Línies desades amb un format inesperat.');
    }

    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      throw const FormatException('Línies desades amb un format inesperat.');
    }

    final lines = <FavouriteLine>[];
    final seen = <String>{};
    for (final item in decoded) {
      if (item is! Map) continue;
      try {
        final line = FavouriteLine.fromJson(Map<String, dynamic>.from(item));
        if (seen.add(line.key)) lines.add(line);
      } on FormatException catch (error) {
        debugPrint('Línia desada ignorada: $error');
      }
    }
    return lines;
  }

  /// Desa la llista sencera. Si l'escriptura falla, llança l'error.
  Future<void> save(String userId, List<FavouriteLine> lines) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString(
      keyFor(userId),
      jsonEncode([for (final line in lines) line.toJson()]),
    );
    if (!saved) {
      throw StateError('No s’han pogut escriure les línies desades.');
    }
  }
}
