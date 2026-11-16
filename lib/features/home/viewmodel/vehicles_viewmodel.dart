import 'dart:async';

import 'package:app_mobilicat/features/home/model/catalonia_region.dart';
import 'package:app_mobilicat/features/home/model/vehicle_model.dart';
import 'package:app_mobilicat/features/home/services/vehicles_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Estat dels vehicles en temps real que es mostren al mapa.
///
/// Consulta `GET /vehicles` periòdicament, calcula l'orientació de cada
/// vehicle a partir del seu moviment i resol el nom i el color de la línia
/// dels vehicles visibles.
class VehiclesViewModel extends ChangeNotifier {
  VehiclesViewModel({
    VehiclesApiService? apiService,
    this.refreshInterval = const Duration(seconds: 15),
    this._listenToAppLifecycle = true,
    DateTime Function()? clock,
  }) : _apiService = apiService ?? VehiclesApiService(),
       _ownsApiService = apiService == null,
       _clock = clock ?? DateTime.now;

  final VehiclesApiService _apiService;
  final bool _ownsApiService;
  final bool _listenToAppLifecycle;
  final DateTime Function() _clock;

  /// Cada quant es demanen les posicions al backend.
  final Duration refreshInterval;

  /// Per sota d'aquest zoom no es dibuixen vehicles (n'hi hauria massa).
  static const double minZoomToShowVehicles = 9;

  /// Una posició més antiga que això es mostra atenuada.
  static const Duration staleAfter = Duration(minutes: 3);

  /// Moviment mínim per recalcular l'orientació (evita soroll del GPS).
  static const double _minMetersForHeading = 15;

  /// Peticions de línies simultànies com a màxim.
  static const int _maxLineRequestsPerPass = 6;

  bool _disposed = false;
  bool _started = false;
  Timer? _pollTimer;
  AppLifecycleListener? _lifecycleListener;
  bool _appInForeground = true;
  int _requestVersion = 0;

  // ── Estat públic ──────────────────────────────────────────────────────

  bool _enabled = true;

  /// Si l'usuari vol veure els vehicles al mapa.
  bool get enabled => _enabled;

  Map<String, Vehicle> _vehicles = {};
  List<Vehicle> get vehicles => List.unmodifiable(_vehicles.values);

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _error;
  String? get error => _error;

  DateTime? _lastRefresh;
  DateTime? get lastRefresh => _lastRefresh;

  final Map<String, double> _headings = {};
  final Map<String, VehicleLine> _linesByRoute = {};
  final Map<String, String> _stopNames = {};
  final Map<String, String> _agencyNames = {};
  final Set<String> _requestedStops = {};
  final Set<String> _requestedAgencies = {};

  /// Orientació en graus (0 = nord) o null si encara no se sap.
  double? headingOf(Vehicle vehicle) =>
      vehicle.bearing ?? _headings[vehicle.key];

  VehicleLine? lineOf(Vehicle vehicle) {
    final routeId = vehicle.routeId;
    return routeId == null ? null : _linesByRoute[routeId];
  }

  String? stopNameOf(Vehicle vehicle) {
    final stopId = vehicle.currentStopId;
    return stopId == null
        ? null
        : _stopNames[_stopKey(vehicle.agencyId, stopId)];
  }

  String? agencyNameOf(Vehicle vehicle) => _agencyNames[vehicle.agencyId];

  bool isStale(Vehicle vehicle) =>
      _clock().difference(vehicle.updatedAt) > staleAfter;

  // ── Selecció i seguiment ──────────────────────────────────────────────

  String? _selectedKey;
  bool _following = false;

  Vehicle? get selectedVehicle =>
      _selectedKey == null ? null : _vehicles[_selectedKey];
  String? get selectedKey => _selectedKey;

  /// Si la càmera ha de seguir el vehicle seleccionat.
  bool get isFollowing => _following && selectedVehicle != null;

