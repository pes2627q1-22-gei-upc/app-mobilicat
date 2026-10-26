import 'package:app_mobilicat/features/home/model/route_leg.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'dart:async';

class MapViewModel extends ChangeNotifier {
  MapViewModel({StopsApiService? stopsApiService})
      : _stopsApiService = stopsApiService ?? StopsApiService(),
        _mapController = MapController() {
    unawaited(loadStops());
  }

  final StopsApiService _stopsApiService;
  final MapController _mapController;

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

  // Active route state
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

  LatLng get defaultCenter => _defaultCenter;
  double get defaultZoom => _defaultZoom;
  double get minZoom => _minZoom;
  double get maxZoom => _maxZoom;

  @override
  void dispose() {
    _mapController.dispose();
    _stopsApiService.dispose();
    super.dispose();
  }
}
