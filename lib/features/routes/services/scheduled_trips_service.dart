import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_store.dart';
import 'package:flutter/foundation.dart';

/// Trajectes programats del compte actual (US #269).
///
/// - Els desa un [ScheduledTripsStore]: ara, al dispositiu; quan hi hagi
///   endpoints (#271), al backend.
/// - Escolta la sessió: en canviar de compte carrega els trajectes del nou
///   i, sense sessió, no en té cap.
/// - Els canvis es veuen a l'instant (és un [ChangeNotifier]) i s'escriuen
///   d'un en un, perquè no es trepitgin.
/// - Pensat perquè hi enganxin les notificacions de sortida (#274) i la
///   programació des d'un itinerari (#273): n'hi haurà prou amb escoltar el
///   servei i cridar [add].
class ScheduledTripsService extends ChangeNotifier {
  ScheduledTripsService({
    SessionService? session,
    ScheduledTripsStore? store,
    DateTime Function()? clock,
    this._idGenerator,
  }) : _sessionOverride = session,
       _store = store ?? const LocalScheduledTripsStore(),
       _clock = clock ?? DateTime.now;

  static final ScheduledTripsService instance = ScheduledTripsService();

  final SessionService? _sessionOverride;
  final ScheduledTripsStore _store;
  final DateTime Function() _clock;
  final String Function()? _idGenerator;

  // Es resol tard perquè els tests puguin substituir la sessió global.
  SessionService get _session => _sessionOverride ?? SessionService.instance;

  String? _loadedUserId;
  Future<void>? _loading;
  bool _listening = false;
  List<ScheduledTrip> _trips = [];
  Future<void> _writes = Future.value();
  int _counter = 0;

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
    await _ensureLoaded();
  }

  /// Afegeix un trajecte nou (si no té id, se n'hi assigna un de local) i
  /// el retorna tal com s'ha desat. Retorna null si no hi ha cap sessió.
  Future<ScheduledTrip?> add(ScheduledTrip trip) async {
    await _ensureLoaded();
    final userId = _loadedUserId;
    if (userId == null) return null;
    final saved = trip.isNew ? _withId(trip, _newId()) : trip;
    _trips = [
      for (final existing in _trips)
        if (existing.id != saved.id) existing,
      saved,
    ];
    notifyListeners();
    await _persist(userId);
    return saved;
  }

  /// Substitueix el trajecte que té el mateix id. No fa res si no existeix.
  Future<void> update(ScheduledTrip trip) async {
    await _ensureLoaded();
    final userId = _loadedUserId;
    if (userId == null || !_trips.any((t) => t.id == trip.id)) return;
    _trips = [
      for (final existing in _trips)
        if (existing.id == trip.id) trip else existing,
    ];
    notifyListeners();
    await _persist(userId);
  }

  /// Esborra el trajecte amb aquest id.
  Future<void> remove(String id) async {
    await _ensureLoaded();
    final userId = _loadedUserId;
    if (userId == null || !_trips.any((t) => t.id == id)) return;
    _trips = [
      for (final existing in _trips)
        if (existing.id != id) existing,
    ];
    notifyListeners();
    await _persist(userId);
  }

  String _newId() =>
      _idGenerator?.call() ??
      'local_${_clock().millisecondsSinceEpoch}_${_counter++}';

  ScheduledTrip _withId(ScheduledTrip trip, String id) => ScheduledTrip(
    id: id,
    name: trip.name,
    origin: trip.origin,
    destination: trip.destination,
    timeMode: trip.timeMode,
    minuteOfDay: trip.minuteOfDay,
    startDate: trip.startDate,
    recurrence: trip.recurrence,
    weekdays: trip.weekdays,
    favouriteRouteId: trip.favouriteRouteId,
    alertMinutesBefore: trip.alertMinutesBefore,
    syncToGoogle: trip.syncToGoogle,
    googleEventId: trip.googleEventId,
  );

  /// Escriu els trajectes actuals després de les escriptures anteriors.
  Future<void> _persist(String userId) {
    final snapshot = List<ScheduledTrip>.of(_trips);
    return _writes = _writes.then((_) async {
      try {
        await _store.save(userId, snapshot);
      } on Object catch (error) {
        debugPrint('No s’han pogut desar els trajectes programats: $error');
      }
    });
  }

  /// Carrega els trajectes del compte actual si encara no hi són. Les
  /// crides simultànies comparteixen la mateixa càrrega.
  Future<void> _ensureLoaded() {
    final userId = _session.userId;
    final loading = _loading;
    if (loading != null && userId == _loadedUserId) return loading;
    _loadedUserId = userId;
    _trips = [];
    return _loading = _load(userId);
  }

  Future<void> _load(String? userId) async {
    if (userId == null) return;
    try {
      final loaded = await _store.load(userId);
      // Si mentrestant s'ha canviat de compte, aquesta llista ja no val.
      if (_loadedUserId == userId) _trips = loaded;
    } on Object catch (error) {
      debugPrint('No s’han pogut llegir els trajectes programats: $error');
    }
  }

  Future<void> _onSessionChanged() async {
    if (_session.userId == _loadedUserId && _loading != null) return;
    // Sense esperar: el compte antic desapareix de seguida.
    final load = _ensureLoaded();
    notifyListeners();
    await load;
    notifyListeners();
  }

  @override
  void dispose() {
    if (_listening) _session.removeListener(_onSessionChanged);
    super.dispose();
  }
}
