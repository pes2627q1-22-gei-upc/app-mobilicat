import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:app_mobilicat/features/routes/model/favourite_station.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_lines_store.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_stations_store.dart';
import 'package:flutter/foundation.dart';

/// Estat de les sortides d'una parada desada.
enum DeparturesStatus { loading, loaded, failed }

@immutable
class StopDepartures {
  const StopDepartures(this.status, [this.arrivals = const []]);

  static const loading = StopDepartures(DeparturesStatus.loading);

  final DeparturesStatus status;

  /// Les properes sortides (les primeres, ja filtrades i ordenades).
  final List<LineArrival> arrivals;
}

/// La llista de desats (parades i línies) amb les properes sortides de cada
/// parada. Les parades i les línies són a les botigues, que segueixen sent la
/// font de veritat; aquí només hi ha el que cal per mostrar-les.
class FavouritesViewModel extends ChangeNotifier {
  FavouritesViewModel({
    FavouriteStationsStore? stations,
    FavouriteLinesStore? lines,
    StopsApiService? stopsApi,
    SessionService? session,
    this.refreshInterval = const Duration(seconds: 30),
    this.maxConcurrentRequests = 3,
    this.departuresPerStop = 3,
  }) : _stations = stations ?? FavouriteStationsStore.instance,
       _lines = lines ?? FavouriteLinesStore.instance,
       _stopsApi = stopsApi ?? StopsApiService(),
       _ownsStopsApi = stopsApi == null,
       _session = session ?? SessionService.instance {
    _wasSignedIn = _session.isSignedIn;
    _userId = _session.userId;
    _session.addListener(_onSessionChanged);
    _stations.addListener(_onStoresChanged);
    _lines.addListener(_onStoresChanged);
  }

  /// Cada quant es tornen a demanar les sortides mentre la pantalla es veu.
  final Duration refreshInterval;
  final int maxConcurrentRequests;
  final int departuresPerStop;

  final FavouriteStationsStore _stations;
  final FavouriteLinesStore _lines;
  final StopsApiService _stopsApi;
  final bool _ownsStopsApi;
  final SessionService _session;

  late bool _wasSignedIn;
  String? _userId;
  bool _disposed = false;
  bool _visible = false;
  bool _loading = false;
  Timer? _timer;

  /// Canvia amb cada canvi de compte i amb cada recàrrega completa: les
  /// respostes d'abans ja no són vàlides.
  int _epoch = 0;
  int _requestCounter = 0;

  /// Parada -> número de la petició de sortides que hi ha en curs.
  final Map<String, int> _active = {};
  final Map<String, StopDepartures> _departures = {};

  /// Parades resoltes amb el detall de l'API (línies i colors); es guarden
  /// perquè les actualitzacions només hagin de demanar les sortides.
  final Map<String, Stop> _resolved = {};

  bool get isSignedIn => _session.isSignedIn;

  /// S'està fent la primera càrrega (o un reintent) de les dues llistes.
  bool get isLoading => _loading;

  /// Les parades no s'han pogut carregar (no vol dir que n'hi hagi 0).
  bool get stationsFailed => isSignedIn && _stations.loadFailed;

  /// Les línies no s'han pogut llegir.
  bool get linesFailed => isSignedIn && _lines.loadFailed;

  List<FavouriteStation> get stations =>
      isSignedIn ? _stations.stations : const [];

  List<FavouriteLine> get lines => isSignedIn ? _lines.lines : const [];

  bool get isEmpty => stations.isEmpty && lines.isEmpty;

  bool isStationPending(String stationId) => _stations.isPending(stationId);

  bool isLinePending(FavouriteLine line) =>
      _lines.isPending(line.agencyId, line.routeId);

  /// Les sortides d'una parada; només n'hi ha per a parades amb operador.
  StopDepartures? departuresOf(String stationId) => _departures[stationId];

  /// Si la parada pot tenir sortides: no és d'bicicletes i té operador.
  bool hasDepartures(FavouriteStation station) =>
      !station.isBikeStation && _hasAgency(station);

  /// La parada per obrir-la al mapa, o null si no es pot resoldre.
  ///
  /// L'API (`FavouriteStationResponseDto`) sempre envia `agencyId` i `geom`,
  /// i amb l'operador n'hi ha prou per demanar el detall a
  /// `/stops/{agencyId}/{stopId}`. Sense operador no hi ha cap endpoint per
  /// trobar una parada només per l'id.
  Stop? stopFor(FavouriteStation station) {
    if (station.isBikeStation) return null;
    final cached = _resolved[station.stationId];
    if (cached != null) return cached;
    final point = station.point;
    if (!_hasAgency(station) || point == null) return null;
    return _baseStop(station, point.latitude, point.longitude);
  }

