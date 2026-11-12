import 'dart:async';

import 'package:app_mobilicat/features/home/model/bike_station_model.dart';
import 'package:app_mobilicat/features/home/model/route_leg.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/bike_stations_api_service.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class MapViewModel extends ChangeNotifier {
  MapViewModel({
    StopsApiService? stopsApiService,
    BikeStationsApiService? bikeStationsApiService,
  }) : _ownsStopsApiService = stopsApiService == null,
       _stopsApiService = stopsApiService ?? StopsApiService(),
       _ownsBikeStationsApiService = bikeStationsApiService == null,
       _bikeStationsApiService =
           bikeStationsApiService ?? BikeStationsApiService(),
       _mapController = MapController() {
    unawaited(loadStops());
    unawaited(loadBikeStations());
  }

  final BikeStationsApiService _bikeStationsApiService;
  final bool _ownsBikeStationsApiService;

  List<BikeStation> _bikeStations = [];

  List<BikeStation> get bikeStations => List.unmodifiable(_bikeStations);

  bool _isLoadingBikeStations = false;
  bool get isLoadingBikeStations => _isLoadingBikeStations;
  bool _bikeStationsLoaded = false;

  String? _bikeStationsError;
  String? get bikeStationsError => _bikeStationsError;

  Future<void> loadBikeStations() async {
    if (_disposed ||
        !shouldShowMapPoints ||
        _isLoadingBikeStations ||
        _bikeStationsLoaded) {
      return;
    }

    _isLoadingBikeStations = true;
    _bikeStationsError = null;
    notifyListeners();

    try {
      final stations = await _bikeStationsApiService.fetchStations();

      if (_disposed) return;

      _bikeStations = stations;
      _bikeStationsLoaded = true;

      debugPrint(
        'Estacions de bicicletes carregades: '
        '${_bikeStations.length}',
      );
    } on Object catch (error, stackTrace) {
      if (_disposed) return;

      debugPrint('Error carregant estacions de bicicletes: $error');
      debugPrintStack(stackTrace: stackTrace);

      _bikeStationsError = error.toString();
      _bikeStations = [];
    } finally {
      if (!_disposed) {
        _isLoadingBikeStations = false;
        notifyListeners();
      }
    }
  }

  final StopsApiService _stopsApiService;
  final bool _ownsStopsApiService;
  final MapController _mapController;

  bool _disposed = false;

  MapController get mapController => _mapController;

  static const LatLng _defaultCenter = LatLng(41.3860, 2.1690);
  static const double _defaultZoom = 13.5;
  static const double _minZoom = 3;
  static const double _maxZoom = 18.5;
  static const double _zoomStep = 1;

  // Radi fix de cerca. El zoom mai no modifica quantes parades es mostren.
  static const double _searchRadiusMeters = 500;

  // Evita fer una petició per cada petit moviment del mapa.
  static const Duration _stopsReloadDelay = Duration(milliseconds: 350);

  static const double _minZoomToLoadStops = 15;

  bool get shouldShowMapPoints => _currentZoom >= _minZoomToLoadStops;

  double _currentZoom = _defaultZoom;
  double _currentRotation = 0;

  LatLng _lastMapCenter = _defaultCenter;

  double get currentZoom => _currentZoom;
  double get currentRotation => _currentRotation;
  bool get isRotated => _currentRotation.abs() > 0.5;

  List<RouteLeg> _activeLegs = [];
  List<LatLng> _activeLineStops = [];
  Color _activeLineColor = Colors.transparent;

  List<RouteLeg> get activeLegs => List.unmodifiable(_activeLegs);
  List<LatLng> get activeLineStops => List.unmodifiable(_activeLineStops);
  Color get activeLineColor => _activeLineColor;

  List<Stop> _stops = [];

  List<Stop> get stops => List.unmodifiable(_stops);

  bool _isLoadingStops = false;
  bool get isLoadingStops => _isLoadingStops;

  String? _stopsError;
  String? get stopsError => _stopsError;

  Timer? _stopsReloadTimer;

  // Cada petició té una versió. Les respostes antigues s'ignoren.
  int _stopsRequestVersion = 0;

  /// Carrega inicialment les parades al voltant de Barcelona.
  ///
  /// Les recàrregues posteriors utilitzen el centre i el zoom actuals.
  Future<void> loadStops() async {
    if (_disposed) return;

    if (_currentZoom < _minZoomToLoadStops) {
      ++_stopsRequestVersion;
      _stopsReloadTimer?.cancel();

      _stops = [];
      _isLoadingStops = false;
      _stopsError = null;
      notifyListeners();
      return;
    }

    var center = _defaultCenter;
    var zoom = _defaultZoom;

    try {
      final camera = _mapController.camera;
      center = camera.center;
      zoom = camera.zoom;
    } on Exception {
      // El mapa encara no està muntat: fem servir el centre inicial.
    }

    final requestVersion = ++_stopsRequestVersion;

    await _fetchStopsAt(
      center: center,
      zoom: zoom,
      requestVersion: requestVersion,
    );
  }

  /// Programa una recàrrega de parades per a la zona visible.
  ///
  /// El retard redueix les peticions quan l'usuari mou el mapa
  /// o canvia el zoom repetidament.
  void _scheduleStopsReload({required LatLng center, required double zoom}) {
    if (_disposed) return;

    _stopsReloadTimer?.cancel();

    // Invalida qualsevol petició anterior.
    final requestVersion = ++_stopsRequestVersion;

    if (zoom < _minZoomToLoadStops) {
      _stops = [];
      _isLoadingStops = false;
      _stopsError = null;
      notifyListeners();
      return;
    }

    _stopsReloadTimer = Timer(_stopsReloadDelay, () {
      if (_disposed || requestVersion != _stopsRequestVersion) {
        return;
      }

      unawaited(
        _fetchStopsAt(
          center: center,
          zoom: zoom,
          requestVersion: requestVersion,
        ),
      );
    });
  }

  Future<void> _fetchStopsAt({
    required LatLng center,
    required double zoom,
    required int requestVersion,
  }) async {
    if (_disposed || requestVersion != _stopsRequestVersion) return;

    _isLoadingStops = true;
    _stopsError = null;
    notifyListeners();

    try {
      // El radi és constant: fer zoom no amplia ni redueix la cerca.
      const radius = _searchRadiusMeters;

      debugPrint(
        'Carregant parades: '
        'lat=${center.latitude}, '
        'lon=${center.longitude}, '
        'radi=${radius.round()} m, '
        'zoom=$zoom',
      );

      final loadedStops = await _stopsApiService.fetchStops(
        latitude: center.latitude,
        longitude: center.longitude,
        radius: radius,
      );

      // Si l'usuari ha canviat de zona mentre esperàvem l'API,
      // no substituïm les parades actuals amb una resposta antiga.
      if (_disposed || requestVersion != _stopsRequestVersion) return;

      // Filtre local de seguretat: encara que el backend no apliqui el radi,
      // a la interfície només apareixen parades dins dels 500 metres.
      const distance = Distance();
      _stops = loadedStops.where((stop) {
        final stopPosition = LatLng(stop.latitude, stop.longitude);
        final distanceMeters = distance.as(
          LengthUnit.Meter,
          center,
          stopPosition,
        );
        return distanceMeters <= _searchRadiusMeters;
      }).toList();
      _stopsError = null;

      debugPrint(
        'Parades retornades per API: ${loadedStops.length}; '
        'parades dins del radi: ${_stops.length}',
      );
    } on Object catch (error, stackTrace) {
      if (_disposed || requestVersion != _stopsRequestVersion) return;

      debugPrint('Error carregant les parades: $error');
      debugPrintStack(stackTrace: stackTrace);

      _stopsError = error.toString();
      _stops = [];
    } finally {
      if (!_disposed && requestVersion == _stopsRequestVersion) {
        _isLoadingStops = false;
        notifyListeners();
      }
    }
  }

  /// Carrega el detall i les arribades reals d'una parada.
  ///
  /// Actualitza també la còpia de la parada que guarda el ViewModel.
  Future<Stop> loadStopDetails(Stop stop) async {
    if (_disposed) return stop;

    try {
      final detailedStop = await _stopsApiService.fetchStopWithDetails(stop);

      if (_disposed) return detailedStop;

      final index = _stops.indexWhere(
        (item) => item.id == stop.id && item.agencyId == stop.agencyId,
      );

      if (index != -1) {
        _stops[index] = detailedStop;
        notifyListeners();
      }

      return detailedStop;
    } catch (error, stackTrace) {
      debugPrint('Error carregant el detall de ${stop.name}: $error');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }

  /// Aplica el filtre de cerca de text.
  ///
  /// La proximitat geogràfica es limita a un radi fix de 500 metres.
  List<Stop> get filteredStops {
    Iterable<Stop> result = _stops;

    final query = _searchQuery.trim().toLowerCase();

    if (query.isNotEmpty) {
      result = result.where((stop) {
        return stop.name.toLowerCase().contains(query) ||
            stop.id.toLowerCase().contains(query) ||
            stop.lines.any((line) => line.toLowerCase().contains(query)) ||
            (stop.operatorName?.toLowerCase().contains(query) ?? false);
      });
    }

    return result.toList();
  }

  LatLng? _userLocation;
  LatLng? get userLocation => _userLocation;

  double? _userHeading;
  double? get userHeading => _userHeading;

  StreamSubscription<CompassEvent>? _compassSubscription;

  bool _isLoadingLocation = false;
  bool get isLoadingLocation => _isLoadingLocation;

  String _searchQuery = '';
  String get searchQuery => _searchQuery;

  void updateSearchQuery(String query) {
    if (_disposed || query == _searchQuery) return;

    _searchQuery = query;
    notifyListeners();
  }

  Color getLineColor(String line) {
    switch (line.trim().toUpperCase()) {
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

  void selectLine(RouteLeg lineLeg, String lineName, List<LatLng> stopPoints) {
    if (_disposed) return;

    _activeLineColor = getLineColor(lineName);

    final points = stopPoints.isNotEmpty ? stopPoints : lineLeg.points;

    _activeLegs = points.isEmpty
        ? []
        : [RouteLeg(mode: lineLeg.mode, points: List<LatLng>.of(points))];

    _activeLineStops = List<LatLng>.of(points);

    if (points.isNotEmpty) {
      try {
        final center = points[points.length ~/ 2];
        const zoom = 13.5;

        _mapController.move(center, zoom);

        // Actualitza les parades de la zona de la línia seleccionada.
        _lastMapCenter = center;
        _currentZoom = zoom;

        _scheduleStopsReload(center: center, zoom: zoom);
      } on Exception catch (error) {
        debugPrint('No s’ha pogut centrar el mapa a la línia: $error');
      }
    }

    notifyListeners();
  }

  void clearRoute() {
    if (_disposed) return;

    _activeLegs = [];
    _activeLineStops = [];
    _activeLineColor = Colors.transparent;

    notifyListeners();
  }

  Future<void> getUserCurrentLocation() async {
    if (_disposed || _isLoadingLocation) return;

    _isLoadingLocation = true;
    notifyListeners();

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();

      if (_disposed) return;

      if (!serviceEnabled) {
        debugPrint('Els serveis d’ubicació estan desactivats.');
        return;
      }

      var permission = await Geolocator.checkPermission();

      if (_disposed) return;

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();

        if (_disposed) return;

        if (permission == LocationPermission.denied) {
          debugPrint('Permís d’ubicació denegat.');
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint(
          'Permís d’ubicació denegat permanentment. '
          'Activa’l a la configuració del dispositiu.',
        );
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      if (_disposed) return;

      _userLocation = LatLng(position.latitude, position.longitude);

      const locationZoom = 15.0;

      try {
        _mapController.move(_userLocation!, locationZoom);

        _lastMapCenter = _userLocation!;
        _currentZoom = locationZoom;

        _scheduleStopsReload(center: _userLocation!, zoom: locationZoom);
      } on Exception catch (error) {
        debugPrint('No s’ha pogut centrar el mapa al GPS: $error');
      }

      await _compassSubscription?.cancel();

      if (_disposed) return;

      _compassSubscription = FlutterCompass.events?.listen(
        (event) {
          if (_disposed || event.heading == null) return;

          _userHeading = event.heading;
          notifyListeners();
        },
        onError: (Object error) {
          debugPrint('Error llegint la brúixola: $error');
        },
      );
    } on Exception catch (error) {
      if (!_disposed) {
        debugPrint('Error obtenint la ubicació o la brúixola: $error');
      }
    } finally {
      if (!_disposed) {
        _isLoadingLocation = false;
        notifyListeners();
      }
    }
  }

  /// S'executa quan l'usuari mou el mapa, fa zoom o el centra.
  void onMapEvent(MapEvent event) {
    if (_disposed) return;

    try {
      final camera = _mapController.camera;
      final center = camera.center;
      final zoom = camera.zoom;
      final rotation = camera.rotation;

      final centerChanged = center != _lastMapCenter;
      final zoomChanged = zoom != _currentZoom;
      final rotationChanged = rotation != _currentRotation;

      _currentZoom = zoom;

      if (centerChanged || zoomChanged) {
        _lastMapCenter = center;

        _scheduleStopsReload(center: center, zoom: zoom);

        // Les estacions només es carreguen quan el zoom és suficient.
        if (zoom >= _minZoomToLoadStops) {
          unawaited(loadBikeStations());
        }
      }

      if (rotationChanged) {
        _currentRotation = rotation;
      }

      if (centerChanged || zoomChanged || rotationChanged) {
        notifyListeners();
      }
    } on Exception catch (error) {
      debugPrint('No s’ha pogut actualitzar l’estat del mapa: $error');
    }
  }

  void zoomIn() {
    if (_disposed) return;

    final zoom = (_currentZoom + _zoomStep).clamp(_minZoom, _maxZoom);

    try {
      _mapController.move(_mapController.camera.center, zoom);
    } on Exception catch (error) {
      debugPrint('No s’ha pogut ampliar el mapa: $error');
    }

    _currentZoom = zoom;
    notifyListeners();
  }

  void zoomOut() {
    if (_disposed) return;

    final zoom = (_currentZoom - _zoomStep).clamp(_minZoom, _maxZoom);

    try {
      _mapController.move(_mapController.camera.center, zoom);
    } on Exception catch (error) {
      debugPrint('No s’ha pogut reduir el zoom: $error');
    }

    _currentZoom = zoom;
    notifyListeners();
  }

  void resetRotation() {
    if (_disposed) return;

    try {
      _mapController.rotate(0);
    } on Exception catch (error) {
      debugPrint('No s’ha pogut restablir la rotació: $error');
    }

    _currentRotation = 0;
    notifyListeners();
  }

  /// Centre visible del mapa (o l'últim conegut si encara no està muntat).
  LatLng get mapCenter {
    try {
      return _mapController.camera.center;
    } on Exception {
      return _lastMapCenter;
    }
  }

  /// Ajusta la càmera perquè tots els punts quedin visibles.
  ///
  /// [padding] deixa espai per als panells que tapen el mapa.
  void fitPoints(List<LatLng> points, {EdgeInsets padding = EdgeInsets.zero}) {
    if (_disposed || points.isEmpty) return;

    try {
      if (points.length == 1) {
        _mapController.move(points.first, 16);
      } else {
        _mapController.fitCamera(
          CameraFit.coordinates(
            coordinates: points,
            padding: padding,
            maxZoom: 17,
          ),
        );
      }
    } on Exception catch (error) {
      debugPrint('No s’ha pogut ajustar el mapa als punts: $error');
    }
  }

  LatLng get defaultCenter => _defaultCenter;
  double get defaultZoom => _defaultZoom;
  double get minZoom => _minZoom;
  double get maxZoom => _maxZoom;

  @override
  void dispose() {
    if (_disposed) return;

    _disposed = true;

    _stopsReloadTimer?.cancel();
    unawaited(_compassSubscription?.cancel());

    _mapController.dispose();

    if (_ownsStopsApiService) {
      _stopsApiService.dispose();
    }

    if (_ownsBikeStationsApiService) {
      _bikeStationsApiService.dispose();
    }

    super.dispose();
  }
}
