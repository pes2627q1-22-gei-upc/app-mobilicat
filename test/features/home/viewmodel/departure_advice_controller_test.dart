import 'package:app_mobilicat/features/home/model/departure_advice.dart';
import 'package:app_mobilicat/features/home/viewmodel/departure_advice_controller.dart';
import 'package:app_mobilicat/features/routes/services/itineraries_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'departure_advice_fakes.dart';

void main() {
  const origin = LatLng(41.38, 2.17);
  const work = LatLng(41.40, 2.19);
  const home = LatLng(41.45, 2.20);

  late FakeClock clock;
  late FakeItinerariesApi api;
  late DepartureAdviceController controller;

  setUp(() {
    clock = FakeClock(DateTime(2026, 12, 9, 8));
    api = FakeItinerariesApi();
    controller = DepartureAdviceController(api: api, now: clock.call);
  });

  tearDown(() => controller.dispose());

  Future<void> load({LatLng destination = work}) async {
    controller.setRoute(origin: origin, destination: destination);
    await pumpEventQueue();
  }

  DateTime at(int minutes) => clock.value.add(Duration(minutes: minutes));

  group('DepartureAdvice', () {
    test('extreu línia, parada i hora del primer tram de transport', () {
      final advice = DepartureAdvice.fromItinerary(
        departureItinerary(
          leaveAt: at(10),
          walk: const Duration(minutes: 4),
          line: 'V15',
          stop: 'Plaça Catalunya',
        ),
      )!;

      expect(advice.lineName, 'V15');
      expect(advice.stopName, 'Plaça Catalunya');
      expect(advice.leaveAt, at(10));
      expect(advice.vehicleDeparture, at(14));
    });

    test('sense cap tram de transport públic no hi ha recomanació', () {
      expect(DepartureAdvice.fromItinerary(walkOnlyItinerary(at(5))), isNull);
    });

    test('estat segons el temps que queda', () {
      DepartureStatus statusIn(Duration d) => DepartureAdvice.fromItinerary(
        departureItinerary(
          leaveAt: clock.value.add(d),
          walk: const Duration(minutes: 3),
        ),
      )!.statusAt(clock.value);

      expect(statusIn(const Duration(minutes: 20)), DepartureStatus.relaxed);
      expect(
        statusIn(const Duration(minutes: 5, seconds: 1)),
        DepartureStatus.relaxed,
      );
      expect(statusIn(const Duration(minutes: 5)), DepartureStatus.soon);
      expect(
        statusIn(const Duration(minutes: 1, seconds: 1)),
        DepartureStatus.soon,
      );
      expect(statusIn(const Duration(minutes: 1)), DepartureStatus.leaveNow);
      expect(statusIn(Duration.zero), DepartureStatus.leaveNow);
      expect(statusIn(const Duration(minutes: -1)), DepartureStatus.leaveNow);
      expect(
        statusIn(const Duration(minutes: -1, seconds: -1)),
        DepartureStatus.missed,
      );
    });
  });

  group('DepartureAdviceController', () {
    test('ordena per hora de sortida i tria la primera', () async {
      api.result = [
        departureItinerary(
          leaveAt: at(30),
          walk: const Duration(minutes: 3),
          line: 'B',
        ),
        departureItinerary(
          leaveAt: at(10),
          walk: const Duration(minutes: 3),
          line: 'A',
        ),
        departureItinerary(
          leaveAt: at(20),
          walk: const Duration(minutes: 3),
          line: 'C',
        ),
      ];
      await load();

      expect(controller.advices.map((a) => a.lineName), ['A', 'C', 'B']);
      expect(controller.current!.lineName, 'A');
      expect(controller.skippedPrevious, isFalse);
      expect(api.lastDestination, work);
      expect(api.lastAt, clock.value);
    });

    test('ignora els itineraris sense transport públic', () async {
      api.result = [
        walkOnlyItinerary(at(1)),
        departureItinerary(leaveAt: at(8), walk: const Duration(minutes: 2)),
      ];
      await load();

      expect(controller.advices, hasLength(1));
      expect(controller.current!.leaveAt, at(8));
    });

    test('passa sol a la següent sortida quan es perd l’actual', () async {
      api.result = [
        departureItinerary(
          leaveAt: at(2),
          walk: const Duration(minutes: 3),
          line: 'A',
        ),
        departureItinerary(
          leaveAt: at(15),
          walk: const Duration(minutes: 3),
          line: 'B',
        ),
      ];
      await load();
      expect(controller.current!.lineName, 'A');

      // Fins a 1 minut tard encara es pot sortir.
      clock.advance(const Duration(minutes: 3));
      expect(controller.current!.lineName, 'A');

      clock.advance(const Duration(seconds: 1));
      expect(controller.current!.lineName, 'B');
      expect(controller.skippedPrevious, isTrue);
      expect(controller.isExhausted, isFalse);
    });

    test('si totes s’han perdut, no n’hi ha cap i cal recalcular', () async {
      api.result = [
        departureItinerary(leaveAt: at(2), walk: const Duration(minutes: 3)),
      ];
      await load();

      clock.advance(const Duration(minutes: 10));
      expect(controller.current, isNull);
      expect(controller.isExhausted, isTrue);

      api.result = [
        departureItinerary(leaveAt: at(25), walk: const Duration(minutes: 3)),
      ];
      await controller.refresh();
      expect(controller.current!.leaveAt, at(25));
      expect(controller.isExhausted, isFalse);
    });

    test('sense resultats queda esgotat', () async {
      await load();

      expect(controller.hasLoaded, isTrue);
      expect(controller.current, isNull);
      expect(controller.isExhausted, isTrue);
    });

    test('un error de l’API deixa el missatge', () async {
      api.error = const ItinerariesException(ItinerariesErrorKind.connection);
      await load();

      expect(
        controller.error,
        const ItinerariesException(ItinerariesErrorKind.connection).message,
      );
      expect(controller.isExhausted, isFalse);
      expect(controller.isLoading, isFalse);
    });

    test(
      'no torna a demanar si l’origen i el destí són els mateixos',
      () async {
        await load();
        expect(api.calls, 1);

        controller.setRoute(
          origin: const LatLng(41.3801, 2.1701),
          destination: work,
        );
        await pumpEventQueue();
        expect(api.calls, 1);

        controller.setRoute(origin: origin, destination: home);
        await pumpEventQueue();
        expect(api.calls, 2);
        expect(api.lastDestination, home);
      },
    );

    test(
      'torna a demanar cada 5 minuts, sense esborrar en cas d’error',
      () async {
        api.result = [
          departureItinerary(leaveAt: at(40), walk: const Duration(minutes: 3)),
        ];
        await load();

        clock.advance(const Duration(minutes: 4, seconds: 59));
        controller.tick();
        await pumpEventQueue();
        expect(api.calls, 1);

        clock.advance(const Duration(seconds: 1));
        api.error = const ItinerariesException(
          ItinerariesErrorKind.serviceUnavailable,
        );
        controller.tick();
        await pumpEventQueue();
        expect(api.calls, 2);
        // L'error silenciós conserva la sortida que es mostrava.
        expect(controller.error, isNull);
        expect(controller.current, isNotNull);
      },
    );
  });
}