  bool _hasAgency(FavouriteStation station) {
    final agencyId = station.agencyId;
    return agencyId != null && agencyId.isNotEmpty;
  }

  Stop _baseStop(FavouriteStation station, double latitude, double longitude) {
    final realName = station.stationName?.trim();
    return Stop(
      id: station.stationId,
      name: realName == null || realName.isEmpty ? station.name : realName,
      latitude: latitude,
      longitude: longitude,
      agencyId: station.agencyId,
    );
  }

  // ── Càrrega ──────────────────────────────────────────────────────────

  /// Carrega les dues llistes (sense tornar a demanar les que ja hi són) i
  /// les sortides. També serveix per tornar-ho a provar després d'un error.
  Future<void> load() => _load(force: false);

  /// Gest de refrescar: torna a demanar les parades i les sortides.
  Future<void> refresh() => _load(force: true);

  Future<void> _load({required bool force}) async {
    if (!isSignedIn) {
      _notify();
      return;
    }
    final epoch = ++_epoch;
    // El que hi havia en curs és d'abans: ja no compta.
    _active.clear();
    _loading = true;
    _notify();

    try {
      await Future.wait([
        _stations.load(force: force || _stations.loadFailed),
        _lines.load(),
      ]);
    } on Object catch (error) {
      debugPrint('No s’han pogut carregar els desats: $error');
    }
    if (_disposed || epoch != _epoch) return;

    _loading = false;
    _syncDepartures();
    _notify();
    await _loadDepartures(_departureTargets(), epoch);
  }

  List<FavouriteStation> _departureTargets() => [
    for (final station in stations)
      if (hasDepartures(station)) station,
  ];

  /// Quan les botigues canvien (desar o treure parades, recarregar), posa les
  /// parades noves en càrrega i oblida les que ja no hi són.
  void _onStoresChanged() {
    if (_disposed) return;
    if (!_loading) {
      final fresh = _syncDepartures();
      if (fresh.isNotEmpty) {
        unawaited(_loadDepartures(fresh, _epoch));
      }
    }
    _notify();
  }

  /// Ajusta [_departures] a les parades actuals. Retorna les parades noves.
  List<FavouriteStation> _syncDepartures() {
    final targets = _departureTargets();
    final ids = {for (final station in targets) station.stationId};
    _departures.removeWhere((id, _) => !ids.contains(id));
    _active.removeWhere((id, _) => !ids.contains(id));

    final fresh = <FavouriteStation>[];
    for (final station in targets) {
      if (_departures.containsKey(station.stationId)) continue;
      _departures[station.stationId] = StopDepartures.loading;
      fresh.add(station);
    }
    return fresh;
  }

  void _onSessionChanged() {
    final signedIn = _session.isSignedIn;
    final userId = _session.userId;
    if (signedIn == _wasSignedIn && userId == _userId) return;
    _wasSignedIn = signedIn;
    _userId = userId;

    // El que s'estigui carregant era d'un altre compte.
    _epoch++;
    _active.clear();
    _departures.clear();
    _resolved.clear();
    _loading = false;
    _notify();
    if (signedIn) unawaited(load());
  }

  // ── Sortides ─────────────────────────────────────────────────────────

  /// Demana les sortides de [targets], com a molt [maxConcurrentRequests] a
  /// la vegada. Cada parada és independent: si una falla, les altres segueixen.
  Future<void> _loadDepartures(
    List<FavouriteStation> targets,
    int epoch,
  ) async {
    final queue = [
      for (final station in targets)
        if (!_active.containsKey(station.stationId)) station,
    ];
    if (queue.isEmpty) return;

    Future<void> worker() async {
      while (queue.isNotEmpty) {
        await _loadStopDepartures(queue.removeAt(0), epoch);
      }
    }

    final workers = maxConcurrentRequests < queue.length
        ? maxConcurrentRequests
        : queue.length;
    await Future.wait([for (var i = 0; i < workers; i++) worker()]);
  }

