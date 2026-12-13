import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';

/// Dilluns.
final DateTime sampleToday = DateTime(2026, 12, 14);

/// Trajectes d'exemple per als tests i les previsualitzacions del calendari.
List<ScheduledTrip> sampleScheduledTrips() => [
  ScheduledTrip(
    id: 'st_1',
    name: 'Feina',
    origin: const ScheduledTripPlace(name: 'Plaça Catalunya'),
    destination: const ScheduledTripPlace(name: 'Campus Nord'),
    timeMode: ScheduledTripTimeMode.arriveBy,
    minuteOfDay: 9 * 60,
    startDate: DateTime(2026, 12),
    recurrence: ScheduledTripRecurrence.weekly,
    weekdays: const {
      Weekday.monday,
      Weekday.tuesday,
      Weekday.wednesday,
      Weekday.thursday,
      Weekday.friday,
    },
    alertMinutesBefore: 10,
    syncToGoogle: true,
    googleEventId: 'abc123',
  ),
  ScheduledTrip(
    id: 'st_2',
    name: 'Metge',
    origin: const ScheduledTripPlace(name: 'Sants Estació'),
    destination: const ScheduledTripPlace(name: 'Hospital Clínic'),
    timeMode: ScheduledTripTimeMode.departAt,
    minuteOfDay: 8 * 60 + 15,
    startDate: DateTime(2026, 12, 14),
  ),
];
