import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/model/mobility_recommendation.dart';
import 'package:app_mobilicat/features/home/services/recommendation_dismissals_store.dart';
import 'package:app_mobilicat/features/home/services/recommendations_api_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter/foundation.dart';

/// Recomanacions de trajectes de la pantalla principal (Taiga #30 / #335).
///
/// - Només en carrega si hi ha sessió i l'usuari té activades les
///   recomanacions (#337); si deixa de ser cert, les esborra.
/// - Les torna a demanar en tornar a l'app ([onResume]) i cada
///   [refreshInterval] mentre el mapa és visible ([setVisible]).
/// - [current] és la primera que es pot mostrar: sense sortida massa
///   antiga, sense descartar i sense desar-la ja com a trajecte programat.
///   Descartar-la ([dismiss]) la desa al dispositiu (#336).
class RecommendationsController extends ChangeNotifier {
  RecommendationsController({
    RecommendationsApiService? api,
    SessionService? session,
    SettingsViewModel? settings,
    DateTime Function()? now,
    this.refreshInterval = const Duration(minutes: 15),
    RecommendationDismissalsStore? dismissals,
    ScheduledTripsService? scheduledTrips,
  }) : _dismissals = dismissals ?? const RecommendationDismissalsStore(),
       _scheduledTripsOverride = scheduledTrips,
       _sessionOverride = session,
       _settingsOverride = settings,
       _api = api ?? RecommendationsApiService(session: session),
       _now = now ?? DateTime.now;

  final RecommendationsApiService _api;
  final SessionService? _sessionOverride;
  final SettingsViewModel? _settingsOverride;
  final DateTime Function() _now;
  final RecommendationDismissalsStore _dismissals;
  final ScheduledTripsService? _scheduledTripsOverride;

  /// Cada quant es tornen a demanar mentre el mapa és visible.
  final Duration refreshInterval;

  // Es resolen tard perquè els tests puguin substituir els globals.
  SessionService get _session => _sessionOverride ?? SessionService.instance;
  SettingsViewModel get _settings =>
      _settingsOverride ?? SettingsViewModel.instance;
  ScheduledTripsService get _scheduledTrips =>
      _scheduledTripsOverride ?? ScheduledTripsService.instance;

  List<MobilityRecommendation> _items = const [];

  /// Ids descartats o ja programats del compte actual.
  Set<String> _dismissed = const {};
  Timer? _timer;
  bool _started = false;
  bool _visible = false;
  bool _disposed = false;
  String? _loadedFor;
  DateTime? _lastFetch;
  int _generation = 0;

  DateTime now() => _now();

  /// Hi ha sessió i l'usuari les vol.
  bool get isEnabled =>
      _session.isSignedIn && _settings.settings.recommendationsEnabled;

  /// La que cal mostrar ara, o null. Només una a la vegada.
  MobilityRecommendation? get current {
    if (!isEnabled) return null;
    final now = _now();
    final trips = _scheduledTrips.trips;
    for (final item in _items) {
      if (item.suggestion?.isStale(now) ?? false) continue;
      if (_dismissed.contains(item.id)) continue;
      if (isAlreadyScheduled(item, trips)) continue;
      return item;
    }
    return null;
  }

  /// Ja hi ha un trajecte programat que és aquest: els mateixos origen i
  /// destí (pel nom, sense majúscules ni espais als costats), el mateix tipus
  /// d'hora (sortida o arribada) i la mateixa hora. No compten els dies ni la
  /// data: si ja l'ha programat, no cal tornar-l'hi a suggerir.
  static bool isAlreadyScheduled(
    MobilityRecommendation recommendation,
    Iterable<ScheduledTrip> trips,
  ) {
    String norm(String text) => text.trim().toLowerCase();
    final mode = recommendation.timePreference == TimePreference.arriveBy
        ? ScheduledTripTimeMode.arriveBy
        : ScheduledTripTimeMode.departAt;
    return trips.any(
      (trip) =>
          trip.timeMode == mode &&
          trip.minuteOfDay == recommendation.usualMinuteOfDay &&
          norm(trip.origin.name) == norm(recommendation.origin.label) &&
          norm(trip.destination.name) == norm(recommendation.destination.label),
    );
  }

