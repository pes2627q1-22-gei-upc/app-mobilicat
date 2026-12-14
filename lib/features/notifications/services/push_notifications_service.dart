import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/active_route/viewmodel/active_route_store.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/notifications/services/devices_api_service.dart';
import 'package:app_mobilicat/features/notifications/services/push_messaging.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Notificacions push del backend: avisen l'autor d'un contingut denunciat i
/// els administradors (US #276, #279), i qui fa una ruta, de les incidències
/// i els retards que l'afecten (US #50).
///
/// - El dispositiu es registra amb sessió iniciada i les notificacions
///   activades a Preferències, i s'esborra en tancar la sessió o
///   desactivar-les.
/// - Amb l'app tancada o en segon pla, Android les mostra sol. Amb l'app
///   oberta, les mostra aquest servei.
/// - En tocar la d'una ruta activa, s'obre el detall de la ruta.
/// - Només funciona a Android: iOS necessita un compte d'Apple Developer, i
///   la web, una clau VAPID.
class PushNotificationsService {
  PushNotificationsService({
    PushMessaging? messaging,
    DevicesApiService? devices,
    SessionService? session,
    SettingsViewModel? settings,
    ActiveRouteStore? activeRoute,
    Future<void> Function(PushNotice notice)? showNotice,
    this._launchPayload = _readLaunchPayload,
    this.signOutTimeout = const Duration(seconds: 5),
  }) : _messaging = messaging ?? FirebasePushMessaging(),
       _session = session ?? SessionService.instance,
       _settings = settings ?? SettingsViewModel.instance,
       _devices = devices ?? DevicesApiService(session: session),
       _activeRoute = activeRoute ?? ActiveRouteStore.instance,
       _showNotice = showNotice ?? _showOnDevice;

  static final PushNotificationsService instance = PushNotificationsService();

  /// El mateix que `default_notification_channel_id` a l'AndroidManifest.
  static const String channelId = 'community';

  /// El mateix que `PUSH_CHANNEL_ID` al backend.
  static const String activeRouteChannelId = 'active_route';

  /// `data.type` de les notificacions d'una ruta activa.
  static const String activeRouteType = 'ACTIVE_ROUTE_AFFECTED';

  /// Si el dispositiu pot estar registrat al backend. Es desa perquè, si no
  /// s'ha pogut esborrar (sense connexió), es torni a provar.
  static const String registeredKey = 'push.registered.v1';

  final PushMessaging _messaging;
  final DevicesApiService _devices;
  final SessionService _session;
  final SettingsViewModel _settings;
  final ActiveRouteStore _activeRoute;
  final Future<String?> Function() _launchPayload;
  final Future<void> Function(PushNotice notice) _showNotice;

  /// Quant pot endarrerir el tancament de la sessió.
  final Duration signOutTimeout;

  final List<StreamSubscription<void>> _subscriptions = [];
  Future<void> _queue = Future.value();
  bool _started = false;
  String? _userId;
  bool? _enabled;

  /// Compte i identificador que el backend ja té, per no repetir-ho.
  (String, String)? _registered;

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get _wanted =>
      _session.isSignedIn && _settings.settings.notificationsEnabled;

  /// Comença a rebre notificacions. Es crida una vegada en obrir l'app, amb
  /// la sessió ja recuperada.
  Future<void> init() async {
    if (_started || !isSupported) return;
    _started = true;
    _userId = _session.userId;
    _session
      ..addListener(_onSessionChanged)
      ..beforeSignOut = _unregisterBeforeSignOut;
    _settings.addListener(_onSettingsChanged);
    _subscriptions
      ..add(_messaging.onTokenRefresh.listen((_) => unawaited(_sync())))
      ..add(_messaging.onForegroundNotice.listen(_onNotice))
      ..add(_messaging.onOpened.listen((data) => onTapped(data['type'])));
    unawaited(_openInitial());
    if (!_settings.isLoading) {
      _enabled = _settings.settings.notificationsEnabled;
      await _sync();
    }
  }

  void _onSessionChanged() {
    final userId = _session.userId;
    if (userId == _userId) return;
    _userId = userId;
    // El permís es demana en iniciar sessió i no en obrir l'app, perquè
    // llavors el mapa demana el de la ubicació i Android només n'admet un.
    unawaited(_sync(askPermission: userId != null));
  }

  void _onSettingsChanged() {
    if (_settings.isLoading) return;
    final enabled = _settings.settings.notificationsEnabled;
    if (enabled == _enabled) return;
    final turnedOn = _enabled == false;
    _enabled = enabled;
    unawaited(_sync(askPermission: turnedOn));
  }

