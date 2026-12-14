import 'package:flutter/painting.dart';

/// Part del mapa que ha de quedar lliure com a mínim en ajustar-lo.
const double _minFreeFraction = 0.25;

/// [padding] reduït, si cal, perquè hi quedi mapa on encabir els punts.
///
/// En pantalles petites o amb el teclat obert, els marges pensats per als
/// panells poden ocupar tot el mapa. Aleshores `flutter_map` s'allunya fins al
/// zoom mínim i sembla que el mapa i les parades hagin desaparegut.
EdgeInsets mapFitPadding(EdgeInsets padding, Size mapSize) {
  double scale(double total, double available) {
    final max = available * (1 - _minFreeFraction);
    return total <= max || total <= 0 ? 1 : max / total;
  }

  final x = scale(padding.horizontal, mapSize.width);
  final y = scale(padding.vertical, mapSize.height);
  return EdgeInsets.fromLTRB(
    padding.left * x,
    padding.top * y,
    padding.right * x,
    padding.bottom * y,
  );
}
