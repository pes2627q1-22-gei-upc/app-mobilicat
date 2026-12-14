import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/route_reminder.dart';
import 'package:flutter_test/flutter_test.dart';

RouteReminder _reminder({
  Iterable<Weekday> weekdays = const [Weekday.monday],
  String targetTime = '08:30',
  TimePreference preference = TimePreference.departAt,
  Duration trip = const Duration(minutes: 40),
  int minutesBefore = 10,
}) => RouteReminder.forRoute(
  routeId: 'r1',
  routeName: 'Casa → Feina',
  weekdays: weekdays,
  targetTime: targetTime,
  timePreference: preference,
  tripDuration: trip,
  minutesBefore: minutesBefore,
);

void main() {
  group('hora de sortida', () {
    test('amb hora de sortida, és la mateixa hora', () {
      expect(_reminder().departureLabel, '08:30');
    });

    test('amb hora d’arribada, es resta la durada del trajecte', () {
      final reminder = _reminder(
        targetTime: '09:00',
        preference: TimePreference.arriveBy,
      );
      expect(reminder.departureLabel, '08:20');
    });

    test('arribar poc després de mitjanit vol dir sortir el dia abans', () {
      final reminder = _reminder(
        targetTime: '00:15',
        preference: TimePreference.arriveBy,
      );
      expect(reminder.departureLabel, '23:35');
      // Dilluns 00:15 d'arribada → diumenge 23:35 de sortida → avís a les
      // 23:25 del diumenge (final de la setmana).
      expect(reminder.weeklyFireMinutes, [6 * 1440 + 23 * 60 + 25]);
    });
  });

  test('un avís per dia, per ordre, uns minuts abans de sortir', () {
    final reminder = _reminder(
      weekdays: const [Weekday.friday, Weekday.monday],
      minutesBefore: 15,
    );
    expect(reminder.weekdays, [Weekday.monday, Weekday.friday]);
    expect(reminder.weeklyFireMinutes, [8 * 60 + 15, 4 * 1440 + 8 * 60 + 15]);
  });

  group('proper avís', () {
    // Dimecres 3 de desembre de 2025.
    final wednesday = DateTime(2025, 12, 3, 12);

    test('és el proper dia de la ruta, a l’hora de l’avís', () {
      final reminder = _reminder(
        weekdays: const [Weekday.monday, Weekday.friday],
      );
      expect(reminder.nextFire(wednesday), DateTime(2025, 12, 5, 8, 20));
    });

    test('si avui ja ha passat, és la setmana que ve', () {
      final reminder = _reminder(weekdays: const [Weekday.wednesday]);
      expect(reminder.nextFire(wednesday), DateTime(2025, 12, 10, 8, 20));
    });

    test('si avui encara no ha arribat, és avui', () {
      final reminder = _reminder(
        weekdays: const [Weekday.wednesday],
        targetTime: '18:00',
        minutesBefore: 30,
      );
      expect(reminder.nextFire(wednesday), DateTime(2025, 12, 3, 17, 30));
    });
  });

  test('es desa i es llegeix igual', () {
    final reminder = _reminder(
      weekdays: const [Weekday.tuesday, Weekday.thursday],
      minutesBefore: 5,
    );
    final read = RouteReminder.fromJson(reminder.toJson())!;
    expect(read.routeId, 'r1');
    expect(read.routeName, 'Casa → Feina');
    expect(read.weekdays, [Weekday.tuesday, Weekday.thursday]);
    expect(read.departureMinute, reminder.departureMinute);
    expect(read.minutesBefore, 5);
  });

  test('dades malformades no es llegeixen', () {
    expect(RouteReminder.fromJson(null), isNull);
    expect(RouteReminder.fromJson({'routeId': 'r1'}), isNull);
    expect(
      RouteReminder.fromJson({
        'routeId': 'r1',
        'weekdays': <String>[],
        'departureMinute': 500,
        'minutesBefore': 10,
      }),
      isNull,
    );
  });

  test('el text de la notificació diu quan cal sortir', () {
    final reminder = _reminder();
    expect(reminder.notificationTitle, 'Hora de sortir: Casa → Feina');
    expect(
      reminder.notificationBody,
      'Surt d’aquí a 10 minuts, a les 08:30, per arribar a temps.',
    );
  });
}
