import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_api_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_store.dart';
import 'package:flutter/foundation.dart';

/// Trajectes programats del compte actual (US #269).
///
/// - Es desen al backend ([ScheduledTripsApiService], #271). Un canvi només
///   es veu quan el backend l'ha acceptat; si falla, [add], [update] i
///   [remove] llancen una [ScheduledTripsException].
/// - Al dispositiu ([ScheduledTripsStore]) n'hi ha una còpia, perquè sense
///   connexió es vegin igualment i els avisos de sortida (#274) no es
///   perdin en obrir l'app.
/// - Escolta la sessió: en canviar de compte carrega els trajectes del nou
///   i, sense sessió, no en té cap.
class ScheduledTripsService extends ChangeNotifier {
  ScheduledTripsService({
    SessionService? session,
    ScheduledTripsApiService? api,
    ScheduledTripsStore? store,
  }) : _sessionOverride = session,
       _api = api ?? ScheduledTripsApiService(session: session),
       _store = store ?? const LocalScheduledTripsStore();

  static final ScheduledTripsService instance = ScheduledTripsService();

  final SessionService? _sessionOverride;
  final ScheduledTripsApiService _api;
  final ScheduledTripsStore _store;

  // Es resol tard perquè els tests puguin substituir la sessió global.
  SessionService get _session => _sessionOverride ?? SessionService.instance;

  String? _loadedUserId;
  Future<void>? _loading;
  bool _listening = false;
  bool _disposed = false;
  List<ScheduledTrip> _trips = [];
  Future<void> _requests = Future.value();

  /// Trajectes del compte actual.
  List<ScheduledTrip> get trips => List.unmodifiable(_trips);

  /// Si hi ha un compte amb què desar trajectes.
  bool get canSave => _session.userId != null;

  /// Carrega els trajectes i comença a escoltar la sessió. Es crida una
  /// sola vegada en obrir l'app.
  Future<void> init() async {
    if (!_listening) {
      _listening = true;
      _session.addListener(_onSessionChanged);
    }
    await _ensureCopyLoaded();
    await _refreshQuietly();
  }

  /// Torna a demanar els trajectes al backend (p. ex. en obrir el calendari).
  /// Si falla, es mantenen els que hi havia i llança una
  /// [ScheduledTripsException].
  Future<void> refresh() async {
    await _ensureCopyLoaded();
    await _enqueue((userId) async {
      final remote = await _api.fetchAll();
      await _replace(userId, remote);
    });
  }

  /// Crea un trajecte i el retorna amb l'id del backend. Retorna null si no
  /// hi ha cap sessió.
  Future<ScheduledTrip?> add(ScheduledTrip trip) async {
    await _ensureCopyLoaded();
    return await _enqueue((userId) async {
      final saved = await _api.create(trip);
      await _replace(userId, [..._trips, saved]);
      return saved;
    });
  }

  /// Desa els canvis d'un trajecte i el retorna com ha quedat. No fa res i
  /// retorna null si no existeix.
  Future<ScheduledTrip?> update(ScheduledTrip trip) async {
    await _ensureCopyLoaded();
    return await _enqueue<ScheduledTrip?>((userId) async {
      if (!_trips.any((t) => t.id == trip.id)) return null;
      final ScheduledTrip saved;
      try {
        saved = await _api.update(trip);
      } on ScheduledTripsException catch (error) {
        // S'ha esborrat des d'un altre dispositiu: ja no s'ha de veure.
        if (error.kind == ScheduledTripsErrorKind.notFound) {
          await _replace(userId, _without(trip.id));
        }
        rethrow;
      }
      await _replace(userId, [
        for (final existing in _trips)
          if (existing.id == saved.id) saved else existing,
      ]);
      return saved;
    });
  }

  /// Esborra el trajecte amb aquest id.
  Future<void> remove(String id) async {
    await _ensureCopyLoaded();
    await _enqueue((userId) async {
      if (!_trips.any((t) => t.id == id)) return;
      try {
        await _api.delete(id);
      } on ScheduledTripsException catch (error) {
        // Si ja no hi era, el resultat és el que es volia.
        if (error.kind != ScheduledTripsErrorKind.notFound) rethrow;
      }
      await _replace(userId, _without(id));
    });
  }

  List<ScheduledTrip> _without(String id) => [
    for (final trip in _trips)
      if (trip.id != id) trip,
  ];

  /// Executa les peticions d'una en una, perquè una llista antiga no
  /// trepitgi un canvi més nou. Sense sessió, o si el compte ha canviat
  /// mentre s'esperava, no fa res i retorna null.
  Future<T?> _enqueue<T>(Future<T> Function(String userId) request) {
    final userId = _loadedUserId;
    if (userId == null) return Future.value();
    final result = _requests.then<T?>((_) async {
      if (_session.userId != userId) return null;
      return await request(userId);
    });
    _requests = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  /// Els trajectes de [userId] passen a ser [trips], també al dispositiu. Si
  /// mentrestant s'ha canviat de compte, no es toca res: en tornar-hi es
  /// tornaran a demanar.
  Future<void> _replace(String userId, List<ScheduledTrip> trips) async {
    if (_disposed || _loadedUserId != userId) return;
    _trips = trips;
    notifyListeners();
    try {
      await _store.save(userId, trips);
    } on Object catch (error) {
      debugPrint('No s’ha pogut desar la còpia dels trajectes: $error');
    }
  }

  Future<void> _refreshQuietly() async {
    try {
      await refresh();
    } on ScheduledTripsException catch (error) {
      debugPrint('No s’han pogut actualitzar els trajectes: $error');
    }
  }

  /// Carrega la còpia del dispositiu del compte actual si encara no hi és.
  /// Les crides simultànies comparteixen la mateixa càrrega.
  Future<void> _ensureCopyLoaded() {
    final userId = _session.userId;
    final loading = _loading;
    if (loading != null && userId == _loadedUserId) return loading;
    _loadedUserId = userId;
    _trips = [];
    return _loading = _loadCopy(userId);
  }

  Future<void> _loadCopy(String? userId) async {
    if (userId == null) return;
    try {
      final loaded = await _store.load(userId);
      // Si mentrestant s'ha canviat de compte, aquesta llista ja no val.
      if (_disposed || _loadedUserId != userId) return;
      _trips = loaded;
      notifyListeners();
    } on Object catch (error) {
      debugPrint('No s’ha pogut llegir la còpia dels trajectes: $error');
    }
  }

  Future<void> _onSessionChanged() async {
    if (_session.userId == _loadedUserId && _loading != null) return;
    // Sense esperar: el compte antic desapareix de seguida.
    final load = _ensureCopyLoaded();
    notifyListeners();
    await load;
    await _refreshQuietly();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_listening) _session.removeListener(_onSessionChanged);
    super.dispose();
  }
}
