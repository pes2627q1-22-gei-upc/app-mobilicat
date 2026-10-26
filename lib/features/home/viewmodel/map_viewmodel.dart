import 'package:app_mobilicat/features/home/model/route_leg.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class MapViewModel extends ChangeNotifier {
  MapViewModel() : _mapController = MapController() {
    _loadStops();
  }

  final MapController _mapController;
  MapController get mapController => _mapController;

  // ── Estat del mapa ──────────────────────────────────────────────────
  static const LatLng _defaultCenter = LatLng(41.3860, 2.1690); // Pl. Catalunya
  static const double _defaultZoom = 13.5;
  static const double _minZoom = 3;
  static const double _maxZoom = 18.5;
  static const double _zoomStep = 1;

  double _currentZoom = _defaultZoom;
  double _currentRotation = 0;

  double get currentZoom => _currentZoom;
  double get currentRotation => _currentRotation;
  bool get isRotated => _currentRotation.abs() > 0.5;

  // ── Estat de la línia activa al mapa ────────────────────────────────
  List<RouteLeg> _activeLegs = [];
  List<LatLng> _activeLineStops = [];
  Color _activeLineColor = Colors.transparent;

  List<RouteLeg> get activeLegs => _activeLegs;
  List<LatLng> get activeLineStops => _activeLineStops;
  Color get activeLineColor => _activeLineColor;

  late List<Stop> _stops;
  List<Stop> get stops => _stops;

  // ── Colors de línies oficials de Catalunya ──────────────────────────
  Color getLineColor(String line) {
    switch (line.toUpperCase()) {
      case 'L1':
        return const Color(0xFFE02B28);
      case 'L3':
        return const Color(0xFF32AC44);
      case 'L5':
        return const Color(0xFF00A3E0);
      case 'R1':
        return const Color(0xFF4EA2DC);
      case 'R2':
      case 'R2 NORD':
      case 'R2 SUD':
        return const Color(0xFF007A33);
      case 'R4':
        return const Color(0xFFF39200);
      default:
        return const Color(0xFF2B3A67);
    }
  }

  // ── Mock Data ─────────────────────────────────────────────────────────
  // Dades d'exemple perquè totes les seccions de la UI siguin visibles:
  //  • Marcadors al mapa (metro, bus, bici)
  //  • Modal de parada: nom, operador, zona, línies, arribades / bicis
  //  • Modal de línia: pestanyes Arribades, Parades i Puntualitat
  void _loadStops() {
    final mockBackendJson = <Map<String, dynamic>>[
      // ─── 1. Metro — Plaça Catalunya (L3) ───────────────────────
      {
        'id': 'METRO_L3_CAT',
        'name': 'Plaça Catalunya',
        'latitude': 41.3870,
        'longitude': 2.1700,
        'transportType': 'metro',
        'operatorName': 'TMB Metro',
        'zone': 'Zona 1',
        'isFavorite': true,
        'lines': ['L3'],
        'lineRoutes': {
          'L3': [
            {'lat': 41.3751, 'lng': 2.1491},
            {'lat': 41.3790, 'lng': 2.1590},
            {'lat': 41.3811, 'lng': 2.1650},
            {'lat': 41.3870, 'lng': 2.1700},
            {'lat': 41.3918, 'lng': 2.1648},
            {'lat': 41.3960, 'lng': 2.1610},
            {'lat': 41.3992, 'lng': 2.1581},
          ],
        },
        'lineStopPoints': {
          'L3': [
            {'lat': 41.3751, 'lng': 2.1491},
            {'lat': 41.3790, 'lng': 2.1590},
            {'lat': 41.3811, 'lng': 2.1650},
            {'lat': 41.3870, 'lng': 2.1700},
            {'lat': 41.3918, 'lng': 2.1648},
            {'lat': 41.3960, 'lng': 2.1610},
            {'lat': 41.3992, 'lng': 2.1581},
          ],
        },
        'lineDirections': {
          'L3': [
            {
              'destinationName': 'Trinitat Nova',
              'stopNames': [
                'Zona Universitària',
                'Palau Reial',
                'Maria Cristina',
                'Les Corts',
                'Plaça del Centre',
                'Sants Estació',
                'Tarragona',
                'Espanya',
                'Poble Sec',
                "Paral·lel",
                'Liceu',
                'Plaça Catalunya',
                'Passeig de Gràcia',
                'Diagonal',
                'Fontana',
                'Lesseps',
                'Vallcarca',
                'Penitents',
                "Vall d'Hebron",
                'Montbau',
                'Mundet',
                'Valldaura',
                'Canyelles',
                'Roquetes',
                'Trinitat Nova',
              ],
            },
            {
              'destinationName': 'Zona Universitària',
              'stopNames': [
                'Trinitat Nova',
                'Roquetes',
                'Canyelles',
                'Valldaura',
                'Mundet',
                'Montbau',
                "Vall d'Hebron",
                'Penitents',
                'Vallcarca',
                'Lesseps',
                'Fontana',
                'Diagonal',
                'Passeig de Gràcia',
                'Plaça Catalunya',
                'Liceu',
                "Paral·lel",
                'Poble Sec',
                'Espanya',
                'Tarragona',
                'Sants Estació',
                'Plaça del Centre',
                'Les Corts',
                'Maria Cristina',
                'Palau Reial',
                'Zona Universitària',
              ],
            },
          ],
        },
        'arrivals': [
          {
            'line': 'L3',
            'destination': 'Trinitat Nova',
            'scheduledTime': '08:26',
            'minutesLeft': 2,
            'platform': 'Andana 2',
            'isConfirmedByUsers': true,
            'confirmedUserCount': 18,
            'confidenceLevel': 'alta',
          },
          {
            'line': 'L3',
            'destination': 'Zona Universitària',
            'scheduledTime': '08:31',
            'minutesLeft': 7,
            'platform': 'Andana 1',
            'isConfirmedByUsers': false,
            'confidenceLevel': 'mitjana',
          },
          {
            'line': 'L3',
            'destination': 'Trinitat Nova',
            'originalTime': '08:35',
            'scheduledTime': '08:37',
            'minutesLeft': 13,
            'platform': 'Andana 2',
            'isConfirmedByUsers': false,
            'confidenceLevel': 'baixa',
          },
        ],
        'linePunctualityList': [
          {
            'line': 'L3',
            'days': [
              {'dayLabel': 'dl', 'percentage': 92, 'isWarning': false},
              {'dayLabel': 'dt', 'percentage': 89, 'isWarning': false},
              {'dayLabel': 'dc', 'percentage': 85, 'isWarning': true},
              {'dayLabel': 'dj', 'percentage': 94, 'isWarning': false},
              {'dayLabel': 'dv', 'percentage': 88, 'isWarning': false},
              {'dayLabel': 'ds', 'percentage': 96, 'isWarning': false},
              {'dayLabel': 'dg', 'percentage': 95, 'isWarning': false},
            ],
          },
        ],
      },

      // ─── 2. Bus — Passeig de Gràcia (H12) ─────────────────────
      {
        'id': 'BUS_H12_PDG',
        'name': 'Pg. de Gràcia - Gran Via',
        'latitude': 41.3920,
        'longitude': 2.1650,
        'transportType': 'bus',
        'operatorName': 'TMB Bus',
        'zone': 'Zona 1',
        'isFavorite': false,
        'lines': ['H12'],
        'lineRoutes': {
          'H12': [
            {'lat': 41.3780, 'lng': 2.1130},
            {'lat': 41.3830, 'lng': 2.1320},
            {'lat': 41.3870, 'lng': 2.1500},
            {'lat': 41.3920, 'lng': 2.1650},
            {'lat': 41.3960, 'lng': 2.1820},
            {'lat': 41.4010, 'lng': 2.1950},
          ],
        },
        'lineStopPoints': {
          'H12': [
            {'lat': 41.3780, 'lng': 2.1130},
            {'lat': 41.3830, 'lng': 2.1320},
            {'lat': 41.3870, 'lng': 2.1500},
            {'lat': 41.3920, 'lng': 2.1650},
            {'lat': 41.3960, 'lng': 2.1820},
            {'lat': 41.4010, 'lng': 2.1950},
          ],
        },
        'lineDirections': {
          'H12': [
            {
              'destinationName': 'Fòrum',
              'stopNames': [
                'Gornal',
                'Pl. Europa',
                'Av. Josep Tarradellas',
                'Pl. Francesc Macià',
                'Pg. de Gràcia - Gran Via',
                'Tetuan',
                'Glòries',
                'Fòrum',
              ],
            },
            {
              'destinationName': 'Gornal',
              'stopNames': [
                'Fòrum',
                'Glòries',
                'Tetuan',
                'Pg. de Gràcia - Gran Via',
                'Pl. Francesc Macià',
                'Av. Josep Tarradellas',
                'Pl. Europa',
                'Gornal',
              ],
            },
          ],
        },
        'arrivals': [
          {
            'line': 'H12',
            'destination': 'Fòrum',
            'scheduledTime': '08:33',
            'minutesLeft': 4,
            'platform': '',
            'isConfirmedByUsers': true,
            'confirmedUserCount': 5,
            'confidenceLevel': 'alta',
          },
          {
            'line': 'H12',
            'destination': 'Gornal',
            'scheduledTime': '08:40',
            'minutesLeft': 11,
            'platform': '',
            'isConfirmedByUsers': false,
            'confidenceLevel': 'baixa',
          },
        ],
        'linePunctualityList': [
          {
            'line': 'H12',
            'days': [
              {'dayLabel': 'dl', 'percentage': 78, 'isWarning': true},
              {'dayLabel': 'dt', 'percentage': 82, 'isWarning': false},
              {'dayLabel': 'dc', 'percentage': 80, 'isWarning': false},
              {'dayLabel': 'dj', 'percentage': 75, 'isWarning': true},
              {'dayLabel': 'dv', 'percentage': 70, 'isWarning': true},
              {'dayLabel': 'ds', 'percentage': 90, 'isWarning': false},
              {'dayLabel': 'dg', 'percentage': 93, 'isWarning': false},
            ],
          },
        ],
      },

      // ─── 3. Bicing — Arc de Triomf ─────────────────────────────
      {
        'id': 'BICING_ARC',
        'name': 'Arc de Triomf',
        'latitude': 41.3910,
        'longitude': 2.1810,
        'transportType': 'bicycle',
        'operatorName': 'Bicing',
        'zone': 'Zona 1',
        'isFavorite': false,
        'lines': <String>[],
        'availableBikes': 8,
        'availableDocks': 14,
      },
    ];

    _stops = mockBackendJson.map(Stop.fromJson).toList();
  }

  // ── Gestió de selecció de línies i rutes al mapa ────────────────────
  void selectLine(RouteLeg lineLeg, String lineName, List<LatLng> stopPoints) {
    _activeLineColor = getLineColor(lineName);
    if (stopPoints.isNotEmpty) {
      _activeLegs = [RouteLeg(mode: lineLeg.mode, points: stopPoints)];
      _activeLineStops = stopPoints;
      _mapController.move(stopPoints[stopPoints.length ~/ 2], 13.5);
    } else {
      _activeLegs = [lineLeg];
      _activeLineStops = lineLeg.points;
    }
    notifyListeners();
  }

  void clearRoute() {
    _activeLegs = [];
    _activeLineStops = [];
    _activeLineColor = Colors.transparent;
    notifyListeners();
  }

  void onMapEvent(MapEvent event) {
    var hasChanged = false;
    if (_mapController.camera.zoom != _currentZoom) {
      _currentZoom = _mapController.camera.zoom;
      hasChanged = true;
    }
    if (_mapController.camera.rotation != _currentRotation) {
      _currentRotation = _mapController.camera.rotation;
      hasChanged = true;
    }
    if (hasChanged) {
      notifyListeners();
    }
  }

  void zoomIn() {
    final targetZoom = (_currentZoom + _zoomStep).clamp(_minZoom, _maxZoom);
    try {
      _mapController.move(_mapController.camera.center, targetZoom);
    } on Exception catch (_) {}
    _currentZoom = targetZoom;
    notifyListeners();
  }

  void zoomOut() {
    final targetZoom = (_currentZoom - _zoomStep).clamp(_minZoom, _maxZoom);
    try {
      _mapController.move(_mapController.camera.center, targetZoom);
    } on Exception catch (_) {}
    _currentZoom = targetZoom;
    notifyListeners();
  }

  void resetRotation() {
    try {
      _mapController.rotate(0);
    } on Exception catch (_) {}
    _currentRotation = 0;
    notifyListeners();
  }

  String _searchQuery = '';
  String get searchQuery => _searchQuery;
  void updateSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  // ── Exposed constants ───────────────────────────────────────────────
  LatLng get defaultCenter => _defaultCenter;
  double get defaultZoom => _defaultZoom;
  double get minZoom => _minZoom;
  double get maxZoom => _maxZoom;

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }
}
