import 'package:app_mobilicat/features/home/model/catalonia_region.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('CataloniaRegion.contains', () {
    const inside = {
      'Barcelona-Sants': LatLng(41.3792, 2.1404),
      'Lleida-Pirineus': LatLng(41.6206, 0.6334),
      'Girona': LatLng(41.9794, 2.8170),
      'Tortosa': LatLng(40.8125, 0.5216),
      'Puigcerdà': LatLng(42.4316, 1.9277),
      'Portbou': LatLng(42.4268, 3.1580),
      'Vielha': LatLng(42.7023, 0.7956),
      // Línia de costa: no ha de quedar tallada.
      'Sitges': LatLng(41.2337, 1.8120),
      'Blanes': LatLng(41.6744, 2.7900),
    };

    const outside = {
      'Bilbao': LatLng(43.2630, -2.9350),
      'Madrid-Atocha': LatLng(40.4065, -3.6895),
      'Saragossa': LatLng(41.6488, -0.8891),
      'Caspe (Aragó)': LatLng(41.2397, -0.0427),
      'Fraga (Aragó)': LatLng(41.5220, 0.3490),
      'València': LatLng(39.4699, -0.3763),
      'Vinaròs': LatLng(40.4700, 0.4750),
      'Andorra la Vella': LatLng(42.5063, 1.5218),
      'Perpinyà': LatLng(42.6887, 2.8948),
    };

    inside.forEach((name, point) {
      test('$name és dins', () {
        expect(CataloniaRegion.contains(point), isTrue);
      });
    });

    outside.forEach((name, point) {
      test('$name és fora', () {
        expect(CataloniaRegion.contains(point), isFalse);
      });
    });
  });
}
