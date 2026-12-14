import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const _origin = ScheduledTripPlace(
  name: 'Plaça Catalunya',
  point: LatLng(41.387, 2.17),
);
const _destination = ScheduledTripPlace(name: 'Campus Nord');

ScheduledTrip _trip({
  ScheduledTripRecurrence recurrence = ScheduledTripRecurrence.once,
  Set<Weekday> weekdays = const {},
  DateTime? startDate,
}) => ScheduledTrip(
  id: 'st_1',
  name: 'Feina',
  origin: _origin,
  destination: _destination,
  timeMode: ScheduledTripTimeMode.arriveBy,
  minuteOfDay: 9 * 60,
  startDate: startDate ?? DateTime(2026, 12, 14),
  recurrence: recurrence,
  weekdays: weekdays,
  favouriteRouteId: 'fr_9',
  alertMinutesBefore: 10,
  durationMinutes: 35,
  syncToGoogle: true,
  googleEventId: 'abc123',
);

/// Trajectes programats (US #269).
void main() {
  group('recurrència', () {
    test('un sol cop només passa el seu dia', () {
      final trip = _trip();
      expect(trip.occursOn(DateTime(2026, 12, 14, 23, 30)), isTrue);
      expect(trip.occursOn(DateTime(2026, 12, 13)), isFalse);
      expect(trip.occursOn(DateTime(2026, 12, 15)), isFalse);
      expect(trip.occursOn(DateTime(2027, 12, 14)), isFalse);
    });

    test('setmanal passa els dies triats i no abans de la data d’inici', () {
      // 14/12/2026 és dilluns.
      final trip = _trip(
        recurrence: ScheduledTripRecurrence.weekly,
        weekdays: {Weekday.monday, Weekday.wednesday},
      );
      expect(trip.occursOn(DateTime(2026, 12, 14)), isTrue);
      expect(trip.occursOn(DateTime(2026, 12, 15)), isFalse);
      expect(trip.occursOn(DateTime(2026, 12, 16)), isTrue);
      expect(trip.occursOn(DateTime(2026, 12, 21)), isTrue);
      // Dilluns anterior a l'inici.
      expect(trip.occursOn(DateTime(2026, 12, 7)), isFalse);
      expect(trip.occursOn(DateTime(2026, 11, 2)), isFalse);
    });

    test('setmanal sense dies no passa mai', () {
      final trip = _trip(recurrence: ScheduledTripRecurrence.weekly);
      expect(
        trip.occurrencesBetween(DateTime(2026, 12), DateTime(2027)),
        isEmpty,
      );
    });

    test('occurrencesBetween inclou els dos extrems', () {
      final trip = _trip(
        recurrence: ScheduledTripRecurrence.weekly,
        weekdays: {Weekday.monday, Weekday.sunday},
      );
      expect(
        trip.occurrencesBetween(DateTime(2026, 12, 14), DateTime(2026, 12, 27)),
        [
          DateTime(2026, 12, 14),
          DateTime(2026, 12, 20),
          DateTime(2026, 12, 21),
          DateTime(2026, 12, 27),
        ],
      );
      expect(
        _trip().occurrencesBetween(
          DateTime(2026, 12, 14),
          DateTime(2026, 12, 14),
        ),
        [DateTime(2026, 12, 14)],
      );
      expect(
        _trip().occurrencesBetween(
          DateTime(2026, 12, 15),
          DateTime(2026, 12, 14),
        ),
        isEmpty,
      );
    });
  });

  group('etiquetes', () {
    test('hora i recurrència', () {
      expect(_trip().scheduleLabel, 'Arribada 09:00');
      expect(
        _trip()
            .copyWith(
              timeMode: ScheduledTripTimeMode.departAt,
              minuteOfDay: 8 * 60 + 15,
            )
            .scheduleLabel,
        'Sortida 08:15',
      );
      expect(_trip().recurrenceLabel, 'Només aquest dia');
      expect(
        _trip(
          recurrence: ScheduledTripRecurrence.weekly,
          weekdays: {
            Weekday.monday,
            Weekday.tuesday,
            Weekday.wednesday,
            Weekday.thursday,
            Weekday.friday,
          },
        ).recurrenceLabel,
        'Feiners',
      );
      expect(
        _trip(
          recurrence: ScheduledTripRecurrence.weekly,
          weekdays: {Weekday.sunday, Weekday.monday},
        ).recurrenceLabel,
        'Dl Dg',
      );
    });

    test('dates', () {
      expect(ScheduledTrip.formatIsoDate(DateTime(2026, 1, 5)), '2026-01-05');
      expect(
        ScheduledTrip.formatDisplayDate(DateTime(2026, 1, 5)),
        '05/01/2026',
      );
    });
  });

  group('JSON', () {
    test('ida i tornada', () {
      final trip = _trip(
        recurrence: ScheduledTripRecurrence.weekly,
        weekdays: {Weekday.wednesday, Weekday.monday},
      );
      final json = trip.toJson();
      expect(json['time'], '09:00');
      expect(json['startDate'], '2026-12-14');
      expect(json['timeMode'], 'ARRIVE_BY');
      expect(json['recurrence'], 'WEEKLY');
      expect(json['weekdays'], ['monday', 'wednesday']);
      expect(json['durationMinutes'], 35);
      expect(ScheduledTrip.tryFromJson(json), trip);
    });

    test('un trajecte desat abans de la durada es continua llegint', () {
      final json = _trip().toJson()..remove('durationMinutes');
      final trip = ScheduledTrip.tryFromJson(json)!;
      expect(trip.durationMinutes, isNull);
      expect(trip.toJson().containsKey('durationMinutes'), isFalse);
      expect(
        ScheduledTrip.tryFromJson({...json, 'durationMinutes': 42.0})!
            .durationMinutes,
        42,
      );
    });

    test('copyWith conserva la durada i canvia l’id', () {
      final copy = _trip().copyWith(id: 'x', name: 'Altre');
      expect(copy.id, 'x');
      expect(copy.durationMinutes, 35);
    });

    test('un trajecte nou no envia id i un sol cop no envia dies', () {
      final json = ScheduledTrip(
        id: '',
        name: 'Metge',
        origin: _origin,
        destination: _destination,
        timeMode: ScheduledTripTimeMode.departAt,
        minuteOfDay: 8 * 60 + 15,
        startDate: DateTime(2026, 12, 20),
      ).toJson();
      expect(json.containsKey('id'), isFalse);
      expect(json.containsKey('weekdays'), isFalse);
      expect(json.containsKey('alertMinutesBefore'), isFalse);
      expect(json.containsKey('durationMinutes'), isFalse);
      expect(json['syncToGoogle'], isFalse);
      expect(ScheduledTrip.tryFromJson(json), isNull, reason: 'sense id');
    });

    test('lectura tolerant', () {
      final trip = ScheduledTrip.tryFromJson({
        'id': 7,
        'name': ' Feina ',
        'origin': {'name': 'A', 'lat': 41, 'lon': 'x'},
        'destination': {'name': 'B'},
        'timeMode': 'whatever',
        'time': '9:05:00',
        'startDate': '2026-12-14T00:00:00Z',
        'recurrence': 'weekly',
        'weekdays': ['Monday', 'someday', 3],
        'alertMinutesBefore': 0,
        'durationMinutes': 0,
        'googleEventId': '',
      })!;
      expect(trip.id, '7');
      expect(trip.name, 'Feina');
      expect(trip.origin.point, isNull);
      expect(trip.timeMode, ScheduledTripTimeMode.departAt);
      expect(trip.minuteOfDay, 9 * 60 + 5);
      expect(trip.startDate, DateTime(2026, 12, 14));
      expect(trip.recurrence, ScheduledTripRecurrence.weekly);
      expect(trip.weekdays, {Weekday.monday});
      expect(trip.alertMinutesBefore, isNull);
      expect(trip.durationMinutes, isNull);
      expect(trip.syncToGoogle, isFalse);
      expect(trip.googleEventId, isNull);
    });

    test('rebutja el que no es pot suplir', () {
      final valid = _trip().toJson();
      expect(ScheduledTrip.tryFromJson(null), isNull);
      expect(ScheduledTrip.tryFromJson('x'), isNull);
      for (final (key, value) in [
        ('name', ' '),
        ('origin', 'A'),
        ('destination', {'lat': 1}),
        ('time', '25:00'),
        ('time', null),
        ('startDate', '2026-02-31'),
        ('startDate', 'demà'),
      ]) {
        expect(
          ScheduledTrip.tryFromJson({...valid, key: value}),
          isNull,
          reason: '$key = $value',
        );
      }
    });

    test('listFromJson ignora els trajectes il·legibles', () {
      final list = ScheduledTrip.listFromJson([
        _trip().toJson(),
        3,
        <String, dynamic>{},
      ]);
      expect(list, [_trip()]);
      expect(ScheduledTrip.listFromJson(null), isEmpty);
    });
  });
}