  /// Amaga la recomanació per a aquest compte, també en tornar a obrir l'app,
  /// fins que el backend en doni una amb un altre id («Ara no» i, un cop
  /// programada, «Programa'l»).
  Future<void> dismiss(String id) async {
    final userId = _session.userId;
    _dismissed = {..._dismissed, id};
    notifyListeners();
    if (userId == null) return;
    try {
      _dismissed = {...await _dismissals.add(userId, id), ..._dismissed};
    } on Object catch (error) {
      debugPrint('No s’ha pogut desar la recomanació descartada: $error');
    }
  }

  /// Comença a escoltar la sessió i l'opció de Preferències. Es crida un sol
  /// cop, en crear la pantalla.
  void start() {
    if (_started || _disposed) return;
    _started = true;
    _session.addListener(_onInputsChanged);
    _settings.addListener(_onInputsChanged);
    // Un trajecte programat nou pot fer que una recomanació ja no calgui.
    _scheduledTrips.addListener(notifyListeners);
    _onInputsChanged();
  }

  /// El mapa és (o deixa de ser) visible. Mentre ho és, es refresca cada
  /// [refreshInterval]; en tornar-hi, si fa massa que no s'ha demanat.
  void setVisible({required bool visible}) {
    if (_visible == visible) return;
    _visible = visible;
    _timer?.cancel();
    _timer = null;
    if (!visible || _disposed) return;

    _timer = Timer.periodic(refreshInterval, (_) => unawaited(refresh()));
    final last = _lastFetch;
    if (last == null || _now().difference(last) >= refreshInterval) {
      unawaited(refresh());
    }
  }

  /// L'app torna al primer pla.
  void onResume() {
    if (_visible) unawaited(refresh());
  }

  /// Torna a demanar les recomanacions. No fa res si no estan permeses.
  Future<void> refresh() async {
    if (_disposed) return;
    if (!isEnabled) {
      _clear();
      return;
    }

    final generation = ++_generation;
    final userId = _session.userId;
    _lastFetch = _now();
    _loadedFor = userId;
    final dismissed = await _loadDismissed(userId);
    final items = await _api.fetch();
    // Si mentrestant s'ha tancat la sessió, desactivat l'opció o començat
    // una altra petició, aquesta resposta ja no val.
    if (_disposed || generation != _generation || !isEnabled) return;

    _items = items;
    _dismissed = {...dismissed, ..._dismissed};
    notifyListeners();
  }

  Future<Set<String>> _loadDismissed(String? userId) async {
    if (userId == null) return const {};
    try {
      return (await _dismissals.load(userId)).toSet();
    } on Object catch (error) {
      debugPrint('No s’han pogut llegir les recomanacions descartades: $error');
      return const {};
    }
  }

  /// Canvi de sessió o d'opció: esborra el que hi havia i, si cal, carrega.
  void _onInputsChanged() {
    if (_disposed) return;
    if (!isEnabled) {
      _clear();
      return;
    }
    // Un altre compte no ha de veure les recomanacions del d'abans.
    if (_loadedFor != _session.userId) _clear();
    if (_lastFetch == null && _visible) unawaited(refresh());
    // Si ja n'hi havia, només cal tornar a pintar (p. ex. s'ha reactivat).
    notifyListeners();
  }

  void _clear() {
    _generation++;
    _lastFetch = null;
    _loadedFor = null;
    _dismissed = const {};
    if (_items.isEmpty) return;
    _items = const [];
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    if (_started) {
      _session.removeListener(_onInputsChanged);
      _settings.removeListener(_onInputsChanged);
      _scheduledTrips.removeListener(notifyListeners);
    }
    _api.dispose();
    super.dispose();
  }
}
