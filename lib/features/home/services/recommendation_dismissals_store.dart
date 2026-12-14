import 'package:shared_preferences/shared_preferences.dart';

/// Recomanacions que l'usuari ha descartat («Ara no») o que ja ha programat
/// (US #30 / #336), per compte, al dispositiu.
///
/// Es desa l'id de la recomanació: una recomanació descartada no torna a
/// aparèixer fins que el backend en doni una amb un altre id. Només es
/// guarden els últims [maxIds], perquè la llista no creixi sense límit.
///
/// Descartar només és local: quan existeixi el backend (#331–#333) es podria
/// avisar amb un `POST /users/me/recommendations/{id}/dismiss`, però ara
/// l'endpoint no hi és i no es crida res.
class RecommendationDismissalsStore {
  const RecommendationDismissalsStore();

  /// Quants ids es recorden com a màxim.
  static const int maxIds = 50;

  /// Cada compte té la seva llista: `home.dismissed_recommendations.v1.<id>`.
  static String keyFor(String userId) =>
      'home.dismissed_recommendations.v1.$userId';

  /// Ids descartats, de més antic a més recent.
  Future<List<String>> load(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(keyFor(userId)) ?? const [];
  }

  /// Afegeix [id] com a descartat i retorna la llista resultant, retallada
  /// als últims [maxIds].
  Future<List<String>> add(String userId, String id) async {
    final ids = [
      for (final existing in await load(userId))
        if (existing != id) existing,
      id,
    ];
    final kept = ids.length > maxIds ? ids.sublist(ids.length - maxIds) : ids;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(keyFor(userId), kept);
    return kept;
  }
}
