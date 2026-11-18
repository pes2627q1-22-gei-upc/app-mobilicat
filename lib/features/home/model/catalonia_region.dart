import 'package:latlong2/latlong.dart';

/// Contorn simplificat de Catalunya per filtrar dades d'operadors que cobreixen
/// tot l'Estat (p. ex. el feed de Renfe Cercanías).
///
/// És una aproximació d'uns 40 punts: segueix la frontera amb França, Andorra,
/// l'Aragó i el País Valencià, i passa una mica mar endins perquè les línies
/// de costa (R1, R2S, R14...) no quedin tallades. No serveix per a límits
/// exactes, només per decidir si un vehicle circula per Catalunya.
abstract final class CataloniaRegion {
  static const List<LatLng> outline = [
    // Val d'Aran i Pirineu fins a Andorra.
    LatLng(42.86, 0.66),
    LatLng(42.86, 0.86),
    LatLng(42.72, 1),
    LatLng(42.72, 1.15),
    LatLng(42.66, 1.40),
    // Volta a Andorra, que queda fora.
    LatLng(42.43, 1.40),
    LatLng(42.42, 1.45),
    LatLng(42.42, 1.73),
    LatLng(42.48, 1.75),
    // Cerdanya, Ripollès i Alt Empordà.
    LatLng(42.46, 1.98),
    LatLng(42.43, 2.30),
    LatLng(42.37, 2.55),
    LatLng(42.47, 2.86),
    LatLng(42.44, 3.10),
    LatLng(42.45, 3.25),
    // Costa, una mica mar endins.
    LatLng(42.33, 3.40),
    LatLng(42.10, 3.30),
    LatLng(41.85, 3.25),
    LatLng(41.65, 2.90),
    LatLng(41.45, 2.40),
    LatLng(41.30, 2.20),
    LatLng(41.18, 1.75),
    LatLng(41.05, 1.30),
    LatLng(40.95, 1.05),
    LatLng(40.75, 0.98),
    LatLng(40.55, 0.80),
    LatLng(40.50, 0.60),
    // Frontera amb el País Valencià (riu Sénia).
    LatLng(40.52, 0.50),
    LatLng(40.62, 0.30),
    LatLng(40.78, 0.17),
    // Frontera amb l'Aragó.
    LatLng(41, 0.25),
    LatLng(41.20, 0.33),
    LatLng(41.45, 0.38),
    LatLng(41.75, 0.38),
    LatLng(41.95, 0.55),
    LatLng(42.20, 0.72),
    LatLng(42.40, 0.73),
    LatLng(42.62, 0.65),
    LatLng(42.72, 0.65),
  ];

  static const double _minLat = 40.50;
  static const double _maxLat = 42.86;
  static const double _minLon = 0.17;
  static const double _maxLon = 3.40;

  /// Si [point] és dins de Catalunya.
  static bool contains(LatLng point) {
    final lat = point.latitude;
    final lon = point.longitude;

    // Descart ràpid: la majoria de punts de fora queden lluny.
    if (lat < _minLat || lat > _maxLat || lon < _minLon || lon > _maxLon) {
      return false;
    }

    // Ray casting: un punt és dins si una semirecta des d'ell creua el
    // contorn un nombre senar de vegades.
    var inside = false;
    for (var i = 0, j = outline.length - 1; i < outline.length; j = i++) {
      final a = outline[i];
      final b = outline[j];
      final crosses =
          (a.latitude > lat) != (b.latitude > lat) &&
          lon <
              (b.longitude - a.longitude) *
                      (lat - a.latitude) /
                      (b.latitude - a.latitude) +
                  a.longitude;
      if (crosses) inside = !inside;
    }
    return inside;
  }
}