  void selectVehicle(Vehicle vehicle) {
    if (_disposed) return;
    if (_selectedKey != vehicle.key) _following = false;
    _selectedKey = vehicle.key;
    notifyListeners();

    unawaited(_resolveLines([vehicle], force: true));
    unawaited(_resolveAgencyName(vehicle.agencyId));
  }

  void clearSelection() {
    if (_disposed || _selectedKey == null) return;
    _selectedKey = null;
    _following = false;
    notifyListeners();
  }

  void toggleFollowing() {
    if (_disposed || selectedVehicle == null) return;
    _following = !_following;
    notifyListeners();
  }

  void stopFollowing() {
    if (_disposed || !_following) return;
    _following = false;
    notifyListeners();
  }

  // ── Zona visible ──────────────────────────────────────────────────────

  LatLngBounds? _visibleBounds;
  double _zoom = 0;
  Timer? _viewportTimer;

  /// Vehicles dins de la zona visible, si el zoom ho permet.
  List<Vehicle> get visibleVehicles {
    final bounds = _visibleBounds;
    if (!_enabled || bounds == null || _zoom < minZoomToShowVehicles) {
      return const [];
    }
    return _vehicles.values
        .where((vehicle) => bounds.contains(vehicle.position))
        .toList();
  }

  /// La pantalla del mapa informa de la zona visible quan es mou.
  void updateViewport(LatLngBounds bounds, double zoom) {
    if (_disposed) return;
    _visibleBounds = bounds;
    _zoom = zoom;

    // Esperem que el mapa s'aturi abans de demanar les línies.
    _viewportTimer?.cancel();
    _viewportTimer = Timer(const Duration(milliseconds: 500), () {
      unawaited(_resolveLines(visibleVehicles));
    });
  }

  // ── Cicle de vida ─────────────────────────────────────────────────────

  /// Comença a consultar els vehicles periòdicament.
  void start() {
    if (_disposed || _started) return;
    _started = true;

    if (_listenToAppLifecycle) {
      _lifecycleListener = AppLifecycleListener(
        onHide: () {
          _appInForeground = false;
          _pollTimer?.cancel();
        },
        onShow: () {
          _appInForeground = true;
          _restartPolling();
        },
      );
    }

    _restartPolling();
  }

  void setEnabled({required bool enabled}) {
    if (_disposed || enabled == _enabled) return;
    _enabled = enabled;

    if (!enabled) {
      _selectedKey = null;
      _following = false;
    }

    notifyListeners();
    _restartPolling();
  }

  void toggleEnabled() => setEnabled(enabled: !_enabled);

  void _restartPolling() {
    _pollTimer?.cancel();
    if (_disposed || !_started || !_enabled || !_appInForeground) return;

    unawaited(refresh());
    _pollTimer = Timer.periodic(refreshInterval, (_) => unawaited(refresh()));
  }

  /// Demana les posicions actuals al backend.
  Future<void> refresh() async {
    if (_disposed || !_enabled) return;

    final version = ++_requestVersion;
    // Sense notificar: evita redibuixar el mapa a cada consulta.
    _isLoading = true;

    try {
      final loaded = await _apiService.fetchVehicles();
      if (_disposed || version != _requestVersion) return;

      _applyVehicles(loaded);
      _error = null;
      _lastRefresh = _clock();
    } on Object catch (error) {
      if (_disposed || version != _requestVersion) return;
      // Mantenim les últimes posicions conegudes: és millor que un mapa buit.
      debugPrint('Error carregant els vehicles en temps real: $error');
      _error = 'No s’han pogut actualitzar els vehicles.';
    } finally {
      if (!_disposed && version == _requestVersion) {
        _isLoading = false;
        notifyListeners();
      }
    }

    if (_disposed) return;
    unawaited(_resolveLines(visibleVehicles));

    // El vehicle seleccionat pot haver arribat a una parada nova: cal el seu
    // nom per a la targeta.
    final selected = selectedVehicle;
    if (selected != null) unawaited(_resolveLines([selected], force: true));
  }

