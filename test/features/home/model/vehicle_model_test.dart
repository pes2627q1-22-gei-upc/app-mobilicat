import 'package:app_mobilicat/features/home/model/vehicle_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Vehicle.tryParse', () {
    test('llegeix un vehicle de GET /vehicles', () {
      final vehicle = Vehicle.tryParse({
        'vehicleId': '1f2cc3fd0276',
        'agencyId': '368e25d9-12d0-4766-a713-71c93bd3535a',
        'label': null,
        'routeId': 'f8c1d9f1-e1a0-4182-a893-567679582549',
        'directionId': true,
        'position': {
          'type': 'Point',
          'coordinates': [2.1191161, 41.3988533],
        },
        'bearing': null,
        'speed': 10,
        'currentStopId': 'b403ebe3-5a95-418d-8b4b-9fff084e6a9c',
        'currentStatus': 'STOPPED_AT',
        'updatedAt': '2026-11-16T13:22:03.000Z',
      });

      expect(vehicle, isNotNull);
      expect(vehicle!.position.latitude, 41.3988533);
      expect(vehicle.position.longitude, 2.1191161);
      expect(vehicle.currentStatus, VehicleStopStatus.stoppedAt);
      expect(vehicle.directionId, isTrue);
      expect(vehicle.speedKmh, closeTo(36, 0.001));
      expect(vehicle.key, '368e25d9-12d0-4766-a713-71c93bd3535a/1f2cc3fd0276');
    });

    test('descarta vehicles sense posició vàlida', () {
      Map<String, dynamic> withCoordinates(List<dynamic> coordinates) => {
        'vehicleId': 'v1',
        'agencyId': 'a1',
        'position': {'type': 'Point', 'coordinates': coordinates},
        'updatedAt': '2026-11-16T13:22:03.000Z',
      };

      expect(Vehicle.tryParse(withCoordinates([null, 41.3])), isNull);
      expect(Vehicle.tryParse(withCoordinates([0, 0])), isNull);
      expect(Vehicle.tryParse(withCoordinates([2.1])), isNull);
      expect(Vehicle.tryParse(withCoordinates([2.1, 41.3])), isNotNull);
    });

    test('distingeix les posicions estimades de les de l’operador', () {
      Vehicle parse(Map<String, dynamic> extra) => Vehicle.tryParse({
        'vehicleId': 'LT12',
        'agencyId': 'a1',
        'position': {
          'type': 'Point',
          'coordinates': [2.1, 41.3],
        },
        ...extra,
      })!;

      expect(parse({'estimated': true}).isEstimated, isTrue);
      expect(parse({'estimated': false}).isEstimated, isFalse);
      // Un backend anterior no envia el camp.
      expect(parse({}).isEstimated, isFalse);
    });

    test('descarta vehicles sense identificador', () {
      expect(
        Vehicle.tryParse({
          'vehicleId': '',
          'agencyId': 'a1',
          'position': {
            'type': 'Point',
            'coordinates': [2.1, 41.3],
          },
        }),
        isNull,
      );
    });
  });

  group('colorFromRgba', () {
    test('converteix 0xRRGGBBAA a Color', () {
      // 0xB2AE3EFF → RGB B2AE3E opac.
      expect(colorFromRgba(0xB2AE3EFF), const Color(0xFFB2AE3E));
    });

    test('accepta hex de 6 xifres', () {
      expect(colorFromRgba('#E02B28'), const Color(0xFFE02B28));
    });

    test('ignora colors transparents o invàlids', () {
      expect(colorFromRgba(0), isNull);
      expect(colorFromRgba('blau'), isNull);
      expect(colorFromRgba(null), isNull);
    });
  });

  test('VehicleLine llegeix les línies del detall de parada', () {
    final line = VehicleLine.fromJson(const {
      'routeId': 'r1',
      'routeShortName': 'L12',
      'routeLongName': 'Sarrià - Reina Elisenda',
      'routeType': 'SUBWAY',
      'routeColor': 2997801983,
      'routeTextColor': 4294967295,
    });

    expect(line.badge, 'L12');
    expect(line.mode, VehicleMode.subway);
    expect(line.color, isNotNull);
    expect(line.textColor, Colors.white);
  });
}
