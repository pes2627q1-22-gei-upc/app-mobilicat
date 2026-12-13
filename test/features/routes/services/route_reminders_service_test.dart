import 'dart:convert';

import 'package:app_mobilicat/features/routes/model/departure_alert.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/route_reminder.dart';
import 'package:app_mobilicat/features/routes/services/route_reminders_service.dart';
import 'package:app_mobilicat/features/settings/services/settings_local_storage.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/session_fixture.dart';

RouteReminder _reminder(String routeId, {int minutes = 10}) =>
    RouteReminder.forRoute(
      routeId: routeId,
      routeName: 'Ruta $routeId',
      weekdays: const [Weekday.monday],
      targetTime: '08:30',
      timePreference: TimePreference.departAt,
      tripDuration: const Duration(minutes: 30),
      minutesBefore: minutes,
    );

/// Plugin de notificacions fals: només recorda què s'ha programat.
class _FakePlugin implements FlutterLocalNotificationsPlugin {
  /// Ids programats actualment (`zonedSchedule` afegeix; cancel·lar buida).
  final Map<int, String?> scheduled = {};
  int cancelAllCount = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    switch (invocation.memberName) {
      case #initialize:
        return Future<bool?>.value(true);
      case #cancelAllPendingNotifications:
        cancelAllCount++;
        scheduled.clear();
        return Future<void>.value();
      case #zonedSchedule:
        scheduled[invocation.namedArguments[#id] as int] =
            invocation.namedArguments[#title] as String?;
        return Future<void>.value();
    }
    return super.noSuchMethod(invocation);
  }
}

const int _alertId = RouteRemindersService.departureAlertNotificationId;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<RouteRemindersService> service({String userId = 'u1'}) async {
    final session = await testSession(userId: userId);
    return RouteRemindersService(
      session: session,
      settings: SettingsViewModel(localStorage: SettingsLocalStorage()),
    );
  }

  test('desa l’avís d’una ruta i el substitueix si es torna a desar', () async {
    final reminders = await service();
    await reminders.setReminder(_reminder('r1'));
    await reminders.setReminder(_reminder('r1', minutes: 30));

    expect(reminders.reminders, hasLength(1));
    expect(reminders.reminderFor('r1')!.minutesBefore, 30);
  });

  test('els avisos es conserven en tornar a obrir l’app', () async {
    await (await service()).setReminder(_reminder('r1', minutes: 15));

    final reopened = await service();
    await reopened.rename('r1', 'Ruta nova');
    expect(reopened.reminderFor('r1')!.minutesBefore, 15);
    expect(reopened.reminderFor('r1')!.routeName, 'Ruta nova');
  });

  test('cada compte té els seus avisos', () async {
    await (await service()).setReminder(_reminder('r1'));

    final other = await service(userId: 'u2');
    await other.remove('r1');
    expect(other.reminderFor('r1'), isNull);

    final first = await service();
    await first.rename('r1', 'Ruta r1');
    expect(first.reminderFor('r1'), isNotNull);
  });

  test('en esborrar la ruta, l’avís desapareix', () async {
    final reminders = await service();
    await reminders.setReminder(_reminder('r1'));
    await reminders.setReminder(_reminder('r2'));
    await reminders.remove('r1');

    expect(reminders.reminderFor('r1'), isNull);
    expect(reminders.reminderFor('r2'), isNotNull);
  });

  test('sense sessió no es desa res', () async {
    final session = await testSession(signedIn: false);
    final reminders = RouteRemindersService(
      session: session,
      settings: SettingsViewModel(localStorage: SettingsLocalStorage()),
    );
    await reminders.setReminder(_reminder('r1'));
    expect(reminders.reminders, isEmpty);
  });

  test('sense inicialitzar les notificacions, no es pot demanar permís', () {
    final reminders = RouteRemindersService();
    expect(reminders.requestPermission(), completion(isFalse));
  });

  group('avís de sortida puntual', () {
    final now = DateTime(2030, 1, 1, 8);
    DepartureAlert alert({int minutes = 25, String line = 'L3'}) =>
        DepartureAlert(
          fireAt: now.add(Duration(minutes: minutes)),
          leaveAt: now.add(Duration(minutes: minutes + 5)),
          lineName: line,
          stopName: 'Catalunya',
          destinationLabel: 'Feina',
        );

    late _FakePlugin plugin;
    late SettingsViewModel settings;

    Future<RouteRemindersService> ready({String userId = 'u1'}) async {
      final reminders = RouteRemindersService(
        session: await testSession(userId: userId),
        settings: settings,
        plugin: plugin,
        clock: () => now,
      );
      await reminders.init();
      return reminders;
    }

    setUp(() {
      plugin = _FakePlugin();
      settings = SettingsViewModel(localStorage: SettingsLocalStorage());
    });

    test('desa, substitueix i cancel·la l’avís', () async {
      final reminders = await ready();
      expect(reminders.departureAlert, isNull);

      await reminders.setDepartureAlert(alert());
      expect(reminders.departureAlert, alert());
      expect(plugin.scheduled.keys, [_alertId]);

      await reminders.setDepartureAlert(alert(minutes: 40, line: 'L5'));
      expect(reminders.departureAlert!.lineName, 'L5');
      expect(plugin.scheduled.keys, [_alertId]);

      await reminders.cancelDepartureAlert();
      expect(reminders.departureAlert, isNull);
      expect(plugin.scheduled, isEmpty);

      final reopened = await ready();
      expect(reopened.departureAlert, isNull);
    });

    test('es conserva per compte en tornar a obrir l’app', () async {
      await (await ready()).setDepartureAlert(alert());

      expect((await ready()).departureAlert, alert());
      expect(plugin.scheduled.keys, [_alertId]);
      expect((await ready(userId: 'u2')).departureAlert, isNull);
    });

    test('un avís caducat s’oblida en carregar', () async {
      final alerts = alert(minutes: -10);
      SharedPreferences.setMockInitialValues({
        RouteRemindersService.departureAlertKeyFor('u1'): jsonEncode(
          alerts.toJson(),
        ),
      });
      final reminders = await ready();

      expect(reminders.departureAlert, isNull);
      expect(plugin.scheduled, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(RouteRemindersService.departureAlertKeyFor('u1')),
        isNull,
      );
    });

    test('un avís desat amb dades malmeses s’ignora', () async {
      SharedPreferences.setMockInitialValues({
        RouteRemindersService.departureAlertKeyFor('u1'): '{no és json',
      });
      expect((await ready()).departureAlert, isNull);
    });

    test('un avís que ja ha passat no es desa i esborra l’anterior', () async {
      final reminders = await ready();
      await reminders.setDepartureAlert(alert());
      await reminders.setDepartureAlert(alert(minutes: -1));

      expect(reminders.departureAlert, isNull);
      expect(plugin.scheduled, isEmpty);
    });

    test('editar un avís de ruta no perd l’avís de sortida', () async {
      final reminders = await ready();
      await reminders.setDepartureAlert(alert());
      plugin.cancelAllCount = 0;

      await reminders.setReminder(_reminder('r1'));
      await reminders.setReminder(_reminder('r2'));

      expect(plugin.cancelAllCount, 2);
      expect(reminders.departureAlert, alert());
      expect(plugin.scheduled.keys, contains(_alertId));
      expect(plugin.scheduled.keys.where((id) => id != _alertId), [0, 1]);
      expect(
        plugin.scheduled.keys.where((id) => id != _alertId),
        everyElement(lessThan(_alertId)),
      );
    });

    test(
      'desactivar les notificacions el conserva però no el programa',
      () async {
        final reminders = await ready();
        await reminders.setDepartureAlert(alert());

        await settings.updateNotifications(notificationsEnabled: false);
        await pumpEventQueue();
        expect(plugin.scheduled, isEmpty);
        expect(reminders.departureAlert, alert());

        await reminders.setDepartureAlert(alert(minutes: 40));
        expect(plugin.scheduled, isEmpty);
        expect(reminders.departureAlert, alert(minutes: 40));

        await settings.updateNotifications(notificationsEnabled: true);
        await pumpEventQueue();
        expect(plugin.scheduled.keys, [_alertId]);
      },
    );

    test('sense plugin preparat es desa sense fallar', () async {
      final reminders = RouteRemindersService(
        session: await testSession(),
        settings: settings,
        clock: () => now,
      );
      await reminders.setDepartureAlert(alert());
      expect(reminders.departureAlert, alert());
    });

    test('sense sessió no es desa res', () async {
      final reminders = RouteRemindersService(
        session: await testSession(signedIn: false),
        settings: settings,
        plugin: plugin,
        clock: () => now,
      );
      await reminders.setDepartureAlert(alert());
      expect(reminders.departureAlert, isNull);
    });
  });
}
