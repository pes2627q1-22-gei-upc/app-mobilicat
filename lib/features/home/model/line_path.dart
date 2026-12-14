import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:latlong2/latlong.dart';

/// Traçat d'un sentit d'una línia: un `Feature` de
/// `GET /lines/{agencyId}/{routeId}/geometry`.
class LinePath {
  const LinePath({required this.points, this.directionId});

  factory LinePath.fromJson(Map<String, dynamic> json) {
    final properties = json['properties'];
    final directionId = properties is Map ? properties['directionId'] : null;
    final geometry = json['geometry'];
    final coordinates = geometry is Map ? geometry['coordinates'] : null;

    return LinePath(
      directionId: directionId is bool ? directionId : null,
      points: [
        if (coordinates is List)
          for (final position in coordinates)
            // GeoJSON utilitza l'ordre [longitud, latitud].
            if (position case [final num lon, final num lat, ...])
              LatLng(lat.toDouble(), lon.toDouble()),
      ],
    );
  }

  /// Sentit del GTFS. FGC i Rodalies no en donen: llavors és null.
  final bool? directionId;
  final List<LatLng> points;

  /// Traçat del sentit [index] de [directions], o null si no se'n sap cap.
  ///
  /// Es busca pel `directionId`. Si falta o es repeteix, per la posició:
  /// l'API torna els traçats en el mateix ordre que els sentits. Com que hi
  /// deixa fora els que no en tenen, la posició només val si n'hi ha tants
  /// com sentits.
  static List<LatLng>? ofDirection(
    int index, {
    required List<LineDirection> directions,
    required List<LinePath> paths,
  }) {
    final id = directions[index].directionId;
    final isUnique =
        id != null &&
        directions.where((other) => other.directionId == id).length == 1;
    final sameId = isUnique
        ? paths.where((path) => path.directionId == id).toList()
        : const <LinePath>[];

    final LinePath path;
    if (sameId.length == 1) {
      path = sameId.single;
    } else if (paths.length == directions.length) {
      path = paths[index];
    } else {
      return null;
    }
    return path.points.length < 2 ? null : path.points;
  }
}
