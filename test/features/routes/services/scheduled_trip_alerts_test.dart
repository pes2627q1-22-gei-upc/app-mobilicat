import 'package:app_mobilicat/features/routes/model/departure_alert.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/route_reminder.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/services/route_reminders_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_store.dart';
import 'package:app_mobilicat/features/settings/services/settings_local_storage.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/session_fixture.dart';

class _Scheduled {
  _Scheduled(this.title, this.body, this.date, this.match);

  final String? title;
  final String? body;
  final DateTime date;
  final DateTimeComponents? match;
}

/// Plugin de notificacions fals que recorda què s'ha programat.
class _FakePlugin implements FlutterLocalNotificationsPlugin {
  final Map<int, _Scheduled> scheduled = {};

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final args = invocation.namedArguments;
    switch (invocation.memberName) {
      case #initialize:
        return Future<bool?>.value(true);
      case #cancelAllPendingNotifications:
        scheduled.clear();
        return Future<void>.value();
      case #zonedSchedule:
        scheduled[args[#id] as int] = _Scheduled(
          args[#title] as String?,
          args[#body] as String?,
          args[#scheduledDate] as DateTime,
          args[#matchDateTimeComponents] as DateTimeComponents?,
        );
        return Future<void>.value();
    }
    return super.noSuchMethod(invocation);
  }
}

class _MemoryStore implements ScheduledTripsStore {
  final data = <String, List<ScheduledTrip>>{};

  @override
  Future<List<ScheduledTrip>> load(String userId) async =>
      List.of(data[userId] ?? const []);

  @override
  Future<void> save(String userId, List<ScheduledTrip> trips) async =>
      data[userId] = List.of(trips);
}

/// Dilluns 14/12/2026, 07:00.
final DateTime _now = DateTime(2026, 12, 14, 7);

ScheduledTrip _trip({
  String name = 'Metge',
  ScheduledTripTimeMode mode = ScheduledTripTimeMode.departAt,
  int minute = 8 * 60 + 15,
  DateTime? start,
  ScheduledTripRecurrence recurrence = ScheduledTripRecurrence.once,
  Set<Weekday> weekdays = const {},
  int? alert = 10,
  int? duration,
}) => ScheduledTrip(
  id: '',
  name: name,
  origin: const ScheduledTripPlace(name: 'Casa'),
  destination: const ScheduledTripPlace(name: 'Hospital Clínic'),
  timeMode: mode,
  minuteOfDay: minute,
  startDate: start ?? DateTime(2026, 12, 15),
  recurrence: recurrence,
  weekdays: weekdays,
  alertMinutesBefore: alert,
  durationMinutes: duration,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late _FakePlugin plugin;
  late SettingsViewModel settings;
  late ScheduledTripsService trips;
  late RouteRemindersService reminders;

  Future<void> ready() async {
    plugin = _FakePlugin();
    settings = SettingsViewModel(localStorage: SettingsLocalStorage());
    final session = await testSession();
    trips = ScheduledTripsService(session: session, store: _MemoryStore());
    await trips.init();
    reminders = RouteRemindersService(
      session: session,
      settings: settings,
      plugin: plugin,
      clock: () => _now,
      scheduledTrips: trips,
    );
    await reminders.init();
  }

  Future<void> add(ScheduledTrip trip) async {
    await trips.add(trip);
    await pumpEventQueue();
  }

  List<_Scheduled> tripAlerts() => [
    for (final entry in plugin.scheduled.entries)
      if (entry.key >= 800000 && entry.key <= 899999) entry.value,
  ];

  test('sortida a una hora: avisa els minuts d’antelació abans', () async {
    await ready();
    await add(_trip());

    final alert = tripAlerts().single;
    expect(alert.date, DateTime(2026, 12, 15, 8, 5));
    expect(alert.match, isNull);
    expect(alert.title, 'Surt cap a Metge d’aquí a 10 min');
    expect(alert.body, 'Surt a les 08:15 cap a Hospital Clínic.');
  });

  test('arribada a una hora: surt la durada abans', () async {
    await ready();
    await add(
      _trip(mode: ScheduledTripTimeMode.arriveBy, minute: 9 * 60, duration: 35),
    );

    final alert = tripAlerts().single;
    // 09:00 - 35 min = 08:25 de sortida; - 10 min = 08:15.
    expect(alert.date, DateTime(2026, 12, 15, 8, 15));
    expect(
      alert.body,
      'Has de sortir a les 08:25 per arribar a les 09:00 a Hospital Clínic.',
    );
  });

  test('d’arribada sense durada no s’avisa', () async {
    await ready();
    await add(_trip(mode: ScheduledTripTimeMode.arriveBy, minute: 9 * 60));

    expect(tripAlerts(), isEmpty);
  });

  test('un trajecte sense avís no programa res', () async {
    await ready();
    await add(_trip(alert: null));

    expect(tripAlerts(), isEmpty);
  });

  test('setmanal: un avís setmanal per dia, a partir d’avui', () async {
    await ready();
    await add(
      _trip(
        recurrence: ScheduledTripRecurrence.weekly,
        weekdays: {Weekday.monday, Weekday.wednesday},
        start: DateTime(2026, 12),
        minute: 8 * 60,
      ),
    );

    final dates = tripAlerts().map((a) => a.date).toList();
    // Dilluns 14 a les 07:50 encara no ha passat; dimecres 16.
    expect(dates, [
      DateTime(2026, 12, 14, 7, 50),
      DateTime(2026, 12, 16, 7, 50),
    ]);
    expect(
      tripAlerts().map((a) => a.match),
      everyElement(DateTimeComponents.dayOfWeekAndTime),
    );
  });

  test(
    'setmanal: si l’avís d’avui ja ha passat, va a la setmana vinent',
    () async {
      await ready();
      await add(
        _trip(
          recurrence: ScheduledTripRecurrence.weekly,
          weekdays: {Weekday.monday},
          start: DateTime(2026, 12),
          minute: 7 * 60 + 5,
        ),
      );

      expect(tripAlerts().single.date, DateTime(2026, 12, 21, 6, 55));
    },
  );

  test('setmanal: no avisa abans del primer dia', () async {
    await ready();
    await add(
      _trip(
        recurrence: ScheduledTripRecurrence.weekly,
        weekdays: {Weekday.monday},
        start: DateTime(2026, 12, 28),
        minute: 8 * 60,
      ),
    );

    expect(tripAlerts().single.date, DateTime(2026, 12, 28, 7, 50));
  });

  test('si cal sortir després de mitjanit, l’avís cau el dia abans', () async {
    await ready();
    await add(
      _trip(
        mode: ScheduledTripTimeMode.arriveBy,
        minute: 20,
        duration: 30,
        recurrence: ScheduledTripRecurrence.weekly,
        weekdays: {Weekday.monday},
        start: DateTime(2026, 12),
      ),
    );

    final alert = tripAlerts().single;
    // Arriba a les 00:20 de dilluns, surt a les 23:50 de diumenge i
    // s'avisa a les 23:40.
    expect(alert.date, DateTime(2026, 12, 20, 23, 40));
    expect(
      alert.body,
      'Has de sortir a les 23:50 per arribar a les 00:20 a Hospital Clínic.',
    );
  });

  test('d’un sol cop que ja ha passat no es programa', () async {
    await ready();
    await add(_trip(start: DateTime(2026, 12, 14), minute: 7 * 60 + 5));
    expect(tripAlerts(), isEmpty);

    await add(_trip(name: 'Demà', start: DateTime(2026, 12, 15)));
    expect(tripAlerts(), hasLength(1));
  });

  test('els ids són a la franja reservada i no trepitgen res més', () async {
    await ready();
    await reminders.setReminder(
      RouteReminder.forRoute(
        routeId: 'r1',
        routeName: 'Ruta',
        weekdays: const [Weekday.monday],
        targetTime: '08:30',
        timePreference: TimePreference.departAt,
        tripDuration: const Duration(minutes: 30),
        minutesBefore: 10,
      ),
    );
    await reminders.setDepartureAlert(
      DepartureAlert(
        fireAt: _now.add(const Duration(minutes: 20)),
        leaveAt: _now.add(const Duration(minutes: 25)),
        lineName: 'L3',
        stopName: 'Catalunya',
      ),
    );
    await add(
      _trip(
        recurrence: ScheduledTripRecurrence.weekly,
        weekdays: {Weekday.monday, Weekday.friday},
      ),
    );
    await add(_trip(name: 'Altre'));

    expect(plugin.scheduled.keys.toSet(), {
      0,
      800000,
      800001,
      800002,
      RouteRemindersService.departureAlertNotificationId,
    });
  });

  test('canviar els trajectes reprograma els avisos', () async {
    await ready();
    await add(_trip());
    expect(tripAlerts(), hasLength(1));

    final saved = trips.trips.single;
    await trips.update(saved.copyWith(alertMinutesBefore: () => 5));
    await pumpEventQueue();
    expect(tripAlerts().single.date, DateTime(2026, 12, 15, 8, 10));

    await trips.remove(saved.id);
    await pumpEventQueue();
    expect(tripAlerts(), isEmpty);
  });

  test('amb les notificacions apagades no se’n programa cap', () async {
    await ready();
    await add(_trip());

    await settings.updateNotifications(notificationsEnabled: false);
    await pumpEventQueue();
    expect(plugin.scheduled, isEmpty);

    await add(_trip(name: 'Altre'));
    expect(plugin.scheduled, isEmpty);

    await settings.updateNotifications(notificationsEnabled: true);
    await pumpEventQueue();
    expect(tripAlerts(), hasLength(2));
  });
}