  void _applyVehicles(List<Vehicle> loaded) {
    const distance = Distance();
    final next = <String, Vehicle>{};

    for (final vehicle in loaded) {
      // Renfe envia els trens de tot l'Estat: només ens interessa Catalunya.
      if (!CataloniaRegion.contains(vehicle.position)) continue;

      next[vehicle.key] = vehicle;

      final previous = _vehicles[vehicle.key];
      if (previous == null || vehicle.bearing != null) continue;

      final moved = distance.as(
        LengthUnit.Meter,
        previous.position,
        vehicle.position,
      );
      if (moved >= _minMetersForHeading) {
        final bearing = distance.bearing(previous.position, vehicle.position);
        _headings[vehicle.key] = (bearing + 360) % 360;
      }
    }

    _headings.removeWhere((key, _) => !next.containsKey(key));
    _vehicles = next;

    // El vehicle seleccionat ha deixat d'estar en servei.
    if (_selectedKey != null && !next.containsKey(_selectedKey)) {
      _selectedKey = null;
      _following = false;
    }
  }

  // ── Línies i noms ─────────────────────────────────────────────────────

  static String _stopKey(String agencyId, String stopId) => '$agencyId/$stopId';

  /// Resol la línia de cada vehicle consultant la seva parada actual.
  ///
  /// Una sola parada retorna totes les línies que hi passen, de manera que
  /// sovint també resol la línia d'altres vehicles.
  Future<void> _resolveLines(
    Iterable<Vehicle> candidates, {
    bool force = false,
  }) async {
    if (_disposed) return;

    final pending = <String, (String, String)>{};
    for (final vehicle in candidates) {
      final routeId = vehicle.routeId;
      final stopId = vehicle.currentStopId;
      if (stopId == null) continue;

      final stopKey = _stopKey(vehicle.agencyId, stopId);
      final needsLine = routeId != null && !_linesByRoute.containsKey(routeId);
      final needsStopName = force && !_stopNames.containsKey(stopKey);
      if (!needsLine && !needsStopName) continue;
      if (_requestedStops.contains(stopKey)) continue;

      pending[stopKey] = (vehicle.agencyId, stopId);
      if (pending.length >= _maxLineRequestsPerPass) break;
    }

    if (pending.isEmpty) return;
    _requestedStops.addAll(pending.keys);

    final results = await Future.wait(
      pending.entries.map((entry) async {
        final (agencyId, stopId) = entry.value;
        try {
          return (
            entry.key,
            await _apiService.fetchStopLines(agencyId, stopId),
          );
        } on Object catch (error) {
          debugPrint('No s’han pogut carregar les línies de $stopId: $error');
          // Es podrà tornar a provar en una altra passada.
          _requestedStops.remove(entry.key);
          return null;
        }
      }),
    );

    if (_disposed) return;

    var changed = false;
    for (final result in results) {
      if (result == null) continue;
      final (stopKey, info) = result;

      final stopName = info.stopName;
      if (stopName != null) {
        _stopNames[stopKey] = stopName;
        changed = true;
      }
      for (final line in info.lines) {
        _linesByRoute[line.routeId] = line;
        changed = true;
      }
    }

    if (changed) notifyListeners();
  }

  Future<void> _resolveAgencyName(String agencyId) async {
    if (_disposed || !_requestedAgencies.add(agencyId)) return;

    try {
      final name = await _apiService.fetchAgencyName(agencyId);
      if (_disposed || name == null) return;
      _agencyNames[agencyId] = name;
      notifyListeners();
    } on Object catch (error) {
      _requestedAgencies.remove(agencyId);
      debugPrint('No s’ha pogut carregar l’operador $agencyId: $error');
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;

    _pollTimer?.cancel();
    _viewportTimer?.cancel();
    _lifecycleListener?.dispose();

    if (_ownsApiService) _apiService.dispose();

    super.dispose();
  }
}
