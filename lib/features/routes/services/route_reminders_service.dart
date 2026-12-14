import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/notifications/services/push_notifications_service.dart';
import 'package:app_mobilicat/features/routes/model/departure_alert.dart';
import 'package:app_mobilicat/features/routes/model/route_reminder.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip_alert.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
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
/// - A més dels avisos setmanals, gestiona un únic avís de sortida puntual
///   ([departureAlert], US #28) que comparteix la mateixa cua de
///   programació, de manera que mai no s'esborra en reprogramar els avisos.
class RouteRemindersService extends ChangeNotifier {
  RouteRemindersService({
    SessionService? session,
    SettingsViewModel? settings,
    FlutterLocalNotificationsPlugin? plugin,
    DateTime Function()? clock,
    ScheduledTripsService? scheduledTrips,
  }) : _sessionOverride = session,
       _tripsOverride = scheduledTrips,
       _settingsOverride = settings,
       _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _clock = clock ?? DateTime.now;

  static final RouteRemindersService instance = RouteRemindersService();

  /// L'app només funciona a Catalunya: les hores de les rutes són d'aquí.
  static const String timeZone = 'Europe/Madrid';

  static const String _channelId = 'route_reminders';

  /// Identificador reservat de la notificació de l'avís de sortida.
  ///
  /// Els avisos setmanals numeren des de 0 (un per avís i dia, així que mai
  /// no arriben ni a la desena de milers) i els avisos push de la comunitat
  /// fan servir 1.000.000 o més; aquest queda entremig.
  static const int departureAlertNotificationId = 900000;

  /// Identificadors reservats dels avisos dels trajectes programats (#274),
  /// de 800.000 a 899.999 tots dos inclosos: un per trajecte i dia de la
  /// setmana, numerats en l'ordre dels trajectes a cada reprogramació.
  /// Queden per sobre dels avisos setmanals i per sota de l'avís de sortida.
  static const int scheduledTripAlertFirstId = 800000;
  static const int scheduledTripAlertLastId = 899999;

  /// L'avís de sortida de cada compte: `routes.departure_alert.v1.<userId>`.
  static String departureAlertKeyFor(String userId) =>
      'routes.departure_alert.v1.$userId';

  /// Cada compte té la seva llista: `routes.reminders.v1.<userId>`.
  static String keyFor(String userId) => 'routes.reminders.v1.$userId';

  final SessionService? _sessionOverride;
  final SettingsViewModel? _settingsOverride;
  final ScheduledTripsService? _tripsOverride;
  final FlutterLocalNotificationsPlugin _plugin;
  final DateTime Function() _clock;

  // Es resolen tard perquè els tests puguin crear el servei sense tocar les
  // instàncies globals.
  SessionService get _session => _sessionOverride ?? SessionService.instance;
  SettingsViewModel get _settings =>
      _settingsOverride ?? SettingsViewModel.instance;
  ScheduledTripsService get _trips =>
      _tripsOverride ?? ScheduledTripsService.instance;

  /// Si el plugin de notificacions s'ha pogut inicialitzar ([init]).
  bool _ready = false;

  String? _loadedUserId;
  bool _loaded = false;
  List<RouteReminder> _reminders = [];
  DepartureAlert? _departureAlert;
  bool? _notificationsEnabled;
  Timer? _webTimer;
  Future<void> _queue = Future.value();

  /// Avisos del compte actual.
  List<RouteReminder> get reminders => List.unmodifiable(_reminders);

