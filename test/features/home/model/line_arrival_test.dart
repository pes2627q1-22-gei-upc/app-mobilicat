import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sortida tal com la retorna GET /departures (DepartureEventResponseDto).
Map<String, dynamic> _departure({
  String? realtimeDeparture,
  String timeSource = 'SCHEDULED',
  String status = 'SCHEDULED',
}) => {
  'id': 'j1:5',
  'journeyId': 'j1',
  'tripId': null,
  'tripSourceId': 'T1',
  'serviceDate': '2026-11-16',
  'routeId': 'route-l12',
  'directionId': false,
  'headsign': 'Reina Elisenda',
  'stopId': 'stop-1',
  'stopSourceId': 'RE1',
  'stopSequence': 5,
  'scheduledArrival': '2026-11-16T15:00:00.000Z',
  'scheduledDeparture': '2026-11-16T15:00:30.000Z',
  'realtimeArrival': realtimeDeparture,
  'realtimeDeparture': realtimeDeparture,
  'effectiveTime': realtimeDeparture ?? '2026-11-16T15:00:30.000Z',
  'timeSource': timeSource,
  'status': status,
  'vehicleIds': <String>[],
  'predictionUpdatedAt': null,
};

void main() {
  group('LineArrival.fromJson', () {
    test('llegeix una sortida només amb horari teòric', () {
      final arrival = LineArrival.fromJson(_departure());

      expect(arrival.routeId, 'route-l12');
      expect(arrival.destination, 'Reina Elisenda');
      expect(arrival.isRealtime, isFalse);
      expect(
        arrival.scheduledTime!.toUtc(),
        DateTime.utc(2026, 11, 16, 15, 0, 30),
      );
      expect(arrival.effectiveTime, arrival.scheduledTime);
      expect(arrival.delayMinutes, isNull);
      expect(arrival.status, DepartureStatus.scheduled);
    });

    test('llegeix directionId (bool) i el manté amb copyWith', () {
      final arrival = LineArrival.fromJson(_departure());
      expect(arrival.directionId, isFalse);
      expect(arrival.copyWith(line: 'L12').directionId, isFalse);

      final json = _departure()..['directionId'] = true;
      expect(LineArrival.fromJson(json).directionId, isTrue);
    });

    test('directionId absent, nul o no booleà: null', () {
      expect(
        LineArrival.fromJson(_departure()..['directionId'] = null).directionId,
        isNull,
      );
      expect(
        LineArrival.fromJson(_departure()..remove('directionId')).directionId,
        isNull,
      );
      expect(
        LineArrival.fromJson(_departure()..['directionId'] = 1).directionId,
        isNull,
      );
    });

    test('calcula el retard respecte de l’horari teòric', () {
      final arrival = LineArrival.fromJson(
        _departure(
          realtimeDeparture: '2026-11-16T15:03:30.000Z',
          timeSource: 'REALTIME',
        ),
      );

      expect(arrival.isRealtime, isTrue);
      expect(
        arrival.effectiveTime!.toUtc(),
        DateTime.utc(2026, 11, 16, 15, 3, 30),
      );
      expect(arrival.delayMinutes, 3);
    });

    test('un avançament dona un retard negatiu', () {
      final arrival = LineArrival.fromJson(
        _departure(
          realtimeDeparture: '2026-11-16T14:59:30.000Z',
          timeSource: 'REALTIME',
        ),
      );

      expect(arrival.delayMinutes, -1);
    });

    test('llegeix les sortides cancel·lades', () {
      final arrival = LineArrival.fromJson(_departure(status: 'CANCELLED'));
      expect(arrival.status, DepartureStatus.cancelled);
    });

    test('calcula els minuts que falten en el moment de consultar-ho', () {
      final arrival = LineArrival.fromJson(_departure());

      expect(arrival.minutesLeft(DateTime.utc(2026, 11, 16, 14, 50)), 10);
      expect(arrival.minutesLeft(DateTime.utc(2026, 11, 16, 14, 58)), 2);
    });
  });

  test('Stop.nameArrivals posa el nom de línia a partir del routeId', () {
    const stop = Stop(
      id: 'stop-1',
      name: 'Reina Elisenda',
      latitude: 41.39,
      longitude: 2.11,
      routeIds: {'L12': 'route-l12'},
    );

    final named = stop.nameArrivals([LineArrival.fromJson(_departure())]);

    expect(named.single.line, 'L12');
  });

  group('lineColorFromApi', () {
    test('accepta 0xRRGGBBAA com a enter o text', () {
      expect(lineColorFromApi(0xB2AE3EFF), const Color(0xFFB2AE3E));
      expect(lineColorFromApi('2997801983'), const Color(0xFFB2AED3));
    });

    test('accepta #RRGGBB', () {
      expect(lineColorFromApi('#E02B28'), const Color(0xFFE02B28));
    });

    test('ignora valors buits o transparents', () {
      expect(lineColorFromApi(null), isNull);
      expect(lineColorFromApi(0), isNull);
      expect(lineColorFromApi('vermell'), isNull);
    });
  });
}