  Future<void> _loadStopDepartures(FavouriteStation station, int epoch) async {
    final id = station.stationId;
    final request = ++_requestCounter;
    if (_disposed || epoch != _epoch || !_departures.containsKey(id)) return;
    _active[id] = request;

    bool isCurrent() => !_disposed && epoch == _epoch && _active[id] == request;

    try {
      final cached = _resolved[id];
      final List<LineArrival> arrivals;
      if (cached != null) {
        arrivals = await _stopsApi.fetchArrivalsForStop(cached);
      } else {
        final detailed = await _fetchDetailed(station);
        if (isCurrent()) {
          _resolved[id] = detailed.copyWith(arrivals: const []);
        }
        arrivals = detailed.arrivals;
      }
      if (!isCurrent()) return;
      _departures[id] = StopDepartures(
        DeparturesStatus.loaded,
        _nextOnes(arrivals),
      );
    } on Object catch (error) {
      debugPrint(
        'No s’han pogut carregar les sortides de ${station.name}: '
        '$error',
      );
      if (!isCurrent()) return;
      // Si ja n'hi havia, es mantenen les últimes conegudes.
      final previous = _departures[id];
      _departures[id] =
          previous != null && previous.status == DeparturesStatus.loaded
          ? previous
          : const StopDepartures(DeparturesStatus.failed);
    } finally {
      if (_active[id] == request) _active.remove(id);
    }
    _notify();
  }

  /// El detall de la parada (línies, colors, coordenades) amb les sortides.
  Future<Stop> _fetchDetailed(FavouriteStation station) async {
    final id = station.stationId;
    final agencyId = station.agencyId!;
    final point = station.point;
    final details = await _stopsApi.fetchStopDetails(agencyId, id);
    final stop = Stop.fromJson({
      ...details,
      'stopId': id,
      'agencyId': agencyId,
      'stopName': details['stopName'] ?? _baseStop(station, 0, 0).name,
      if (details['geom'] == null && point != null)
        'geom': {
          'type': 'Point',
          'coordinates': [point.longitude, point.latitude],
        },
    });
    // La parada desada pot ser només un dels andens de l'estació.
    final whole = await _stopsApi.fetchStation(stop);
    if (whole.platformIds.isNotEmpty) {
      return await _stopsApi.fetchStopWithDetails(whole);
    }
    final arrivals = await _stopsApi.fetchArrivalsForStop(stop);
    return stop.copyWith(arrivals: arrivals);
  }

  /// Les properes sortides: només les que passen per la parada, per ordre
  /// d'hora.
  List<LineArrival> _nextOnes(List<LineArrival> arrivals) {
    final valid = [
      for (final arrival in arrivals)
        if (arrival.status == DepartureStatus.scheduled &&
            arrival.effectiveTime != null)
          arrival,
    ]..sort((a, b) => a.effectiveTime!.compareTo(b.effectiveTime!));
    return valid.take(departuresPerStop).toList();
  }

  // ── Actualització periòdica ──────────────────────────────────────────

  /// Només s'actualitza mentre la pantalla es veu. En tornar a veure's, les
  /// sortides s'actualitzen d'immediat.
  void setVisible({required bool visible}) {
    if (_disposed || visible == _visible) return;
    _visible = visible;
    _timer?.cancel();
    _timer = null;
    if (!visible) return;

    _timer = Timer.periodic(
      refreshInterval,
      (_) => unawaited(_refreshDepartures()),
    );
    unawaited(_refreshDepartures());
  }

  Future<void> _refreshDepartures() async {
    if (_disposed || !_visible || !isSignedIn || _loading) return;
    final targets = _departureTargets();
    for (final station in targets) {
      _departures.putIfAbsent(station.stationId, () => StopDepartures.loading);
    }
    await _loadDepartures(targets, _epoch);
  }

  // ── Treure de les desades ────────────────────────────────────────────

  /// Treu la parada de les desades. Retorna el missatge per a l'usuari, o
  /// null si ja no hi era (així no es torna a desar per error).
  Future<String?> removeStation(FavouriteStation station) {
    if (!_stations.isFavourite(station.stationId)) return Future.value();
    return _stations.toggle(stationId: station.stationId, name: station.name);
  }

  Future<String?> removeLine(FavouriteLine line) {
    if (!_lines.isFavourite(line.agencyId, line.routeId)) return Future.value();
    return _lines.toggle(line);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _session.removeListener(_onSessionChanged);
    _stations.removeListener(_onStoresChanged);
    _lines.removeListener(_onStoresChanged);
    if (_ownsStopsApi) _stopsApi.dispose();
    super.dispose();
  }
}
