import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/route_reminder.dart';
import 'package:app_mobilicat/features/routes/services/route_reminders_service.dart';
import 'package:app_mobilicat/features/settings/services/settings_local_storage.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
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
}
