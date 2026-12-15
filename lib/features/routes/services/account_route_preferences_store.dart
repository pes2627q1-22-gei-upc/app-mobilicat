import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:app_mobilicat/features/routes/services/route_preferences_store.dart';
import 'package:app_mobilicat/features/settings/services/preferences_api_service.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Desa les preferències de ruta al compte de l'usuari (Taiga #301) i en
/// guarda una còpia al dispositiu.
///
/// - Es llegeixen sempre del dispositiu: el planificador no espera la xarxa
///   i també funciona sense sessió.
/// - En canviar-les amb sessió s'envien al compte. Si falla, queden pendents
///   i es tornen a enviar en el pròxim canvi o en obrir l'app.
/// - En obrir l'app amb sessió o en iniciar-ne una, les del compte
///   substitueixen les del dispositiu ([changes] n'avisa).
/// - Les que s'han triat sense sessió passen al compte si encara té les per
///   defecte. Les que eren d'un altre compte, mai.
/// - La bici compartida va activada per defecte a l'app, però el backend crea
///   els comptes amb ella desactivada. Un compte que encara té exactament les
///   del backend rep el valor de l'app UNA vegada per compte i dispositiu
///   (vegeu [bikeShareDefaultKey]); després, un «no» de l'usuari es respecta.
class AccountRoutePreferencesStore implements RoutePreferencesStore {
  AccountRoutePreferencesStore({
    PreferencesApiService? api,
    SessionService? session,
    this._device = const LocalRoutePreferencesStore(),
  }) : _session = session ?? SessionService.instance,
       _api = api ?? PreferencesApiService(session: session);

  static final AccountRoutePreferencesStore instance =
      AccountRoutePreferencesStore();

  /// De quin compte és la còpia del dispositiu. Sense valor, de cap.
  static const String ownerKey = 'planner.route_preferences.account';

  final PreferencesApiService _api;
  final SessionService _session;
  final RoutePreferencesStore _device;
  final _changes = StreamController<RoutePreferences>.broadcast();

  /// Peticions al backend, d'una en una: hi ha de quedar l'últim canvi.
  Future<void> _requests = Future.value();

  /// Escriptures al dispositiu, d'una en una. No esperen la xarxa.
  Future<void> _writes = Future.value();

  /// Canvis que ha fet l'usuari: si augmenta mentre s'espera el backend, la
  /// resposta ja és antiga.
  int _edits = 0;

  bool _started = false;

  /// Preferències d'un compte nou al backend: tot per defecte, però sense
  /// bici compartida.
  static final RoutePreferences backendDefaults = RoutePreferences.defaults
      .copyWith(useBikeShare: false);

  /// Prefix de la marca «ja s'ha decidit la bici compartida d'aquest compte»,
  /// seguit de l'id d'usuari.
  static const String bikeShareDefaultKey =
      'planner.route_preferences.bike_share_default.';

  @override
  Stream<RoutePreferences> get changes => _changes.stream;

  /// El compte actual, o null sense sessió.
  String? get _userId => _session.isSignedIn ? _session.userId : null;

  /// Es crida una vegada en obrir l'app, amb la sessió ja recuperada.
  Future<void> init() async {
    if (_started) return;
    _started = true;
    _session.addListener(_onSessionChanged);
    await _enqueue(_sync);
  }

  void _onSessionChanged() => unawaited(_enqueue(_sync));

  @override
  Future<RoutePreferences> load() async {
    await _writes;
    return await _device.load();
  }

  @override
  Future<void> save(RoutePreferences preferences) async {
    _edits++;
    final userId = _userId;
    // El que l'usuari desa (també un «no» a la bici) mana sobre el defecte.
    if (userId != null) await _markBikeShareDecided(userId);
    await _write(
      preferences,
      userId == null ? null : _Owner(userId, pending: true),
    );
    if (userId != null) await _enqueue(_uploadPending);
  }

  Future<void> _enqueue(Future<void> Function(String userId) request) {
    return _requests = _requests.then((_) async {
      final userId = _userId;
      if (userId == null) return;
      try {
        await request(userId);
      } on Object catch (error) {
        debugPrint('No s’han pogut sincronitzar les preferències: $error');
      }
    });
  }

  /// Iguala el dispositiu i el compte.
  Future<void> _sync(String userId) async {
    final edits = _edits;
    final saved = await load();
    final owner = await _readOwner();
    if (owner != null && owner.userId == userId && owner.pending) {
      await _upload(userId, saved, edits);
      await _markBikeShareDecided(userId);
      return;
    }

    final decided = await _isBikeShareDecided(userId);
    final account = await _api.fetchRoutePreferences();
    // Null: el backend encara no les desa, i es queden al dispositiu.
    if (account == null || _userId != userId || _edits != edits) return;

    // Les triades sense sessió passen al compte si encara és «verge».
    if (owner == null &&
        (account == RoutePreferences.defaults || account == backendDefaults) &&
        saved != RoutePreferences.defaults) {
      await _upload(userId, saved, edits);
      await _markBikeShareDecided(userId);
      return;
    }

    if (!decided) {
      if (account == backendDefaults) {
        // Compte sense tocar: rep el defecte de l'app (bici compartida).
        final migrated = account.copyWith(
          useBikeShare: RoutePreferences.defaults.useBikeShare,
        );
        await _upload(userId, migrated, edits);
        if (_edits != edits || _userId != userId) return;
        await _markBikeShareDecided(userId);
        if (migrated != saved) _changes.add(migrated);
        return;
      }
      // Ja el té personalitzat: es respecta tal com és.
      await _markBikeShareDecided(userId);
    }

    if (account != saved) _changes.add(account);
    await _write(account, _Owner(userId));
  }

  Future<bool> _isBikeShareDecided(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool('$bikeShareDefaultKey$userId') ?? false;
    } on Object catch (error) {
      debugPrint('No s’ha pogut llegir la marca de la bici compartida: $error');
      return false;
    }
  }

  Future<void> _markBikeShareDecided(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('$bikeShareDefaultKey$userId', true);
    } on Object catch (error) {
      debugPrint('No s’ha pogut desar la marca de la bici compartida: $error');
    }
  }

  Future<void> _uploadPending(String userId) async {
    final edits = _edits;
    final saved = await load();
    final owner = await _readOwner();
    if (owner == null || owner.userId != userId || !owner.pending) return;
    await _upload(userId, saved, edits);
  }

  Future<void> _upload(
    String userId,
    RoutePreferences preferences,
    int edits,
  ) async {
    if (_userId != userId) return;
    await _api.updateRoutePreferences(preferences);
    // Si mentrestant n'ha triat unes altres, encara s'han d'enviar.
    if (_edits == edits) await _write(preferences, _Owner(userId));
  }

  Future<void> _write(RoutePreferences preferences, _Owner? owner) {
    return _writes = _writes.then((_) async {
      await _device.save(preferences);
      try {
        final prefs = await SharedPreferences.getInstance();
        if (owner == null) {
          await prefs.remove(ownerKey);
        } else {
          await prefs.setString(ownerKey, jsonEncode(owner.toJson()));
        }
      } on Object catch (error) {
        debugPrint('No s’ha pogut desar de qui són les preferències: $error');
      }
    });
  }

  Future<_Owner?> _readOwner() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = prefs.getString(ownerKey);
      return text == null ? null : _Owner.fromJson(jsonDecode(text));
    } on Object catch (error) {
      debugPrint('No s’ha pogut llegir de qui són les preferències: $error');
      return null;
    }
  }

  void dispose() {
    _session.removeListener(_onSessionChanged);
    unawaited(_changes.close());
  }
}

/// El compte de la còpia del dispositiu, i si té canvis per enviar-hi.
class _Owner {
  const _Owner(this.userId, {this.pending = false});

  static _Owner? fromJson(Object? json) {
    if (json is! Map) return null;
    final userId = json['userId'];
    if (userId is! String) return null;
    return _Owner(userId, pending: json['pending'] == true);
  }

  final String userId;
  final bool pending;

  Map<String, Object> toJson() => {'userId': userId, 'pending': pending};
}
