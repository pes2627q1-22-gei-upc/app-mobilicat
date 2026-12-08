import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/route_reminder.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Avisos abans de l'hora de sortida de les rutes desades (US #51).
///
/// - Els avisos es desen al dispositiu, una llista per compte, perquè el
///   backend encara no en guarda.
/// - A Android i iOS es programen notificacions setmanals amb
///   `flutter_local_notifications`: arriben encara que l'app estigui tancada.
/// - Els navegadors no permeten programar notificacions, de manera que a la
///   web es mostren amb un temporitzador mentre la pestanya és oberta.
/// - Si l'usuari desactiva les notificacions a Preferències, no se'n programa
///   cap; els avisos es conserven i tornen en reactivar-les.
class RouteRemindersService extends ChangeNotifier {
  RouteRemindersService({
    SessionService? session,
    SettingsViewModel? settings,
    FlutterLocalNotificationsPlugin? plugin,
    DateTime Function()? clock,
  }) : _sessionOverride = session,
       _settingsOverride = settings,
       _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _clock = clock ?? DateTime.now;

  static final RouteRemindersService instance = RouteRemindersService();

  /// L'app només funciona a Catalunya: les hores de les rutes són d'aquí.
  static const String timeZone = 'Europe/Madrid';

  static const String _channelId = 'route_reminders';

  /// Cada compte té la seva llista: `routes.reminders.v1.<userId>`.
  static String keyFor(String userId) => 'routes.reminders.v1.$userId';

  final SessionService? _sessionOverride;
  final SettingsViewModel? _settingsOverride;
  final FlutterLocalNotificationsPlugin _plugin;
  final DateTime Function() _clock;

  // Es resolen tard perquè els tests puguin crear el servei sense tocar les
  // instàncies globals.
  SessionService get _session => _sessionOverride ?? SessionService.instance;
  SettingsViewModel get _settings =>
      _settingsOverride ?? SettingsViewModel.instance;

  /// Si el plugin de notificacions s'ha pogut inicialitzar ([init]).
  bool _ready = false;

  String? _loadedUserId;
  bool _loaded = false;
  List<RouteReminder> _reminders = [];
  bool? _notificationsEnabled;
  Timer? _webTimer;
  Future<void> _queue = Future.value();

  /// Avisos del compte actual.
  List<RouteReminder> get reminders => List.unmodifiable(_reminders);

  /// L'avís d'una ruta, si en té.
  RouteReminder? reminderFor(String routeId) {
    for (final reminder in _reminders) {
      if (reminder.routeId == routeId) return reminder;
    }
    return null;
  }

  /// Si l'usuari té les notificacions activades a Preferències.
  bool get notificationsEnabled => _settings.settings.notificationsEnabled;

