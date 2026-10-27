import 'package:app_mobilicat/features/home/model/route_leg.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:app_mobilicat/features/home/model/route_leg.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'dart:async';

/// ViewModel for the Map screen (Home).
///
/// Manages map state: center position, zoom, rotation,
/// active routes/lines, stops, geolocation, and search query following MVVM architecture.
class MapViewModel extends ChangeNotifier {
  MapViewModel({StopsApiService? stopsApiService})
      : _stopsApiService = stopsApiService ?? StopsApiService(),
        _mapController = MapController() {
    unawaited(loadStops());
  }

  final StopsApiService _stopsApiService;
  final MapController _mapController;

  /// Map controller for programmatic map interactions.
  MapController get mapController => _mapController;

  // Map state
  static const LatLng _defaultCenter = LatLng(41.3860, 2.1690);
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

  // Stops loaded from the backend
  List<Stop> _stops = [];
  List<Stop> get stops => List.unmodifiable(_stops);

  bool _isLoadingStops = false;
  bool get isLoadingStops => _isLoadingStops;

  String? _stopsError;
  String? get stopsError => _stopsError;

  Future<void> loadStops() async {
    _isLoadingStops = true;
    _stopsError = null;
    notifyListeners();

    try {
      _stops = await _stopsApiService.fetchStops();
    } catch (e) {
      _stopsError = e.toString();
      _stops = [];
    } finally {
      _isLoadingStops = false;
      notifyListeners();
    }
  }

  // Official line colors
  /// Retorna només les parades properes segons el radi i el nivell de zoom (US #60)
  List<Stop> get filteredStops {
    // 1. Si el zoom és massa baix (massa allunyats), no mostrem parades
    if (_currentZoom < 13.0) {
      return [];
    }

    // 2. Si tenim la ubicació de l'usuari, filtrem per un radi màxim (ex. 4000 metres / 4 km)
    if (_userLocation != null) {
      const double maxRadiusMeters = 4000.0;
      const distanceCalculator = Distance();

      return _stops.where((stop) {
        final stopPoint = LatLng(stop.latitude, stop.longitude);
        final distanceInMeters = distanceCalculator.as(
          LengthUnit.Meter,
          _userLocation!,
          stopPoint,
        );
        return distanceInMeters <= maxRadiusMeters;
      }).toList();
    }

    // 3. Si no hi ha GPS actiu però el zoom és correcte, retornem les parades
    return _stops;
  }

  // ── Geolocation State (US #60) ─────────────────────────────────────
  LatLng? _userLocation;
  LatLng? get userLocation => _userLocation;

  bool _isLoadingLocation = false;
  bool get isLoadingLocation => _isLoadingLocation;

  /// Colors for official Catalan transport lines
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

