import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/route_reminder.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:flutter/foundation.dart';

/// Un avís de sortida d'un trajecte programat, a punt per programar (US #274).
///
/// Un trajecte d'un sol cop dóna un avís; un de setmanal, un per dia de la
/// setmana. Només hi ha avís si [ScheduledTrip.canAlert].
@immutable
class ScheduledTripAlert {
  const ScheduledTripAlert({
    required this.trip,
    required this.next,
    required this.weekly,
    required this.minuteOfWeek,
  });

  /// Els avisos de [trips] a partir de [now], en l'ordre dels trajectes i,
  /// dins de cada trajecte, de dilluns a diumenge. L'ordre és estable: el
  /// servei en treu els identificadors de les notificacions.
  ///
  /// - L'avís surt a l'hora de sortir menys els minuts d'antelació; si això
  ///   passa de mitjanit, cau el dia abans.
  /// - Un trajecte d'un sol cop sense avís futur (ja ha passat) no en dóna.
  /// - Un de setmanal avisa cada setmana, però mai abans que sigui el seu
  ///   primer dia (`startDate`).
  static List<ScheduledTripAlert> plan(
    Iterable<ScheduledTrip> trips,
    DateTime now,
  ) {
    final alerts = <ScheduledTripAlert>[];
    for (final trip in trips) {
      final leave = trip.leaveMinute;
      final before = trip.alertMinutesBefore;
      if (leave == null || before == null) continue;
      final offset = leave - before;
      final start = ScheduledTrip.dateOnly(trip.startDate);

      if (trip.recurrence == ScheduledTripRecurrence.once) {
        final fire = DateTime(start.year, start.month, start.day, 0, offset);
        if (fire.isAfter(now)) {
          alerts.add(
            ScheduledTripAlert(
              trip: trip,
              next: fire,
              weekly: false,
              minuteOfWeek: 0,
            ),
          );
        }
        continue;
      }

      for (final day in Weekday.values) {
        if (!trip.weekdays.contains(day)) continue;
        final ahead = (day.index - (start.weekday - 1)) % 7;
        final first = DateTime(
          start.year,
          start.month,
          start.day + ahead,
          0,
          offset,
        );
        final minuteOfWeek = (day.index * 1440 + offset) % (7 * 1440);
        alerts.add(
          ScheduledTripAlert(
            trip: trip,
            next: first.isAfter(now)
                ? first
                : RouteReminder.nextOccurrence(minuteOfWeek, now),
            weekly: true,
            minuteOfWeek: minuteOfWeek,
          ),
        );
      }
    }
    return alerts;
  }

  final ScheduledTrip trip;

  /// El proper cop que s'ha d'avisar.
  final DateTime next;

  /// Si es repeteix cada setmana.
  final bool weekly;

  /// Si [weekly], el moment de la setmana, en minuts des de dilluns a les
  /// 00:00.
  final int minuteOfWeek;
}
