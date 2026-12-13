import 'package:app_mobilicat/features/home/model/line_path.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

LineDirection _direction(bool? id) => LineDirection(
  destinationName: 'Destí',
  stopNames: const [],
  directionId: id,
);

/// Traçat que es reconeix per la latitud dels seus punts.
LinePath _path(bool? id, double lat) =>
    LinePath(directionId: id, points: [LatLng(lat, 2.1), LatLng(lat, 2.2)]);

double? _latOf(int index, List<bool?> directions, List<LinePath> paths) =>
    LinePath.ofDirection(
      index,
      directions: directions.map(_direction).toList(),
      paths: paths,
    )?.first.latitude;

void main() {
  group('LinePath.fromJson', () {
    test('llegeix el sentit i gira les coordenades de GeoJSON', () {
      final path = LinePath.fromJson(const {
        'type': 'Feature',
        'geometry': {
          'type': 'LineString',
          'coordinates': [
            [2.189542, 41.380611],
            [2, 41],
          ],
        },
        'properties': {
          'directionId': true,
          'tripHeadsign': 'Barceloneta',
          'approximate': false,
        },
      });

      expect(path.directionId, isTrue);
      expect(path.points, const [LatLng(41.380611, 2.189542), LatLng(41, 2)]);
    });

    test('un feature incomplet no falla', () {
      expect(LinePath.fromJson(const {}).points, isEmpty);

      final path = LinePath.fromJson(const {
        'geometry': {
          'coordinates': [
            [2.1],
            'x',
            [2.2, 41.3],
          ],
        },
        'properties': {'directionId': null},
      });
      expect(path.directionId, isNull);
      expect(path.points, const [LatLng(41.3, 2.2)]);
    });
  });

  group('LinePath.ofDirection', () {
    test('troba el traçat pel directionId, encara que canviï l’ordre', () {
      final paths = [_path(true, 1), _path(false, 2)];

      expect(_latOf(0, [false, true], paths), 2);
      expect(_latOf(1, [false, true], paths), 1);
    });

    test('sense directionId, va per la posició (FGC i Rodalies)', () {
      final paths = [_path(null, 1), _path(null, 2)];

      expect(_latOf(0, [null, null], paths), 1);
      expect(_latOf(1, [null, null], paths), 2);
    });

    test('amb el directionId repetit, va per la posició', () {
      final paths = [_path(false, 1), _path(false, 2), _path(true, 3)];

      expect(_latOf(0, [false, false, true], paths), 1);
      expect(_latOf(1, [false, false, true], paths), 2);
      expect(_latOf(2, [false, false, true], paths), 3);
    });

    test('si falta algun traçat, no en posa un d’un altre sentit', () {
      // L'API deixa fora els sentits sense traçat.
      expect(_latOf(0, [false, true], [_path(true, 1)]), isNull);
      expect(_latOf(1, [false, true], [_path(true, 1)]), 1);
      expect(_latOf(0, [null, null], [_path(null, 1)]), isNull);
      expect(_latOf(0, [false], const []), isNull);
    });

    test('un traçat d’un sol punt no serveix', () {
      const path = LinePath(directionId: false, points: [LatLng(1, 2)]);

      expect(_latOf(0, [false], const [path]), isNull);
    });
  });
}