  /// L'avís de sortida puntual del compte actual, si n'hi ha cap de pendent.
  DepartureAlert? get departureAlert => _departureAlert;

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
        // Les notificacions push que mostra l'app també passen per aquí.
        onDidReceiveNotificationResponse: (response) =>
            PushNotificationsService.instance.onTapped(response.payload),
      );
      _ready = ready ?? false;
    } on Object catch (error) {
      debugPrint('No s’han pogut preparar les notificacions: $error');
      _ready = false;
    }

    _notificationsEnabled = notificationsEnabled;
    _session.addListener(_onSessionChanged);
    _settings.addListener(_onSettingsChanged);
    _trips.addListener(_onTripsChanged);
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

  /// Desa (o substitueix) l'avís de sortida puntual i el programa. Si ja ha
  /// passat l'hora de l'avís, només s'esborra l'avís anterior.
  Future<void> setDepartureAlert(DepartureAlert alert) async {
    await _ensureLoaded();
    final userId = _loadedUserId;
    if (userId == null) return;
    _departureAlert = alert.fireAt.isAfter(_clock()) ? alert : null;
    await _saveAlert(userId);
  }

  /// Cancel·la l'avís de sortida puntual.
  Future<void> cancelDepartureAlert() async {
    await _ensureLoaded();
    final userId = _loadedUserId;
    if (userId == null || _departureAlert == null) return;
    _departureAlert = null;
    await _saveAlert(userId);
  }

  Future<void> _saveAlert(String userId) async {
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final alert = _departureAlert;
      if (alert == null) {
        await prefs.remove(departureAlertKeyFor(userId));
      } else {
        await prefs.setString(
          departureAlertKeyFor(userId),
          jsonEncode(alert.toJson()),
        );
      }
    } on Object catch (error) {
      debugPrint('No s’ha pogut desar l’avís de sortida: $error');
    }
    await _reschedule();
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
    _departureAlert = userId == null ? null : await _readAlert(userId);
  }

  /// L'avís de sortida desat; `null` si no n'hi ha o ja ha caducat.
  Future<DepartureAlert?> _readAlert(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(departureAlertKeyFor(userId));
      if (raw == null) return null;
      final alert = DepartureAlert.fromJson(jsonDecode(raw));
      if (alert != null && alert.fireAt.isAfter(_clock())) return alert;
      await prefs.remove(departureAlertKeyFor(userId));
      return null;
    } on Object catch (error) {
      debugPrint('No s’ha pogut llegir l’avís de sortida: $error');
      return null;
    }
  }

  /// Oblida l'avís de sortida si ja ha passat l'hora.
  Future<void> _dropExpiredAlert() async {
    final alert = _departureAlert;
    final userId = _loadedUserId;
    if (alert == null || userId == null || alert.fireAt.isAfter(_clock())) {
      return;
    }
    _departureAlert = null;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(departureAlertKeyFor(userId));
    } on Object catch (error) {
      debugPrint('No s’ha pogut esborrar l’avís de sortida: $error');
    }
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

  /// Els trajectes programats han canviat (#274): es tornen a programar els
  /// seus avisos.
  void _onTripsChanged() => unawaited(_reschedule());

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
    await _dropExpiredAlert();
    if (!_ready) return;

    final active = notificationsEnabled ? _reminders : <RouteReminder>[];
    final alert = notificationsEnabled ? _departureAlert : null;
    final tripAlerts = notificationsEnabled
        ? _tripAlerts()
        : <(int, ScheduledTripAlert)>[];
    if (kIsWeb) {
      _scheduleNextOnWeb(active, alert, tripAlerts);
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
    for (final (id, tripAlert) in tripAlerts) {
      try {
        final next = tripAlert.next;
        await _plugin.zonedSchedule(
          id: id,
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
          title: tripAlert.trip.alertTitle,
          body: tripAlert.trip.alertBody,
          matchDateTimeComponents: tripAlert.weekly
              ? DateTimeComponents.dayOfWeekAndTime
              : null,
        );
      } on Object catch (error) {
        debugPrint('No s’ha pogut programar l’avís d’un trajecte: $error');
      }
    }
    if (alert == null) return;
    try {
      await _plugin.zonedSchedule(
        id: departureAlertNotificationId,
        scheduledDate: tz.TZDateTime.from(alert.fireAt, tz.local),
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: alert.notificationTitle,
        body: alert.notificationBody,
      );
    } on Object catch (error) {
      debugPrint('No s’ha pogut programar l’avís de sortida: $error');
    }
  }

  /// A la web: espera fins al proper avís (setmanal o de sortida), el mostra i
  /// programa el següent.
  void _scheduleNextOnWeb(
    List<RouteReminder> active,
    DepartureAlert? alert,
    List<(int, ScheduledTripAlert)> tripAlerts,
  ) {
    if (active.isEmpty && alert == null && tripAlerts.isEmpty) return;
    final now = _clock();
    final fires = [
      for (final reminder in active) (reminder, reminder.nextFire(now)),
    ];
    final alertFire = alert?.fireAt;
    final candidates = [
      for (final fire in fires) fire.$2,
      for (final (_, tripAlert) in tripAlerts) tripAlert.next,
      ?alertFire,
    ];
    final next = candidates.reduce((a, b) => a.isBefore(b) ? a : b);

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
      for (final (id, tripAlert) in tripAlerts) {
        if (tripAlert.next != next) continue;
        try {
          await _plugin.show(
            id: id,
            title: tripAlert.trip.alertTitle,
            body: tripAlert.trip.alertBody,
            notificationDetails: _details,
          );
        } on Object catch (error) {
          debugPrint('No s’ha pogut mostrar l’avís d’un trajecte: $error');
        }
      }
      if (alert != null && alertFire == next) {
        try {
          await _plugin.show(
            id: departureAlertNotificationId,
            title: alert.notificationTitle,
            body: alert.notificationBody,
            notificationDetails: _details,
          );
        } on Object catch (error) {
          debugPrint('No s’ha pogut mostrar l’avís de sortida: $error');
        }
        // Ja s'ha avisat: l'avís puntual no es repeteix.
        if (identical(_departureAlert, alert)) {
          final userId = _loadedUserId;
          _departureAlert = null;
          if (userId != null) await _saveAlert(userId);
          return;
        }
      }
      await _reschedule();
    });
  }

  /// Els avisos dels trajectes programats amb el seu identificador. Els
  /// trajectes que no es poden avisar (d'arribada sense durada) no en donen.
  List<(int, ScheduledTripAlert)> _tripAlerts() {
    final plan = ScheduledTripAlert.plan(_trips.trips, _clock());
    return [
      for (final (index, alert) in plan.indexed)
        if (scheduledTripAlertFirstId + index <= scheduledTripAlertLastId)
          (scheduledTripAlertFirstId + index, alert),
    ];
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
    _trips.removeListener(_onTripsChanged);
    super.dispose();
  }
}