  /// L'app s'ha obert en tocar una notificació: del sistema o una de les que
  /// mostra l'app mateixa.
  Future<void> _openInitial() async {
    try {
      final data = await _messaging.takeInitialData();
      onTapped(data?['type'] ?? await _launchPayload());
    } on Object catch (error) {
      debugPrint('No s’ha pogut llegir la notificació inicial: $error');
    }
  }

  /// L'usuari ha tocat una notificació d'aquest tipus.
  void onTapped(Object? type) {
    if (type == activeRouteType) unawaited(_activeRoute.requestOpen());
  }

  Future<void> _onNotice(PushNotice notice) async {
    if (notice.data['type'] == activeRouteType) {
      unawaited(_activeRoute.refresh());
    }
    if (!_wanted) return;
    try {
      await _showNotice(notice);
    } on Object catch (error) {
      debugPrint('No s’ha pogut mostrar la notificació: $error');
    }
  }

  /// Registra o esborra el dispositiu segons la sessió i les preferències.
  /// Si falla, es torna a provar en obrir l'app.
  Future<void> _sync({bool askPermission = false}) => _enqueue(() async {
    if (_wanted) {
      if (askPermission) await _askPermission();
      await _register();
    } else {
      await _unregister();
    }
  });

  /// Les crides van d'una en una perquè no es trepitgin.
  Future<void> _enqueue(Future<void> Function() action) {
    return _queue = _queue.then((_) async {
      try {
        await action();
      } on Object catch (error) {
        debugPrint('No s’han pogut actualitzar les notificacions: $error');
      }
    });
  }

  Future<void> _askPermission() async {
    try {
      await _messaging.requestPermission();
    } on Object catch (error) {
      debugPrint('No s’ha pogut demanar permís per notificar: $error');
    }
  }

  Future<void> _register() async {
    final token = await _messaging.getToken();
    final userId = _session.userId;
    if (token == null || userId == null || !_wanted) return;
    if (_registered == (userId, token)) return;

    final prefs = await SharedPreferences.getInstance();
    // Abans de la petició: si la resposta es perd, pot haver quedat registrat.
    await prefs.setBool(registeredKey, true);
    await _devices.register(token);
    _registered = (userId, token);
  }

  Future<void> _unregister() async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(registeredKey) ?? false)) return;
    _registered = null;
    if (_session.isSignedIn) {
      final token = await _messaging.getToken();
      if (token != null) await _devices.remove(token);
    } else {
      // Sense sessió no es pot avisar el backend: s'invalida a Firebase, i el
      // backend l'esborra quan intenta enviar-hi res.
      await _messaging.deleteToken();
    }
    await prefs.setBool(registeredKey, false);
  }

  Future<void> _unregisterBeforeSignOut() => _enqueue(() async {
    if (_session.isSignedIn) await _unregister();
  }).timeout(signOutTimeout, onTimeout: () {});

  static Future<void> _showOnDevice(PushNotice notice) {
    final type = notice.data['type'];
    final channel = type == activeRouteType
        ? _activeRouteChannel
        : _communityChannel;
    return FlutterLocalNotificationsPlugin().show(
      // Per sobre dels avisos de rutes, que compten des de 0.
      id: 1000000 + DateTime.now().millisecondsSinceEpoch % 1000000,
      title: notice.title,
      body: notice.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id,
          channel.name,
          channelDescription: channel.description,
          icon: '@mipmap/ic_launcher',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      payload: type is String ? type : null,
    );
  }

  static Future<String?> _readLaunchPayload() async {
    final details = await FlutterLocalNotificationsPlugin()
        .getNotificationAppLaunchDetails();
    return details?.didNotificationLaunchApp ?? false
        ? details?.notificationResponse?.payload
        : null;
  }

  static AndroidNotificationChannel get _communityChannel =>
      AndroidNotificationChannel(
        channelId,
        tr('Comunitat'),
        description: tr('Denúncies de missatges i incidències.'),
        importance: Importance.high,
      );

  static AndroidNotificationChannel get _activeRouteChannel =>
      AndroidNotificationChannel(
        activeRouteChannelId,
        tr('Ruta activa'),
        description: tr('Incidències i retards del trajecte que estàs fent.'),
        importance: Importance.high,
      );

  /// Crea els canals d'Android, perquè les notificacions que mostra el sistema
  /// amb l'app tancada hi vagin i surtin a la pantalla.
  static Future<void> createChannels() async {
    if (!isSupported) return;
    try {
      final android = FlutterLocalNotificationsPlugin()
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.createNotificationChannel(_communityChannel);
      await android?.createNotificationChannel(_activeRouteChannel);
    } on Object catch (error) {
      debugPrint('No s’han pogut crear els canals de notificacions: $error');
    }
  }

  void dispose() {
    _session
      ..removeListener(_onSessionChanged)
      ..beforeSignOut = null;
    _settings.removeListener(_onSettingsChanged);
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
  }
}
