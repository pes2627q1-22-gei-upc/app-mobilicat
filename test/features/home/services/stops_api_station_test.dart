import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/fake_station_server.dart';

Stop _platform(String id, {String agencyId = 'tbs'}) => Stop(
  id: id,
  name: 'Sicilia',
  latitude: 41.4012,
  longitude: 2.18,
  agencyId: agencyId,
);

void main() {
  late FakeStationServer server;
  late StopsApiService api;

  setUp(() {
    server = FakeStationServer();
    api = StopsApiService(client: server.client);
  });

  group('fetchStation', () {
    test('troba els altres andens des de qualsevol d’ells', () async {
      for (final id in ['p1', 'p2']) {
        final station = await api.fetchStation(_platform(id));
        expect(station.allIds, ['p1', 'p2']);
      }
      // Els operadors només es demanen un cop.
      expect(server.count('/providers'), 1);
    });

    test('no demana res més per a una parada de bus', () async {
      final bus = _platform('b1', agencyId: 'amb');
      expect(await api.fetchStation(bus), same(bus));
      expect(server.count('/stops'), 0);
    });

    test('si ja té els andens no demana res', () async {
      final station = _platform('p1').copyWith(platformIds: ['p2']);
      expect(await api.fetchStation(station), same(station));
      expect(server.requests, isEmpty);
    });

    test('si falla retorna la parada i es pot tornar a provar', () async {
      server.failing.add('/providers');
      final stop = _platform('p1');
      expect(await api.fetchStation(stop), same(stop));

      server.failing.clear();
      expect((await api.fetchStation(stop)).allIds, ['p1', 'p2']);
    });
  });

  test('ajunta les sortides i les línies de tots els andens', () async {
    final station = await api.fetchStopWithDetails(
      _platform('p1').copyWith(platformIds: ['p2']),
    );

    expect(station.allIds, ['p1', 'p2']);
    expect(station.lines, ['T3', 'T4']);
    // Per ordre d'hora, amb el nom de la línia i l'andà de cadascuna.
    expect(station.arrivals.map((a) => (a.line, a.destination, a.stopId)), [
      ('T4', 'Estació St.Adrià', 'p1'),
      ('T3', 'Verdaguer', 'p2'),
      ('T4', 'Estació St.Adrià', 'p1'),
    ]);
  });

  test('si falla un andà, falla tot: no s’amaga un sentit', () async {
    server.failing.add('/departures/tbs/p2');
    await expectLater(
      api.fetchArrivalsForStop(_platform('p1').copyWith(platformIds: ['p2'])),
      throwsException,
    );
  });
}
