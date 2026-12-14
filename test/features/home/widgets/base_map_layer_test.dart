import 'dart:async';

import 'package:app_mobilicat/features/home/widgets/base_map_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

/// Imatge que sempre falla i compta quants cops s'ha demanat.
class _FailingImage extends ImageProvider<_FailingImage> {
  _FailingImage(this.onLoad);

  final VoidCallback onLoad;

  @override
  Future<_FailingImage> obtainKey(ImageConfiguration configuration) async =>
      this;

  @override
  ImageStreamCompleter loadImage(
    _FailingImage key,
    ImageDecoderCallback decode,
  ) {
    onLoad();
    // Com fa el proveïdor de la xarxa: un error no es queda a la memòria cau.
    scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
    return OneFrameImageStreamCompleter(
      Future<ImageInfo>.error(Exception('sense connexió')),
    );
  }
}

class _FailingTiles extends TileProvider {
  int loads = 0;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _FailingImage(() => loads++);
}

void main() {
  testWidgets('torna a demanar les imatges del mapa que han fallat', (
    tester,
  ) async {
    final tiles = _FailingTiles();
    await tester.pumpWidget(
      MaterialApp(
        home: FlutterMap(
          options: const MapOptions(
            initialCenter: LatLng(41.386, 2.169),
            initialZoom: 14,
          ),
          children: [BaseMapLayer(tileProvider: tiles)],
        ),
      ),
    );
    await tester.pump();
    final first = tiles.loads;
    expect(first, greaterThan(0));

    await tester.pump(BaseMapLayer.retryDelay);
    await tester.pump();
    expect(tiles.loads, greaterThan(first));

    // En tancar el mapa no queda cap reintent pendent.
    await tester.pumpWidget(const SizedBox());
  });
}