  // Route selection
  void selectLine(
    RouteLeg lineLeg,
    String lineName,
    List<LatLng> stopPoints,
  ) {
  /// Mock Data Loading (Backend simulation with L3, L1, L5)
  void _loadStops() {
    final mockBackendJson = <Map<String, dynamic>>[
      {
        'id': 'METRO_L3_CAT',
        'name': 'Plaça Catalunya',
        'latitude': 41.3860,
        'longitude': 2.1690,
        'transportType': 'metro',
        'operatorName': 'TMB Metro',
        'zone': 'Zona 1',
        'isFavorite': true,
        'lines': ['L3', 'L1', 'L5'],
        'lineRoutes': {
          'L3': [
            {'lat': 41.3751, 'lng': 2.1491},
            {'lat': 41.3758, 'lng': 2.1589},
            {'lat': 41.3790, 'lng': 2.1718},
            {'lat': 41.3811, 'lng': 2.1732},
            {'lat': 41.3860, 'lng': 2.1690},
            {'lat': 41.3918, 'lng': 2.1648},
            {'lat': 41.3992, 'lng': 2.1581},
          ],
          'L5': [
            {'lat': 41.3730, 'lng': 2.0730},
            {'lat': 41.3770, 'lng': 2.1150},
            {'lat': 41.3820, 'lng': 2.1400},
            {'lat': 41.3860, 'lng': 2.1690},
            {'lat': 41.4110, 'lng': 2.1730},
            {'lat': 41.4330, 'lng': 2.1480},
          ],
        },
        'lineStopPoints': {
          'L3': [
            {'lat': 41.3751, 'lng': 2.1491},
            {'lat': 41.3758, 'lng': 2.1589},
            {'lat': 41.3790, 'lng': 2.1718},
            {'lat': 41.3811, 'lng': 2.1732},
            {'lat': 41.3860, 'lng': 2.1690},
            {'lat': 41.3918, 'lng': 2.1648},
            {'lat': 41.3992, 'lng': 2.1581},
          ],
          'L5': [
            {'lat': 41.3730, 'lng': 2.0730},
            {'lat': 41.3770, 'lng': 2.1150},
            {'lat': 41.3820, 'lng': 2.1400},
            {'lat': 41.3860, 'lng': 2.1690},
            {'lat': 41.4110, 'lng': 2.1730},
            {'lat': 41.4330, 'lng': 2.1480},
          ],
        },
        'lineDirections': {
          'L5': [
            {
              'destinationName': "Vall d'Hebron",
              'stopNames': [
                'Cornellà Centre', 'Gavarra', 'Sant Ildefons', 'Can Boixeres',
                'Pubilla Cases', 'Ernest Lluch', 'Collblanc', 'Badal', 'Plaça de Sants',
                'Sants Estació', 'Entença', 'Hospital Clínic', 'Diagonal', 'Verdaguer',
                'Sagrada Família', 'Camp de l\'Arpa', 'La Sagrera', 'Congrés',
                'Maragall', 'Vilapicina', 'Virrei Amat', 'Lluminyà', 'Vall d\'Hebron'
              ],
            },
            {
              'destinationName': 'Cornellà Centre',
              'stopNames': [
                'Vall d\'Hebron', 'Lluminyà', 'Virrei Amat', 'Vilapicina', 'Maragall',
                'Congrés', 'La Sagrera', 'Camp de l\'Arpa', 'Sagrada Família',
                'Verdaguer', 'Diagonal', 'Hospital Clínic', 'Entença', 'Sants Estació',
                'Plaça de Sants', 'Badal', 'Collblanc', 'Ernest Lluch', 'Pubilla Cases',
                'Can Boixeres', 'Sant Ildefons', 'Gavarra', 'Cornellà Centre'
              ],
            },
          ],
        },
        'arrivals': [
          {
            'line': 'L5',
            'destination': 'Vall d\'Hebron',
            'scheduledTime': '08:28',
            'minutesLeft': 3,
            'platform': 'Andana 1',
            'isConfirmedByUsers': true,
            'confirmedUserCount': 12,
            'confidenceLevel': 'alta',
          },
          {
            'line': 'L3',
            'destination': 'Trinitat Nova',
            'scheduledTime': '08:31',
            'minutesLeft': 6,
            'platform': 'Andana 2',
            'isConfirmedByUsers': false,
            'confidenceLevel': 'mitjana',
          },
        ],
        'linePunctualityList': [
          {
            'line': 'L5',
            'days': [
              {'dayLabel': 'dl', 'percentage': 95, 'isWarning': false},
              {'dayLabel': 'dt', 'percentage': 91, 'isWarning': false},
              {'dayLabel': 'dc', 'percentage': 88, 'isWarning': false},
              {'dayLabel': 'dj', 'percentage': 96, 'isWarning': false},
              {'dayLabel': 'dv', 'percentage': 90, 'isWarning': false},
            ],
          },
        ],
      },
    ];

    _stops = mockBackendJson.map(Stop.fromJson).toList();
  }

  /// Selects a line/route to display on the map
  void selectLine(RouteLeg lineLeg, String lineName, List<LatLng> stopPoints) {
    _activeLineColor = getLineColor(lineName);

    if (stopPoints.isNotEmpty) {
      _activeLegs = [
        RouteLeg(mode: lineLeg.mode, points: stopPoints),
      ];
      _activeLineStops = stopPoints;
      _mapController.move(
        stopPoints[stopPoints.length ~/ 2],
        13.5,
      );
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

  /// Gets the user's current GPS location (US #60)
  Future<void> getUserCurrentLocation() async {
    _isLoadingLocation = true;
    notifyListeners();

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _isLoadingLocation = false;
        notifyListeners();
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _isLoadingLocation = false;
          notifyListeners();
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _isLoadingLocation = false;
        notifyListeners();
        return;
      }

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      _userLocation = LatLng(position.latitude, position.longitude);
      _mapController.move(_userLocation!, 15.0);
    } catch (e) {
      debugPrint('Error getting location: $e');
    } finally {
      _isLoadingLocation = false;
      notifyListeners();
    }
  }

  /// Updates state based on map camera events.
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
    final targetZoom =
        (_currentZoom + _zoomStep).clamp(_minZoom, _maxZoom);

    try {
      _mapController.move(_mapController.camera.center, targetZoom);
    } on Exception catch (_) {}
    _currentZoom = targetZoom;
    notifyListeners();
  }

  void zoomOut() {
    final targetZoom =
        (_currentZoom - _zoomStep).clamp(_minZoom, _maxZoom);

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
