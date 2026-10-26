import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// ViewModel for the Map screen (Home).
///
/// Manages map state: center position, zoom, rotation,
/// and the user's search query following MVVM architecture.
class MapViewModel extends ChangeNotifier {
  MapViewModel() : _mapController = MapController();

  final MapController _mapController;

  /// Map controller for programmatic map interactions.
  MapController get mapController => _mapController;

  // ── Map state ───────────────────────────────────────────────────────
  /// Default center located in Barcelona's Eixample district.
  static const LatLng _defaultCenter = LatLng(41.3895, 2.1645);

  /// Default zoom clearly showing the Eixample street grid.
  static const double _defaultZoom = 15.2;
  static const double _minZoom = 3;
  static const double _maxZoom = 18.5;
  static const double _zoomStep = 1;

  double _currentZoom = _defaultZoom;
  double _currentRotation = 0;

  /// Current map zoom level.
  double get currentZoom => _currentZoom;

  /// Current map rotation angle in degrees.
  double get currentRotation => _currentRotation;

  /// Whether the map is currently rotated relative to North.
  bool get isRotated => _currentRotation.abs() > 0.5;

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

  /// Increases zoom level by one step.
  void zoomIn() {
    final targetZoom = (_currentZoom + _zoomStep).clamp(_minZoom, _maxZoom);
    try {
      _mapController.move(_mapController.camera.center, targetZoom);
    } on Exception catch (_) {
      // Controller may not be attached to a rendered FlutterMap yet.
    }
    _currentZoom = targetZoom;
    notifyListeners();
  }

  /// Decreases zoom level by one step.
  void zoomOut() {
    final targetZoom = (_currentZoom - _zoomStep).clamp(_minZoom, _maxZoom);
    try {
      _mapController.move(_mapController.camera.center, targetZoom);
    } on Exception catch (_) {
      // Controller may not be attached to a rendered FlutterMap yet.
    }
    _currentZoom = targetZoom;
    notifyListeners();
  }

  /// Resets map rotation to 0° (North facing up).
  void resetRotation() {
    try {
      _mapController.rotate(0);
    } on Exception catch (_) {
      // Controller may not be attached to a rendered FlutterMap yet.
    }
    _currentRotation = 0;
    notifyListeners();
  }

  // ── Search ──────────────────────────────────────────────────────────
  String _searchQuery = '';

  /// Current search input text.
  String get searchQuery => _searchQuery;

  /// Updates search query text.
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
