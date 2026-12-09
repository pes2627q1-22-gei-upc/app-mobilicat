import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:flutter/foundation.dart';

/// Minuts d'antelació que l'usuari pot triar per a l'avís d'una ruta.
const List<int> routeReminderOptions = [5, 10, 15, 30];

/// Avís abans de l'hora de sortida d'una ruta desada (US #51).
///
/// Es desa al dispositiu amb el que cal per programar-lo: els dies de la
/// ruta, l'hora de sortida i quants minuts abans s'ha d'avisar.
@immutable
class RouteReminder {
  const RouteReminder({
    required this.routeId,
    required this.routeName,
    required this.weekdays,
    required this.departureMinute,
    required this.minutesBefore,
  });

  /// Avís d'una ruta que es fa [weekdays] a [targetTime] (`HH:MM`).
  ///
  /// Si [targetTime] és l'hora d'arribada, la sortida és [tripDuration] abans.
  factory RouteReminder.forRoute({
    required String routeId,
    required String routeName,
    required Iterable<Weekday> weekdays,
    required String targetTime,
    required TimePreference timePreference,
    required Duration tripDuration,
    required int minutesBefore,
  }) {
    final target = parseMinuteOfDay(targetTime) ?? 0;
    final departure = timePreference == TimePreference.arriveBy
        ? target - tripDuration.inMinutes
        : target;
    return RouteReminder(
      routeId: routeId,
      routeName: routeName,
      weekdays: [
        for (final day in Weekday.values)
          if (weekdays.contains(day)) day,
      ],
      departureMinute: departure,
      minutesBefore: minutesBefore,
    );
  }

  /// Llegeix un avís desat. Retorna `null` si les dades no són vàlides.
  static RouteReminder? fromJson(Object? json) {
    if (json is! Map) return null;
    final routeId = json['routeId'];
    final departure = json['departureMinute'];
    final minutes = json['minutesBefore'];
    final days = json['weekdays'];
    if (routeId is! String || departure is! int || minutes is! int) {
      return null;
    }
    final weekdays = [
      if (days is List)
        for (final day in days) ?Weekday.fromApi(day),
    ];
    if (weekdays.isEmpty) return null;
    return RouteReminder(
      routeId: routeId,
      routeName: json['routeName']?.toString() ?? '',
      weekdays: weekdays,
      departureMinute: departure,
      minutesBefore: minutes,
    );
  }

  static const int _minutesPerDay = 24 * 60;
  static const int _minutesPerWeek = 7 * _minutesPerDay;

  final String routeId;
  final String routeName;

  /// Dies que es fa la ruta.
  final List<Weekday> weekdays;

  /// Hora de sortida, en minuts des de les 00:00 de cada dia de la ruta.
  /// Pot ser negativa: per arribar poc després de mitjanit cal sortir el dia
  /// abans.
  final int departureMinute;

  final int minutesBefore;

  /// Hora de sortida `HH:MM`.
  String get departureLabel {
    final minute =
        (departureMinute % _minutesPerDay + _minutesPerDay) % _minutesPerDay;
    return '${(minute ~/ 60).toString().padLeft(2, '0')}:'
        '${(minute % 60).toString().padLeft(2, '0')}';
  }

  /// Moments de la setmana en què s'avisa, en minuts des de dilluns a les
  /// 00:00 (de 0 a 10079), per ordre.
  List<int> get weeklyFireMinutes {
    final minutes = {
      for (final day in weekdays)
        ((day.index * _minutesPerDay + departureMinute - minutesBefore) %
                    _minutesPerWeek +
                _minutesPerWeek) %
            _minutesPerWeek,
    }.toList()..sort();
    return minutes;
  }

  /// El proper avís després de [now] (hora local).
  DateTime nextFire(DateTime now) {
    DateTime? next;
    for (final minute in weeklyFireMinutes) {
      final fire = nextOccurrence(minute, now);
      if (next == null || fire.isBefore(next)) next = fire;
    }
    return next!;
  }

  /// El proper moment després de [now] que cau [minuteOfWeek] minuts després
  /// del dilluns a les 00:00.
  static DateTime nextOccurrence(int minuteOfWeek, DateTime now) {
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    final day = minuteOfWeek ~/ _minutesPerDay;
    final minute = minuteOfWeek % _minutesPerDay;
    final fire = DateTime(
      monday.year,
      monday.month,
      monday.day + day,
      minute ~/ 60,
      minute % 60,
    );
    if (fire.isAfter(now)) return fire;
    return DateTime(
      monday.year,
      monday.month,
      monday.day + day + 7,
      minute ~/ 60,
      minute % 60,
    );
  }

  /// Títol de la notificació.
  String get notificationTitle => tr('Hora de sortir: {0}', [routeName]);

  /// Text de la notificació.
  String get notificationBody => tr(
    'Surt d’aquí a {0} minuts, a les {1}, per arribar a temps.',
    [minutesBefore, departureLabel],
  );

  RouteReminder copyWith({String? routeName, int? minutesBefore}) =>
      RouteReminder(
        routeId: routeId,
        routeName: routeName ?? this.routeName,
        weekdays: weekdays,
        departureMinute: departureMinute,
        minutesBefore: minutesBefore ?? this.minutesBefore,
      );

  Map<String, dynamic> toJson() => {
    'routeId': routeId,
    'routeName': routeName,
    'weekdays': [for (final day in weekdays) day.apiValue],
    'departureMinute': departureMinute,
    'minutesBefore': minutesBefore,
  };

  /// Minuts des de les 00:00 d'una hora `HH:MM` (o `HH:MM:SS`).
  static int? parseMinuteOfDay(String time) {
    final parts = time.split(':');
    if (parts.length < 2) return null;
    final hours = int.tryParse(parts[0]);
    final minutes = int.tryParse(parts[1]);
    if (hours == null || minutes == null) return null;
    return hours * 60 + minutes;
  }
}
