import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/features/active_route/model/active_route.dart';
import 'package:app_mobilicat/features/active_route/services/active_route_api_service.dart';
import 'package:app_mobilicat/features/active_route/services/alternative_route_finder.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/services/trip_history_service.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/share/model/itinerary_codec.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// La ruta que l'usuari està fent ara (US #50).
///
/// El backend la segueix i diu què l'afecta. Mentre l'app és oberta, es
/// consulta cada minut, que és cada quan el backend ho comprova. L'itinerari
/// sencer es desa al dispositiu, per recuperar-lo si es tanca l'app.
class ActiveRouteStore extends ChangeNotifier with WidgetsBindingObserver {
  ActiveRouteStore({
    ActiveRouteApiService? api,
    SessionService? session,
    AlternativeRouteFinder? alternatives,
    TripHistoryService? tripHistory,
    this._clock = DateTime.now,
  }) : _session = session ?? SessionService.instance,
       _alternatives = alternatives ?? AlternativeRouteFinder(),
       _tripHistory = tripHistory ?? TripHistoryService.instance,
       _api = api ?? ActiveRouteApiService(session: session);

  /// La de l'app. Es pot substituir als tests.
  static ActiveRouteStore instance = ActiveRouteStore();

  static const Duration refreshInterval = Duration(minutes: 1);

  /// Cada quan es torna a buscar una alternativa mentre duren els avisos.
  static const Duration alternativeLifetime = Duration(minutes: 5);
  static const String storageKey = 'active_route.v1';

  final ActiveRouteApiService _api;
  final SessionService _session;
  final AlternativeRouteFinder _alternatives;
  final TripHistoryService _tripHistory;
  final DateTime Function() _clock;

  ActiveRoute? _route;
  ActiveRoute? get route => _route;

  /// Com arribar-hi sense les línies afectades (#308); null si la ruta va bé o
  /// no hi ha alternativa.
  Itinerary? get alternative => _alternative;
  Itinerary? _alternative;

  /// Per a quins avisos, i quan, es va buscar l'alternativa.
  (String, DateTime)? _searched;

  String? _userId;
  bool _started = false;
  bool _inForeground = true;
  Timer? _timer;

  /// Canvia amb cada ruta iniciada o finalitzada, per descartar les respostes
  /// que es van demanar abans.
  int _change = 0;

  /// Recupera la ruta activa en obrir l'app, amb la sessió ja llegida.
  Future<void> init() async {
    if (_started) return;
    _started = true;
    _userId = _session.userId;
    _session.addListener(_onSessionChanged);
    WidgetsBinding.instance.addObserver(this);
    await refresh();
  }

  /// Si [itinerary] és el de la ruta activa.
  bool isActive(Itinerary itinerary) {
    final active = _route?.itinerary;
    return active != null && _isSameTrip(active, itinerary);
  }

  /// Llança [ActiveRouteException] si no es pot iniciar.
  Future<void> start(Itinerary itinerary) async {
    final change = ++_change;
    final route = await _api.start(itinerary);
    unawaited(_tripHistory.recordStart(itinerary));
    if (change != _change) return;
    _set(route);
    await _save(route);
  }

  /// Llança [ActiveRouteException] si no es pot finalitzar.
  Future<void> finish() async {
    final change = ++_change;
    await _api.finish();
    if (change != _change) return;
    _set(null);
    await _save(null);
  }

  /// Com [finish], però si falla no diu res: el bàner continua a la vista.
  Future<void> tryFinish() async {
    try {
      await finish();
    } on ActiveRouteException catch (error) {
      debugPrint('No s’ha pogut finalitzar la ruta activa: $error');
    }
  }

  /// Cert quan s'ha d'obrir el detall de la ruta activa. `AppShell` ho atén.
  final ValueNotifier<bool> openRequested = ValueNotifier(false);

  /// L'usuari ha tocat una notificació de la ruta activa (#315).
  Future<void> requestOpen() async {
    await refresh();
    if (_route?.itinerary != null) openRequested.value = true;
  }

  /// Consulta què l'afecta ara. Sense connexió, es queda com estava.
  Future<void> refresh() async {
    if (!_session.isSignedIn) return;
    final change = _change;
    try {
      final route = await _api.fetch();
      final itinerary = route == null
          ? null
          : route.id == _route?.id
          ? _route?.itinerary
          : await _read(route.id);
      if (change != _change) return;
      _set(route?.withItinerary(itinerary));
      if (route == null) await _save(null);
    } on ActiveRouteException catch (error) {
      debugPrint('No s’ha pogut consultar la ruta activa: $error');
    }
  }

  void _set(ActiveRoute? route) {
    _route = route;
    _schedule();
    unawaited(_updateAlternative());
    notifyListeners();
  }

  Future<void> _updateAlternative() async {
    final route = _route;
    if (route == null || route.affectations.isEmpty) {
      _searched = null;
      _alternative = null;
      return;
    }
    final key = [
      route.id,
      for (final affectation in route.affectations) affectation.id,
    ].join('|');
    final now = _clock();
    if (_searched case (final lastKey, final at)
        when lastKey == key && now.difference(at) < alternativeLifetime) {
      return;
    }
    if (_searched?.$1 != key) _alternative = null;
    final search = _searched = (key, now);
    final found = await _alternatives.find(route);
    // Mentrestant pot haver canviat la ruta o els avisos.
    if (search != _searched) return;
    _alternative = found;
    notifyListeners();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = _route == null || !_inForeground
        ? null
        : Timer.periodic(refreshInterval, (_) => unawaited(refresh()));
  }

  void _onSessionChanged() {
    final userId = _session.userId;
    if (userId == _userId) return;
    _userId = userId;
    _change++;
    _set(null);
    if (userId == null) {
      unawaited(_save(null));
    } else {
      unawaited(refresh());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final inForeground = state == AppLifecycleState.resumed;
    if (inForeground == _inForeground) return;
    _inForeground = inForeground;
    _schedule();
    // En segon pla avisen les notificacions push: en tornar, es posa al dia.
    if (inForeground) unawaited(refresh());
  }

  // ── Itinerari desat ──────────────────────────────────────────────────

  Future<void> _save(ActiveRoute? route) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final itinerary = route?.itinerary;
      final text = itinerary == null ? null : ItineraryCodec.encode(itinerary);
      if (route == null || itinerary == null || text == null) {
        await prefs.remove(storageKey);
        return;
      }
      await prefs.setString(
        storageKey,
        jsonEncode({'id': route.id, 'itinerary': text}),
      );
    } on Object catch (error) {
      debugPrint('No s’ha pogut desar la ruta activa: $error');
    }
  }

  Future<Itinerary?> _read(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final json = jsonDecode(prefs.getString(storageKey) ?? 'null');
      if (json is! Map || json['id'] != id) return null;
      final text = json['itinerary'];
      return ItineraryCodec.tryDecode(text is String ? text : null);
    } on Object catch (error) {
      debugPrint('No s’ha pogut llegir la ruta activa: $error');
      return null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    openRequested.dispose();
    if (_started) {
      _session.removeListener(_onSessionChanged);
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }
}

/// El mateix viatge, encara que un s'hagi llegit del dispositiu.
bool _isSameTrip(Itinerary a, Itinerary b) {
  if (identical(a, b)) return true;
  if (a.legs.length != b.legs.length) return false;
  int seconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;
  for (final (index, leg) in a.legs.indexed) {
    final other = b.legs[index];
    if (leg.mode != other.mode ||
        leg.line?.shortName != other.line?.shortName ||
        leg.from.name != other.from.name ||
        seconds(leg.startTime) != seconds(other.startTime)) {
      return false;
    }
  }
  return true;
}
