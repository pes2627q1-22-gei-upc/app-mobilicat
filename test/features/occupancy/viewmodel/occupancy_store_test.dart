import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/occupancy/model/occupancy.dart';
import 'package:app_mobilicat/features/occupancy/services/occupancy_api_service.dart';
import 'package:app_mobilicat/features/occupancy/viewmodel/occupancy_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../routes/fixtures/session_fixture.dart';

/// Servei fals: retorna [estimate] o llança [error].
class _FakeService implements OccupancyApiService {
  OccupancyEstimate? estimate;
  OccupancyException? error;
  final reports = <OccupancyReport>[];

  @override
  Future<OccupancyEstimate?> report(OccupancyReport report) async {
    reports.add(report);
    if (error != null) throw error!;
    return estimate;
  }

  @override
  void dispose() {}
}

OccupancyReport _report({String? journeyId = 'j-1'}) => OccupancyReport(
  agencyId: 'tmb',
  routeId: 'r-v15',
  journeyId: journeyId,
  level: OccupancyLevel.full,
);

void main() {
  final now = DateTime(2026, 12, 8, 9, 30);

  late _FakeService service;
  late SessionService session;
  late OccupancyStore store;
  var clock = now;

  setUp(() async {
    clock = now;
    service = _FakeService();
    session = await testSession();
    store = OccupancyStore(
      service: service,
      session: session,
      clock: () => clock,
    );
  });

  OccupancyEstimate server(OccupancyLevel level, DateTime at) =>
      OccupancyEstimate(level: level, updatedAt: at, reportCount: 2);

  group('OccupancyStore', () {
    test('sense informe propi, la del servidor', () {
      final fromServer = server(OccupancyLevel.empty, now);

      expect(store.resolve('j-1', fromServer), fromServer);
      expect(store.resolve('j-1', null), isNull);
    });

    test('després d’informar, es veu a l’acte i avisa', () async {
      var notified = 0;
      store.addListener(() => notified++);

      await store.report(_report());

      expect(service.reports.single.level, OccupancyLevel.full);
      expect(store.resolve('j-1', null)?.level, OccupancyLevel.full);
      expect(notified, 1);
    });

    test('fa servir l’estimació recalculada pel backend', () async {
      service.estimate = server(OccupancyLevel.moderate, now);

      await store.report(_report());

      expect(store.resolve('j-1', null), service.estimate);
    });

    test('dades del servidor més noves passen davant del propi', () async {
      await store.report(_report());
      final older = server(
        OccupancyLevel.empty,
        now.subtract(const Duration(minutes: 1)),
      );
      final newer = server(
        OccupancyLevel.empty,
        now.add(const Duration(minutes: 1)),
      );

      expect(store.resolve('j-1', older)?.level, OccupancyLevel.full);
      expect(store.resolve('j-1', newer), newer);
    });

    test('l’informe propi caduca', () async {
      await store.report(_report());

      clock = now.add(
        OccupancyStore.ownReportLifetime + const Duration(minutes: 1),
      );

      expect(store.resolve('j-1', null), isNull);
    });

    test('si falla, no es mostra com si s’hagués enviat', () async {
      service.error = const OccupancyException(OccupancyErrorKind.notAvailable);

      await expectLater(
        store.report(_report()),
        throwsA(isA<OccupancyException>()),
      );
      expect(store.resolve('j-1', null), isNull);
    });

    test('sense sessió no envia res', () async {
      final signedOut = OccupancyStore(
        service: service,
        session: await testSession(signedIn: false),
      );

      await expectLater(
        signedOut.report(_report()),
        throwsA(
          isA<OccupancyException>().having(
            (error) => error.kind,
            'kind',
            OccupancyErrorKind.sessionExpired,
          ),
        ),
      );
      expect(service.reports, isEmpty);
    });
  });
}
