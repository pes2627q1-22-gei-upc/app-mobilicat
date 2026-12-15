import 'package:app_mobilicat/features/home/model/stop_kind.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:latlong2/latlong.dart';

/// Distància màxima entre dos andens de la mateixa estació. Els del TRAM són
/// a 26 m com a molt, i els d'FGC, al mateix punt.
const double maxPlatformDistanceMeters = 50;

/// Ajunta els andens de cada estació en una sola parada, que guarda els
/// identificadors dels altres a [Stop.platformIds].
///
/// El TRAM i FGC publiquen una parada per andà (vegeu
/// [StopKind.hasPlatforms]): són la mateixa estació si tenen el mateix
/// operador i nom i són a prop. La resta de parades no canvien.
List<Stop> groupPlatforms(
  Iterable<Stop> stops,
  StopKind Function(Stop stop) kindOf,
) {
  final groups = <List<Stop>>[];
  final stationsByName = <(String?, String), List<List<Stop>>>{};

  for (final stop in stops) {
    if (!kindOf(stop).hasPlatforms) {
      groups.add([stop]);
      continue;
    }
    final sameName = stationsByName.putIfAbsent((
      stop.agencyId,
      stop.name.toLowerCase(),
    ), () => []);
    final station = sameName
        .where((platforms) => _areNear(platforms.first, stop))
        .firstOrNull;
    if (station != null) {
      station.add(stop);
    } else {
      final platforms = [stop];
      sameName.add(platforms);
      groups.add(platforms);
    }
  }

  return [for (final platforms in groups) _toStation(platforms)];
}

bool _areNear(Stop a, Stop b) =>
    const Distance().as(
      LengthUnit.Meter,
      LatLng(a.latitude, a.longitude),
      LatLng(b.latitude, b.longitude),
    ) <=
    maxPlatformDistanceMeters;

/// Una parada al mig dels andens. El principal és sempre el mateix, arribin
/// en l'ordre que arribin, perquè el marcador no canviï en moure el mapa.
Stop _toStation(List<Stop> platforms) {
  if (platforms.length == 1) return platforms.single;

  final sorted = [...platforms]
    ..sort((a, b) => (a.sourceId ?? a.id).compareTo(b.sourceId ?? b.id));
  double average(double Function(Stop stop) of) =>
      sorted.map(of).reduce((a, b) => a + b) / sorted.length;

  return sorted.first.copyWith(
    latitude: average((stop) => stop.latitude),
    longitude: average((stop) => stop.longitude),
    platformIds: [for (final stop in sorted.skip(1)) stop.id],
  );
}
