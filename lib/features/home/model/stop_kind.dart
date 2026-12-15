import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:flutter/material.dart';

/// Tipus de transport d'una parada, per triar la icona del mapa.
///
/// `GET /stops` no diu el tipus de cada parada, però es pot deduir de
/// l'operador (sourceId de `GET /providers`) i, per a TMB, del codi de la
/// parada. La regla surt dels horaris GTFS de cada operador:
/// - TMB: els codis `1.x` són estacions de metro (excepte el funicular de
///   Montjuïc) i els `2.x` parades de bus.
/// - FGC i Renfe (Rodalies): tren.
/// - AMB i Generalitat: només autobusos.
/// - TRAM: un feed per xarxa, `tbx` (Trambaix) i `tbs` (Trambesòs).
enum StopKind {
  metro,
  tram,
  bus,
  fgc,
  rodalies,
  funicular,
  other;

  /// Codis TMB del funicular de Montjuïc (Paral·lel i Parc de Montjuïc).
  static const _tmbFunicularStops = {'1.9901', '1.9902'};

  /// Dedueix el tipus a partir de l'operador i el codi de la parada.
  ///
  /// [agencySourceId] és el sourceId de l'operador a `GET /providers`
  /// (p. ex. `tmb:tmb`, `fgc:fgc`, `renfe:1071VC`, `amb:44`, `tbx:1`).
  static StopKind classify({
    required String? agencySourceId,
    required String? stopSourceId,
  }) {
    final feed = agencySourceId?.split(':').first.toLowerCase();
    final code = stopSourceId?.trim() ?? '';

    switch (feed) {
      case 'tmb':
        if (_tmbFunicularStops.contains(code)) return StopKind.funicular;
        if (code.startsWith('1.')) return StopKind.metro;
        if (code.startsWith('2.')) return StopKind.bus;
        return StopKind.other;
      case 'fgc':
        return StopKind.fgc;
      case 'renfe':
        return StopKind.rodalies;
      case 'tbx':
      case 'tbs':
        return StopKind.tram;
      case 'amb':
      case 'generalitat':
        return StopKind.bus;
      default:
        return StopKind.other;
    }
  }

  IconData get icon {
    switch (this) {
      case StopKind.metro:
        return Icons.subway_rounded;
      case StopKind.tram:
        return Icons.tram_rounded;
      case StopKind.bus:
        return Icons.directions_bus_rounded;
      case StopKind.fgc:
        return Icons.train_rounded;
      case StopKind.rodalies:
        return Icons.directions_railway_rounded;
      case StopKind.funicular:
        return Icons.landscape_rounded;
      case StopKind.other:
        return Icons.place_rounded;
    }
  }

  Color get color {
    switch (this) {
      case StopKind.metro:
        return const Color(0xFFD62C2C);
      case StopKind.tram:
        return const Color(0xFF00A88E);
      case StopKind.bus:
        return const Color(0xFF1C7ED6);
      case StopKind.fgc:
        return const Color(0xFFF08A00);
      case StopKind.rodalies:
        return const Color(0xFF7B2D8E);
      case StopKind.funicular:
        return const Color(0xFF00897B);
      case StopKind.other:
        return const Color(0xFF8B95A5);
    }
  }

  /// Nom per a l'accessibilitat.
  String get label {
    switch (this) {
      case StopKind.metro:
        return tr('Estació de metro');
      case StopKind.tram:
        return tr('Parada de tramvia');
      case StopKind.bus:
        return tr('Parada d’autobús');
      case StopKind.fgc:
        return tr('Estació d’FGC');
      case StopKind.rodalies:
        return tr('Estació de Rodalies');
      case StopKind.funicular:
        return tr('Funicular');
      case StopKind.other:
        return tr('Parada');
    }
  }

  /// Estacions de tren, metro i tramvia: es dibuixen més grans i per sobre
  /// dels busos.
  bool get isStation => this != StopKind.bus && this != StopKind.other;

  /// L'operador publica una parada per andà i cal ajuntar-les (vegeu
  /// groupPlatforms). Les de bus són a voreres diferents i les de metro amb
  /// el mateix nom són de línies diferents: es mostren per separat.
  bool get hasPlatforms => this == StopKind.tram || this == StopKind.fgc;

  /// Com a Google Maps: les estacions es veuen des de lluny (vista de barri)
  /// i les parades de bus només en apropar-s'hi.
  static const double stationMinZoom = 13;
  static const double busMinZoom = 15;

  /// Zoom mínim per mostrar aquest tipus de parada.
  double get minZoom => isStation ? stationMinZoom : busMinZoom;
}
