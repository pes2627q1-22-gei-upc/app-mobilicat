import 'dart:async';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// El mapa de fons. Les imatges que no s'han pogut baixar (p. ex. en perdre la
/// cobertura un moment) es tornen a demanar; si no, el mapa es quedava en
/// blanc fins que es movia a una altra zona.
class BaseMapLayer extends StatefulWidget {
  const BaseMapLayer({super.key, this.tileProvider});

  /// Per als tests; per defecte, el de la xarxa.
  final TileProvider? tileProvider;

  static const Duration retryDelay = Duration(seconds: 5);

  @override
  State<BaseMapLayer> createState() => _BaseMapLayerState();
}

class _BaseMapLayerState extends State<BaseMapLayer> {
  final Set<TileImage> _failed = Set.identity();
  Timer? _retryTimer;

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }

  void _onTileError(TileImage tile, Object error, StackTrace? stackTrace) {
    if (!mounted) return;
    _failed.add(tile);
    _retryTimer ??= Timer(BaseMapLayer.retryDelay, () {
      _retryTimer = null;
      final tiles = _failed.toList();
      _failed.clear();
      // Les que ja no es veuen estan descartades i no es demanen.
      for (final tile in tiles) {
        tile.load();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return TileLayer(
      urlTemplate: Env.cartoTilesUrl(dark: AppTheme.isDark(context)),
      subdomains: const ['a', 'b', 'c', 'd'],
      userAgentPackageName: 'com.example.app_mobilicat',
      tileProvider: widget.tileProvider,
      evictErrorTileStrategy: EvictErrorTileStrategy.notVisibleRespectMargin,
      errorTileCallback: _onTileError,
    );
  }
}
