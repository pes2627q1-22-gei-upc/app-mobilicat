import 'dart:async';

import 'package:app_mobilicat/features/home/model/bike_station_model.dart';
import 'package:app_mobilicat/features/home/model/catalonia_region.dart';
import 'package:app_mobilicat/features/home/model/line_route.dart';
import 'package:app_mobilicat/features/home/model/map_fit.dart';
import 'package:app_mobilicat/features/home/model/route_leg.dart';
import 'package:app_mobilicat/features/home/model/stop_kind.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/model/stop_platforms.dart';
import 'package:app_mobilicat/features/home/services/bike_stations_api_service.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/incidents/model/transport_operator.dart';
import 'package:flutter/foundation.dart';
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
    unawaited(loadAgencies());
  }

  // ── Tipus de transport de les parades ─────────────────────────────────

  /// agencyId -> sourceId de l'operador (`tmb:tmb`, `fgc:fgc`...).
  Map<String, String> _agencySourceIds = const {};
  bool _agenciesLoaded = false;

  /// Carrega els operadors un sol cop per saber el tipus de cada parada.
  Future<void> loadAgencies() async {
    if (_disposed || _agenciesLoaded) return;

    try {
      final sourceIds = await _stopsApiService.fetchAgencySourceIds();
      if (_disposed) return;

      _agencySourceIds = sourceIds;
      _agenciesLoaded = true;
      // Fins ara no se sabia quines parades eren andens.
      _stops = groupPlatforms(_stops, stopKindOf);
      notifyListeners();
    } on Object catch (error) {
      // Sense operadors, les parades es mostren amb la icona genèrica.
      debugPrint('Error carregant els operadors: $error');
    }
  }

  /// Tipus de transport d'una parada (metro, bus, FGC, Rodalies...).
  StopKind stopKindOf(Stop stop) {
    return StopKind.classify(
      agencySourceId: _agencySourceIds[stop.agencyId],
      stopSourceId: stop.sourceId,
    );
  }

  /// Operador d'una parada, per enllaçar als seus canals de queixes.
  /// Null mentre no s'han carregat els operadors o si no el coneixem.
  TransportOperator? operatorOf(Stop stop) {
    return TransportOperator.fromSourceId(_agencySourceIds[stop.agencyId]);
  }

  final BikeStationsApiService _bikeStationsApiService;
  final bool _ownsBikeStationsApiService;

  List<BikeStation> _bikeStations = [];

  List<BikeStation> get bikeStations => List.unmodifiable(_bikeStations);

  bool _isLoadingBikeStations = false;
  bool get isLoadingBikeStations => _isLoadingBikeStations;
  bool _bikeStationsLoaded = false;
  DateTime? _bikeStationsLoadedAt;

  /// Les bicis disponibles canvien sovint: passat aquest temps, en moure el
  /// mapa es tornen a demanar.
  static const Duration bikeStationsMaxAge = Duration(minutes: 1);

  String? _bikeStationsError;
  String? get bikeStationsError => _bikeStationsError;

  bool get _bikeStationsStale {
    final loadedAt = _bikeStationsLoadedAt;
    return loadedAt == null ||
        DateTime.now().difference(loadedAt) >= bikeStationsMaxAge;
  }

  /// El mapa és la pestanya visible.
  bool _mapVisible = true;

  /// L'app és en primer pla.
  bool _appForeground = true;

  /// Temporitzador que refresca les estacions sense moure el mapa.
  Timer? _bikeRefreshTimer;

  bool get _bikeRefreshActive =>
      !_disposed && _mapVisible && _appForeground && shouldShowBikeStations;

  /// Indica si el mapa és a la pestanya visible. Mentre no ho és, les
  /// estacions no es refresquen; en tornar, es fa si estan caducades.
  void setMapVisible({required bool visible}) {
    if (_mapVisible == visible) return;
    _mapVisible = visible;
    _syncBikeRefresh();
  }

  /// Indica si l'app és en primer pla (vegeu [setMapVisible]).
  void setAppForeground({required bool foreground}) {
    if (_appForeground == foreground) return;
    _appForeground = foreground;
    _syncBikeRefresh();
  }

  void _syncBikeRefresh() {
    if (_bikeRefreshActive) {
      unawaited(loadBikeStations());
    } else {
      _bikeRefreshTimer?.cancel();
      _bikeRefreshTimer = null;
    }
  }

  /// Programa el pròxim refresc, [bikeStationsMaxAge] després de l'últim
  /// (així un tic mai cau just per sota del límit de caducitat). Després
  /// d'un intent de càrrega ([afterAttempt]) s'espera el temps sencer, també
  /// si ha fallat, per no insistir.
  void _scheduleBikeRefresh({bool afterAttempt = false}) {
    _bikeRefreshTimer?.cancel();
    _bikeRefreshTimer = null;
    if (!_bikeRefreshActive) return;

    final loadedAt = _bikeStationsLoadedAt;
    var delay = bikeStationsMaxAge;
    if (loadedAt != null && !afterAttempt) {
      final left = bikeStationsMaxAge - DateTime.now().difference(loadedAt);
      if (left < delay) delay = left;
    }
    if (delay < const Duration(seconds: 1)) delay = const Duration(seconds: 1);

    _bikeRefreshTimer = Timer(delay, () {
      _bikeRefreshTimer = null;
      if (_bikeRefreshActive) unawaited(loadBikeStations(force: true));
    });
  }

  /// Substitueix l'estació amb el mateix `stationId` i `agencyId` per una
  /// d'actualitzada (p. ex. la de la fitxa). Si la nova no té una posició
  /// vàlida, es manté la del mapa.
  void updateBikeStation(BikeStation fresh) {
    if (_disposed) return;
    final index = _bikeStations.indexWhere(
      (station) =>
          station.stationId == fresh.stationId &&
          station.agencyId == fresh.agencyId,
    );
    if (index < 0) return;

    final old = _bikeStations[index];
    final next = fresh.hasValidCoordinates
        ? fresh
        : fresh.copyWithLocation(old.latitude, old.longitude);
    _bikeStations = [..._bikeStations]..[index] = next;
    notifyListeners();
  }

  /// [force] ignora la caducitat (el temporitzador ja l'ha esperada).
  Future<void> loadBikeStations({bool force = false}) async {
    if (_disposed || !shouldShowBikeStations || _isLoadingBikeStations) {
      return;
    }
    if (!force && _bikeStationsLoaded && !_bikeStationsStale) {
      if (_bikeRefreshTimer == null) _scheduleBikeRefresh();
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
      _bikeStationsLoadedAt = DateTime.now();

      debugPrint(
        'Estacions de bicicletes carregades: '
        '${_bikeStations.length}',
      );
    } on Object catch (error, stackTrace) {
      if (_disposed) return;

      debugPrint('Error carregant estacions de bicicletes: $error');
      debugPrintStack(stackTrace: stackTrace);

      _bikeStationsError = error.toString();
      // Si ja n'hi havia, es mantenen les d'abans.
    } finally {
      if (!_disposed) {
        _isLoadingBikeStations = false;
        // Sense cap càrrega bona no hi ha res a refrescar: es torna a provar
        // en moure el mapa.
        if (_bikeStationsLoaded) _scheduleBikeRefresh(afterAttempt: true);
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

  // La cerca cobreix la zona visible, amb aquests límits (el backend accepta
  // com a màxim 5 km).
  static const double _minSearchRadiusMeters = 300;
  static const double _maxSearchRadiusMeters = 5000;

  // Es demana una mica més que la zona visible perquè moure poc el mapa no
  // obligui a tornar a demanar les parades.
  static const double _searchRadiusMargin = 1.5;

  // Evita fer una petició per cada petit moviment del mapa.
  static const Duration _stopsReloadDelay = Duration(milliseconds: 350);

  /// Espera abans de tornar a demanar les parades després d'un error.
  static const Duration stopsRetryDelay = Duration(seconds: 5);

  // Com a Google Maps: de lluny només es veuen les estacions de metro i tren;
  // els busos apareixen en apropar-s'hi (vegeu StopKind.minZoom).
  static const double _minZoomToLoadStops = 13;

  // Hi ha unes 500 estacions de Bicing: de més lluny taparien el mapa.
  static const double _minZoomForBikeStations = 15;

  bool get shouldShowMapPoints => _currentZoom >= _minZoomToLoadStops;

  bool get shouldShowBikeStations => _currentZoom >= _minZoomForBikeStations;

  /// Zona de la qual ja hi ha parades carregades.
  LatLng? _loadedCenter;
  double _loadedRadius = 0;

  /// Radi (en metres) que cobreix tota la zona visible des de [center].
  double _visibleRadiusMeters(LatLng center) {
    var radius = 1000.0;
    try {
      final bounds = _mapController.camera.visibleBounds;
      const distance = Distance();
      radius =
          [
                bounds.northEast,
                bounds.southWest,
                bounds.northWest,
                bounds.southEast,
              ]
              .map((corner) => distance.as(LengthUnit.Meter, center, corner))
              .reduce((a, b) => a > b ? a : b);
    } on Exception {
      // El mapa encara no està muntat: es fa servir el radi per defecte.
    }
    return radius.clamp(_minSearchRadiusMeters, _maxSearchRadiusMeters);
  }

  /// Si les parades ja carregades cobreixen la zona visible.
  bool _isAlreadyLoaded(LatLng center, double visibleRadius) {
    final loadedCenter = _loadedCenter;
    if (loadedCenter == null) return false;
    final offset = const Distance().as(LengthUnit.Meter, loadedCenter, center);
    return offset + visibleRadius <= _loadedRadius;
  }

  void _clearStops() {
    _stops = [];
    _loadedCenter = null;
    _loadedRadius = 0;
    _isLoadingStops = false;
    _stopsError = null;
  }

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

  /// Les parades carregades, amb una de sola per estació.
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

      _clearStops();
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
      radius: _searchRadiusFor(center),
      requestVersion: requestVersion,
    );
  }

  /// Radi a demanar: la zona visible més un marge, sense passar del màxim.
  double _searchRadiusFor(LatLng center) {
    final radius = _visibleRadiusMeters(center) * _searchRadiusMargin;
    return radius.clamp(_minSearchRadiusMeters, _maxSearchRadiusMeters);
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
      _clearStops();
      notifyListeners();
      return;
    }

    _stopsReloadTimer = Timer(_stopsReloadDelay, () {
      if (_disposed || requestVersion != _stopsRequestVersion) {
        return;
      }

      // Si la zona visible ja està carregada (p. ex. en apropar-se o moure
      // poc el mapa), no cal tornar a demanar-la.
      if (_isAlreadyLoaded(center, _visibleRadiusMeters(center))) {
        // La petició que hi havia en marxa ja no val.
        _isLoadingStops = false;
        return;
      }

      unawaited(
        _fetchStopsAt(
          center: center,
          zoom: zoom,
          radius: _searchRadiusFor(center),
          requestVersion: requestVersion,
        ),
      );
    });
  }

  Future<void> _fetchStopsAt({
    required LatLng center,
    required double zoom,
    required double radius,
    required int requestVersion,
  }) async {
    if (_disposed || requestVersion != _stopsRequestVersion) return;

    _isLoadingStops = true;
    _stopsError = null;
    notifyListeners();

    try {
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
      // a la interfície només apareixen parades dins del radi demanat.
      const distance = Distance();
      final inRadius = loadedStops.where((stop) {
        final stopPosition = LatLng(stop.latitude, stop.longitude);
        final distanceMeters = distance.as(
          LengthUnit.Meter,
          center,
          stopPosition,
        );
        return distanceMeters <= radius;
      });
      _stops = groupPlatforms(inRadius, stopKindOf);
      _loadedCenter = center;
      _loadedRadius = radius;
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
      // Es mantenen les parades que ja es veien i es torna a provar: sense
      // això, un error puntual les feia desaparèixer del mapa.
      _loadedCenter = null;
      _loadedRadius = 0;
      _stopsReloadTimer?.cancel();
      _stopsReloadTimer = Timer(stopsRetryDelay, () => unawaited(loadStops()));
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

  /// Dibuixa el recorregut d'una línia: el traçat amb el seu color i un
  /// cercle a cada parada. El mapa s'ajusta perquè es vegi sencer fora de
  /// [padding] (p. ex. la fitxa de la línia).
  ///
  /// El traçat real pot arribar quan ja es veuen les parades unides: llavors
  /// només canvia el dibuix, per no moure el mapa que l'usuari ja mira.
  void showLine(LineRoute line, {EdgeInsets padding = EdgeInsets.zero}) {
    if (_disposed) return;

    final path = line.path.length >= 2 ? line.path : line.stops;
    final alreadyShown =
        _activeLegs.isNotEmpty && listEquals(_activeLineStops, line.stops);

    _activeLineColor = line.color;
    _activeLegs = path.length < 2
        ? []
        : [RouteLeg(mode: line.mode, points: List<LatLng>.of(path))];
    _activeLineStops = List<LatLng>.of(line.stops);

    notifyListeners();

    if (!alreadyShown) {
      fitPoints([...path, ...line.stops], padding: padding);
    }
  }

  void clearRoute() {
    if (_disposed) return;

    _activeLegs = [];
    _activeLineStops = [];
    _activeLineColor = Colors.transparent;

    notifyListeners();
  }

  /// Localització en curs: qui la demana mentrestant espera la mateixa.
  Future<void>? _locating;

  /// Si l'usuari ha demanat la seva ubicació: el mapa hi va sempre.
  bool _locationRequested = false;

  /// Busca l'usuari (si cal, en demana el permís) i hi porta el mapa.
  Future<void> getUserCurrentLocation() {
    _locationRequested = true;
    return _startLocating();
  }

  /// En obrir l'app, porta el mapa on és l'usuari.
  ///
  /// Només si ja ha donat el permís d'ubicació: aquí no es demana. El mapa es
  /// queda on és si mentrestant s'ha mogut (l'usuari, un enllaç compartit...)
  /// o si l'usuari és fora de Catalunya, on no hi ha dades.
  Future<void> centerOnUserAtStart() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        return;
      }
    } on Object catch (error) {
      debugPrint('No s’ha pogut consultar el permís d’ubicació: $error');
      return;
    }
    if (_disposed || _userLocation != null || _locating != null) return;

    _locationRequested = false;
    await _startLocating();
  }

  Future<void> _startLocating() =>
      _locating ??= _locateUser().whenComplete(() => _locating = null);

  bool _shouldCenterOn(LatLng location) {
    if (_locationRequested) return true;
    if (!CataloniaRegion.contains(location)) return false;
    try {
      final camera = _mapController.camera;
      return camera.center == _defaultCenter && camera.zoom == _defaultZoom;
    } on Exception {
      return false;
    }
  }

  Future<void> _locateUser() async {
    if (_disposed) return;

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

      final location = LatLng(position.latitude, position.longitude);
      _userLocation = location;

      if (_shouldCenterOn(location)) _centerOnUser(location);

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

  void _centerOnUser(LatLng location) {
    const locationZoom = 15.0;

    try {
      _mapController.move(location, locationZoom);

      _lastMapCenter = location;
      _currentZoom = locationZoom;

      _scheduleStopsReload(center: location, zoom: locationZoom);
    } on Exception catch (error) {
      debugPrint('No s’ha pogut centrar el mapa al GPS: $error');
    }
  }

  /// S'executa quan l'usuari mou el mapa, fa zoom o el centra.
  void onMapEvent(MapEvent event) {
    if (_disposed) return;

    if (event is MapEventNonRotatedSizeChange) {
      _applyFit();
    } else if (event is MapEventWithMove && !_fitting) {
      // Algú ha mogut el mapa: ja no s'ha de tornar a ajustar.
      _lastFit = null;
    }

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
        if (zoom >= _minZoomForBikeStations) {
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
  ///
  /// Si després el mapa canvia de mida (p. ex. en amagar-se el teclat) i ningú
  /// l'ha mogut, es torna a ajustar.
  void fitPoints(List<LatLng> points, {EdgeInsets padding = EdgeInsets.zero}) {
    if (_disposed || points.isEmpty) return;

    _lastFit = (points: List.of(points), padding: padding);
    _applyFit();
  }

  ({List<LatLng> points, EdgeInsets padding})? _lastFit;
  bool _fitting = false;

  void _applyFit() {
    final fit = _lastFit;
    if (fit == null) return;
    final (:points, :padding) = fit;

    _fitting = true;
    try {
      if (points.length == 1) {
        _mapController.move(points.first, 16);
      } else {
        _mapController.fitCamera(
          CameraFit.coordinates(
            coordinates: points,
            padding: mapFitPadding(
              padding,
              _mapController.camera.nonRotatedSize,
            ),
            maxZoom: 17,
          ),
        );
      }
    } on Exception catch (error) {
      debugPrint('No s’ha pogut ajustar el mapa als punts: $error');
    } finally {
      _fitting = false;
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
    _bikeRefreshTimer?.cancel();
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
