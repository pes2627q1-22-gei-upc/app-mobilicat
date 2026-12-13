import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/notifications/services/devices_api_service.dart';
import 'package:app_mobilicat/features/notifications/services/push_messaging.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Notificacions push del backend (US #276, #279): avisen l'autor d'un
/// contingut denunciat i els administradors.
///
/// - El dispositiu es registra amb sessió iniciada i les notificacions
///   activades a Preferències, i s'esborra en tancar la sessió o
///   desactivar-les.
/// - Amb l'app tancada o en segon pla, Android les mostra sol. Amb l'app
///   oberta, les mostra aquest servei.
/// - Només funciona a Android: iOS necessita un compte d'Apple Developer, i
///   la web, una clau VAPID.
class PushNotificationsService {
  PushNotificationsService({
    PushMessaging? messaging,
    DevicesApiService? devices,
    SessionService? session,
    SettingsViewModel? settings,
    Future<void> Function(PushNotice notice)? showNotice,
    this.signOutTimeout = const Duration(seconds: 5),
  }) : _messaging = messaging ?? FirebasePushMessaging(),
       _session = session ?? SessionService.instance,
       _settings = settings ?? SettingsViewModel.instance,
       _devices = devices ?? DevicesApiService(session: session),
       _showNotice = showNotice ?? _showOnDevice;

  static final PushNotificationsService instance = PushNotificationsService();

  /// El mateix que `default_notification_channel_id` a l'AndroidManifest.
  static const String channelId = 'community';

  /// Si el dispositiu pot estar registrat al backend. Es desa perquè, si no
  /// s'ha pogut esborrar (sense connexió), es torni a provar.
  static const String registeredKey = 'push.registered.v1';

  final PushMessaging _messaging;
  final DevicesApiService _devices;
  final SessionService _session;
  final SettingsViewModel _settings;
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
      ..add(_messaging.onForegroundNotice.listen(_onNotice));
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

  Future<void> _onNotice(PushNotice notice) async {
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
    return FlutterLocalNotificationsPlugin().show(
      // Per sobre dels avisos de rutes, que compten des de 0.
      id: 1000000 + DateTime.now().millisecondsSinceEpoch % 1000000,
      title: notice.title,
      body: notice.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          tr('Comunitat'),
          channelDescription: tr('Denúncies de missatges i incidències.'),
          icon: '@mipmap/ic_launcher',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }

  /// Crea el canal d'Android, perquè les notificacions que mostra el sistema
  /// amb l'app tancada hi vagin i surtin a la pantalla.
  static Future<void> createChannel() async {
    if (!isSupported) return;
    try {
      await FlutterLocalNotificationsPlugin()
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(
            AndroidNotificationChannel(
              channelId,
              tr('Comunitat'),
              description: tr('Denúncies de missatges i incidències.'),
              importance: Importance.high,
            ),
          );
    } on Object catch (error) {
      debugPrint('No s’ha pogut crear el canal de notificacions: $error');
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
