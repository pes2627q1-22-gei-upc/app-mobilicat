import 'package:app_mobilicat/features/home/model/stop_kind.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/model/stop_platforms.dart';
import 'package:flutter_test/flutter_test.dart';

Stop _stop(
  String sourceId,
  String name, {
  String agencyId = 'tbs',
  double latitude = 41.4,
  double longitude = 2.17,
}) => Stop(
  id: 'id-$sourceId',
  name: name,
  latitude: latitude,
  longitude: longitude,
  agencyId: agencyId,
  sourceId: sourceId,
);

StopKind _kindOf(Stop stop) => switch (stop.agencyId) {
  'tbx' || 'tbs' => StopKind.tram,
  'fgc' => StopKind.fgc,
  'tmb' => StopKind.metro,
  _ => StopKind.bus,
};

void main() {
  test('els dos andens d’una parada de tramvia són una sola parada', () {
    // Monumental, els dos andens més separats (26 m).
    final stations = groupPlatforms([
      _stop('2132', 'Monumental', latitude: 41.4002),
      _stop('2032', 'Monumental'),
    ], _kindOf);

    final station = stations.single;
    expect(station.id, 'id-2032');
    expect(station.platformIds, ['id-2132']);
    expect(station.allIds, ['id-2032', 'id-2132']);
    expect(station.latitude, closeTo(41.4001, 1e-9));
    expect(station.longitude, closeTo(2.17, 1e-9));
  });

  test('el principal no depèn de l’ordre en què arriben', () {
    final platforms = [
      _stop('2003', 'Glòries'),
      _stop('2103', 'Glòries'),
      _stop('2203', 'Glòries'),
    ];
    for (final order in [platforms, platforms.reversed.toList()]) {
      final station = groupPlatforms(order, _kindOf).single;
      expect(station.allIds, ['id-2003', 'id-2103', 'id-2203']);
    }
  });

  test('també ajunta els andens d’FGC, que són al mateix punt', () {
    final stations = groupPlatforms([
      _stop('GO1', 'Gornal', agencyId: 'fgc'),
      _stop('GO2', 'Gornal', agencyId: 'fgc'),
    ], _kindOf);
    expect(stations.single.allIds, ['id-GO1', 'id-GO2']);
  });

  test('no ajunta noms, operadors ni llocs diferents', () {
    final stops = [
      _stop('1', 'Marina'),
      _stop('2', 'Sicilia'),
      _stop('3', 'Marina', agencyId: 'tbx'),
      _stop('4', 'Marina', latitude: 41.41),
    ];
    expect(groupPlatforms(stops, _kindOf), stops);
  });

  test('no toca els busos ni el metro', () {
    final stops = [
      _stop('2.1', 'Pl. Espanya', agencyId: 'amb'),
      _stop('2.2', 'Pl. Espanya', agencyId: 'amb'),
      _stop('1.131', 'Clot', agencyId: 'tmb'),
      _stop('1.218', 'Clot', agencyId: 'tmb'),
    ];
    expect(groupPlatforms(stops, _kindOf), stops);
  });

  test('una parada amb un sol andà queda igual i es manté l’ordre', () {
    final verdaguer = _stop('2034', 'Verdaguer');
    final bus = _stop('2.1', 'Bus', agencyId: 'amb');
    final stations = groupPlatforms([
      verdaguer,
      _stop('2033', 'Sicilia'),
      bus,
      _stop('2133', 'Sicilia'),
    ], _kindOf);
    expect(stations.map((stop) => stop.name), ['Verdaguer', 'Sicilia', 'Bus']);
    expect(stations.first, same(verdaguer));
    expect(stations.last, same(bus));
  });
}