  /// Prepara les notificacions i programa els avisos desats. Es crida una
  /// sola vegada en obrir l'app.
  Future<void> init() async {
    try {
      if (!kIsWeb) {
        tz_data.initializeTimeZones();
        tz.setLocalLocation(tz.getLocation(timeZone));
      }
      final ready = await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          web: WebInitializationSettings(),
        ),
      );
      _ready = ready ?? false;
    } on Object catch (error) {
      debugPrint('No s’han pogut preparar les notificacions: $error');
      _ready = false;
    }

    _notificationsEnabled = notificationsEnabled;
    _session.addListener(_onSessionChanged);
    _settings.addListener(_onSettingsChanged);
    await _ensureLoaded();
    notifyListeners();
    await _reschedule();
  }

  /// Demana permís per mostrar notificacions. A la web s'ha de cridar just
  /// després d'un gest de l'usuari (p. ex. triar un avís), o el navegador el
  /// rebutja.
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      final bool? granted;
      if (kIsWeb) {
        granted = await _plugin
            .resolvePlatformSpecificImplementation<
              WebFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      } else if (defaultTargetPlatform == TargetPlatform.android) {
        granted = await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        granted = await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, sound: true);
      } else {
        granted = false;
      }
      return granted ?? false;
    } on Object catch (error) {
      debugPrint('No s’ha pogut demanar permís per notificar: $error');
      return false;
    }
  }

  /// Desa (o substitueix) l'avís d'una ruta i el programa.
  Future<void> setReminder(RouteReminder reminder) async {
    await _ensureLoaded();
    final userId = _loadedUserId;
    if (userId == null) return;
    _reminders = [
      for (final existing in _reminders)
        if (existing.routeId != reminder.routeId) existing,
      reminder,
    ];
    await _save(userId);
  }

  /// Treu l'avís d'una ruta (p. ex. en esborrar-la).
  Future<void> remove(String routeId) async {
    await _ensureLoaded();
    final userId = _loadedUserId;
    if (userId == null || reminderFor(routeId) == null) return;
    _reminders = [
      for (final reminder in _reminders)
        if (reminder.routeId != routeId) reminder,
    ];
    await _save(userId);
  }

  /// Actualitza el nom de la ruta que surt a la notificació.
  Future<void> rename(String routeId, String name) async {
    await _ensureLoaded();
    final userId = _loadedUserId;
    final reminder = reminderFor(routeId);
    if (userId == null || reminder == null) return;
    await setReminder(reminder.copyWith(routeName: name));
  }

  Future<void> _save(String userId) async {
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        keyFor(userId),
        jsonEncode([for (final reminder in _reminders) reminder.toJson()]),
      );
    } on Object catch (error) {
      debugPrint('No s’han pogut desar els avisos de rutes: $error');
    }
    await _reschedule();
  }

  /// Carrega els avisos del compte actual si encara no hi són.
  Future<void> _ensureLoaded() async {
    final userId = _session.userId;
    if (_loaded && userId == _loadedUserId) return;
    _loaded = true;
    _loadedUserId = userId;
    _reminders = userId == null ? [] : await _read(userId);
  }

  Future<List<RouteReminder>> _read(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(keyFor(userId));
      if (raw == null) return [];
      final decoded = jsonDecode(raw);
      return [
        if (decoded is List)
          for (final item in decoded) ?RouteReminder.fromJson(item),
      ];
    } on Object catch (error) {
      debugPrint('No s’han pogut llegir els avisos de rutes: $error');
      return [];
    }
  }

  Future<void> _onSessionChanged() async {
    if (_session.userId == _loadedUserId) return;
    await _ensureLoaded();
    notifyListeners();
    await _reschedule();
  }

  void _onSettingsChanged() {
    final enabled = notificationsEnabled;
    if (enabled == _notificationsEnabled) return;
    _notificationsEnabled = enabled;
    unawaited(_reschedule());
  }

  /// Torna a programar tots els avisos. Les crides van d'una en una perquè
  /// no es trepitgin.
  Future<void> _reschedule() {
    return _queue = _queue.then((_) => _scheduleAll());
  }

  Future<void> _scheduleAll() async {
    _webTimer?.cancel();
    _webTimer = null;
    if (!_ready) return;

    final active = notificationsEnabled ? _reminders : <RouteReminder>[];
    if (kIsWeb) {
      _scheduleNextOnWeb(active);
      return;
    }

    try {
      await _plugin.cancelAllPendingNotifications();
      var id = 0;
      for (final reminder in active) {
        for (final minute in reminder.weeklyFireMinutes) {
          final now = tz.TZDateTime.now(tz.local);
          final next = RouteReminder.nextOccurrence(
            minute,
            DateTime(now.year, now.month, now.day, now.hour, now.minute),
          );
          await _plugin.zonedSchedule(
            id: id++,
            scheduledDate: tz.TZDateTime(
              tz.local,
              next.year,
              next.month,
              next.day,
              next.hour,
              next.minute,
            ),
            notificationDetails: _details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            title: reminder.notificationTitle,
            body: reminder.notificationBody,
            payload: reminder.routeId,
            matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          );
        }
      }
    } on Object catch (error) {
      debugPrint('No s’han pogut programar els avisos de rutes: $error');
    }
  }

  /// A la web: espera fins al proper avís, el mostra i programa el següent.
  void _scheduleNextOnWeb(List<RouteReminder> active) {
    if (active.isEmpty) return;
    final now = _clock();
    final fires = [
      for (final reminder in active) (reminder, reminder.nextFire(now)),
    ];
    final next = fires
        .map((fire) => fire.$2)
        .reduce((a, b) => a.isBefore(b) ? a : b);

    _webTimer = Timer(next.difference(now), () async {
      for (final (index, (reminder, fire)) in fires.indexed) {
        if (fire != next) continue;
        try {
          await _plugin.show(
            id: index,
            title: reminder.notificationTitle,
            body: reminder.notificationBody,
            notificationDetails: _details,
            payload: reminder.routeId,
          );
        } on Object catch (error) {
          debugPrint('No s’ha pogut mostrar l’avís: $error');
        }
      }
      await _reschedule();
    });
  }

  NotificationDetails get _details => NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      tr('Avisos de sortida'),
      channelDescription: tr(
        'Avisos abans de l’hora de sortida de les rutes desades.',
      ),
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: const DarwinNotificationDetails(),
    web: const WebNotificationDetails(),
  );

  @override
  void dispose() {
    _webTimer?.cancel();
    _session.removeListener(_onSessionChanged);
    _settings.removeListener(_onSettingsChanged);
    super.dispose();
  }
}
