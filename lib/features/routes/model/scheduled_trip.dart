import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Minuts d'antelació que l'usuari pot triar per a l'avís d'un trajecte
/// programat.
const List<int> scheduledTripAlertOptions = [5, 10, 15];

/// Si l'hora d'un trajecte programat és d'arribada o de sortida.
enum ScheduledTripTimeMode {
  arriveBy('ARRIVE_BY', 'Arribar a les'),
  departAt('DEPART_AT', 'Sortir a les');

  ScheduledTripTimeMode(this.apiValue, this.labelCa);

  final String apiValue;
  final String labelCa;

  /// Text del selector («Arribar a les»), traduït.
  String get label => tr(labelCa);

  static ScheduledTripTimeMode? fromApi(Object? value) {
    for (final mode in ScheduledTripTimeMode.values) {
      if (mode.apiValue == value?.toString().toUpperCase()) return mode;
    }
    return null;
  }
}

/// Com es repeteix un trajecte programat.
enum ScheduledTripRecurrence {
  /// Només el dia de [ScheduledTrip.startDate].
  once('ONCE'),

  /// Cada setmana els dies de [ScheduledTrip.weekdays], a partir de
  /// [ScheduledTrip.startDate].
  weekly('WEEKLY');

  ScheduledTripRecurrence(this.apiValue);

  final String apiValue;

  static ScheduledTripRecurrence? fromApi(Object? value) {
    for (final recurrence in ScheduledTripRecurrence.values) {
      if (recurrence.apiValue == value?.toString().toUpperCase()) {
        return recurrence;
      }
    }
    return null;
  }
}

/// Origen o destí d'un trajecte programat: el nom que veu l'usuari i, si
/// se'n coneix, el punt.
@immutable
class ScheduledTripPlace {
  const ScheduledTripPlace({required this.name, this.point});

  /// `{"name": "...", "lat": 41.38, "lon": 2.17}`; `lat` i `lon` són
  /// opcionals. Retorna null si no hi ha nom.
  static ScheduledTripPlace? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['name']?.toString().trim() ?? '';
    if (name.isEmpty) return null;
    final lat = json['lat'];
    final lon = json['lon'];
    return ScheduledTripPlace(
      name: name,
      point: lat is num && lon is num
          ? LatLng(lat.toDouble(), lon.toDouble())
          : null,
    );
  }

  final String name;
  final LatLng? point;

  Map<String, dynamic> toJson() => {
    'name': name,
    if (point != null) 'lat': point!.latitude,
    if (point != null) 'lon': point!.longitude,
  };

  @override
  bool operator ==(Object other) =>
      other is ScheduledTripPlace && other.name == name && other.point == point;

  @override
  int get hashCode => Object.hash(name, point);
}

/// Trajecte programat al calendari (US #269): una hora d'arribada o de
/// sortida, un dia o uns dies de la setmana, i un avís opcional.
///
/// Les dates són sempre de calendari (sense hora) i en hora local.
///
/// ## JSON del backend (#271)
///
/// `GET/POST /me/scheduled-trips` i `PATCH/DELETE /me/scheduled-trips/{id}`
/// (vegeu `ScheduledTripsApiService`). `syncToGoogle` i `googleEventId` són
/// una proposta per a #275: el backend encara no els desa.
///
/// ```json
/// {
///   "id": "st_123",
///   "name": "Feina",
///   "origin": {"name": "Plaça Catalunya", "lat": 41.387, "lon": 2.17},
///   "destination": {"name": "Campus Nord"},
///   "timeMode": "ARRIVE_BY",
///   "time": "09:00",
///   "startDate": "2026-12-14",
///   "recurrence": "WEEKLY",
///   "weekdays": ["monday", "wednesday"],
///   "favouriteRouteId": "fr_9",
///   "alertMinutesBefore": 10,
///   "durationMinutes": 35,
///   "syncToGoogle": true,
///   "googleEventId": "abc123"
/// }
/// ```
///
/// - `timeMode`: `ARRIVE_BY` o `DEPART_AT`. `time`: `HH:MM`.
/// - `recurrence`: `ONCE` (només el dia `startDate`; `weekdays` s'ignora) o
///   `WEEKLY` (els `weekdays`, des de `startDate`).
/// - `weekdays`: `monday`...`sunday`, com a les rutes desades.
/// - `durationMinutes`: durada prevista del trajecte, en minuts; serveix per
///   saber quan cal sortir si l'hora és d'arribada.
/// - `favouriteRouteId`, `alertMinutesBefore`, `durationMinutes`,
///   `googleEventId`: opcionals, `null` o absents si no n'hi ha.
///   `syncToGoogle` és `false` si falta.
@immutable
class ScheduledTrip {
  const ScheduledTrip({
    required this.id,
    required this.name,
    required this.origin,
    required this.destination,
    required this.timeMode,
    required this.minuteOfDay,
    required this.startDate,
    this.recurrence = ScheduledTripRecurrence.once,
    this.weekdays = const {},
    this.favouriteRouteId,
    this.alertMinutesBefore,
    this.durationMinutes,
    this.syncToGoogle = false,
    this.googleEventId,
  });

  /// Llegeix un trajecte del JSON del backend. Retorna null si falta el que
  /// no es pot suplir (id, nom, origen, destí, hora o data); la resta es
  /// tolera: una recurrència desconeguda és `ONCE` i els dies desconeguts
  /// s'ignoren.
  static ScheduledTrip? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id']?.toString() ?? '';
    final name = json['name']?.toString().trim() ?? '';
    final origin = ScheduledTripPlace.tryFromJson(json['origin']);
    final destination = ScheduledTripPlace.tryFromJson(json['destination']);
    final minute = parseMinuteOfDay(json['time']);
    final startDate = parseDate(json['startDate']);
    if (id.isEmpty ||
        name.isEmpty ||
        origin == null ||
        destination == null ||
        minute == null ||
        startDate == null) {
      return null;
    }
    final weekdays = json['weekdays'];
    final alert = json['alertMinutesBefore'];
    final duration = json['durationMinutes'];
    final googleEventId = json['googleEventId']?.toString();
    return ScheduledTrip(
      id: id,
      name: name,
      origin: origin,
      destination: destination,
      timeMode:
          ScheduledTripTimeMode.fromApi(json['timeMode']) ??
          ScheduledTripTimeMode.departAt,
      minuteOfDay: minute,
      startDate: startDate,
      recurrence:
          ScheduledTripRecurrence.fromApi(json['recurrence']) ??
          ScheduledTripRecurrence.once,
      weekdays: weekdays is List
          ? weekdays.map(Weekday.fromApi).nonNulls.toSet()
          : const {},
      favouriteRouteId: json['favouriteRouteId']?.toString(),
      alertMinutesBefore: alert is num && alert > 0 ? alert.toInt() : null,
      durationMinutes: duration is num && duration > 0
          ? duration.toInt()
          : null,
      syncToGoogle: json['syncToGoogle'] == true,
      googleEventId: googleEventId == null || googleEventId.isEmpty
          ? null
          : googleEventId,
    );
  }

  /// Llegeix una llista de trajectes i n'ignora els que no es poden llegir.
  static List<ScheduledTrip> listFromJson(Object? json) => [
    if (json is List)
      for (final item in json) ?tryFromJson(item),
  ];

  /// `HH:MM` → minuts des de mitjanit, o null si no és una hora vàlida.
  static int? parseMinuteOfDay(Object? value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?$')
        .firstMatch(value?.toString().trim() ?? '');
    if (match == null) return null;
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    return hour < 24 && minute < 60 ? hour * 60 + minute : null;
  }

  /// `AAAA-MM-DD` (admet una hora a continuació) → data, o null.
  static DateTime? parseDate(Object? value) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})')
        .firstMatch(value?.toString().trim() ?? '');
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final date = DateTime(year, month, day);
    // Rebutja el 2026-02-31, que DateTime convertiria en el 3 de març.
    return date.month == month && date.day == day ? date : null;
  }

  /// Només la data (sense hora).
  static DateTime dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  /// `HH:MM`.
  static String formatMinuteOfDay(int minuteOfDay) =>
      '${(minuteOfDay ~/ 60).toString().padLeft(2, '0')}:'
      '${(minuteOfDay % 60).toString().padLeft(2, '0')}';

  /// `AAAA-MM-DD`.
  static String formatIsoDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  /// `DD/MM/AAAA`, per mostrar a l'usuari.
  static String formatDisplayDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  /// Buit mentre el trajecte encara no s'ha creat al backend.
  final String id;
  final String name;
  final ScheduledTripPlace origin;
  final ScheduledTripPlace destination;
  final ScheduledTripTimeMode timeMode;

  /// Minuts des de mitjanit de l'hora d'arribada o de sortida.
  final int minuteOfDay;

  /// Dia del trajecte (`once`) o primer dia en què s'aplica (`weekly`).
  final DateTime startDate;
  final ScheduledTripRecurrence recurrence;

  /// Només té efecte si [recurrence] és `weekly`.
  final Set<Weekday> weekdays;

  /// Ruta desada de la qual ve el trajecte, si en ve.
  final String? favouriteRouteId;

  /// Minuts abans de sortir en què s'avisa; null si no hi ha avís.
  final int? alertMinutesBefore;

  /// Durada prevista del trajecte, en minuts, si se sap.
  final int? durationMinutes;

  /// Si l'usuari vol el trajecte a Google Calendar.
  final bool syncToGoogle;

  /// Id de l'esdeveniment a Google Calendar, un cop sincronitzat.
  final String? googleEventId;

  /// Si es vol a Google Calendar però encara no hi és: Google ha fallat o no
  /// hi ha cap compte connectat.
  bool get isMissingInGoogle => syncToGoogle && googleEventId == null;

  bool get isNew => id.isEmpty;

  /// `HH:MM`.
  String get timeLabel => formatMinuteOfDay(minuteOfDay);

  /// «Arribada 09:00» o «Sortida 08:15».
  String get scheduleLabel => switch (timeMode) {
    ScheduledTripTimeMode.arriveBy => tr('Arribada {0}', [timeLabel]),
    ScheduledTripTimeMode.departAt => tr('Sortida {0}', [timeLabel]),
  };

  /// «Només aquest dia», «Feiners», «Dl Dc»...
  String get recurrenceLabel => switch (recurrence) {
    ScheduledTripRecurrence.once => tr('Només aquest dia'),
    ScheduledTripRecurrence.weekly => weekdaysLabel(weekdays),
  };

  /// Minuts des de les 00:00 del dia del trajecte en què cal sortir: l'hora
  /// mateixa si és de sortida; l'hora d'arribada menys [durationMinutes] si
  /// és d'arribada. Pot ser negativa (cal sortir el dia abans). Null si és
  /// d'arribada i no se'n sap la durada.
  int? get leaveMinute => switch (timeMode) {
    ScheduledTripTimeMode.departAt => minuteOfDay,
    ScheduledTripTimeMode.arriveBy =>
      durationMinutes == null ? null : minuteOfDay - durationMinutes!,
  };

  /// Si es pot avisar abans de sortir: hi ha avís i se sap quan es surt.
  bool get canAlert => alertMinutesBefore != null && leaveMinute != null;

  /// Hora de sortida `HH:MM`, si se sap.
  String? get leaveLabel {
    final minute = leaveMinute;
    return minute == null
        ? null
        : formatMinuteOfDay(((minute % 1440) + 1440) % 1440);
  }

  /// Títol de l'avís de sortida: «Surt cap a Feina d'aquí a 10 min».
  String get alertTitle =>
      tr('Surt cap a {0} d’aquí a {1} min', [name, alertMinutesBefore]);

  /// Text de l'avís de sortida.
  String get alertBody => timeMode == ScheduledTripTimeMode.arriveBy
      ? tr('Has de sortir a les {0} per arribar a les {1} a {2}.', [
          leaveLabel,
          timeLabel,
          destination.name,
        ])
      : tr('Surt a les {0} cap a {1}.', [timeLabel, destination.name]);

  /// Si el trajecte passa el dia [day] (només compta la data).
  bool occursOn(DateTime day) {
    final date = dateOnly(day);
    switch (recurrence) {
      case ScheduledTripRecurrence.once:
        return date == dateOnly(startDate);
      case ScheduledTripRecurrence.weekly:
        return !date.isBefore(dateOnly(startDate)) &&
            weekdays.contains(Weekday.values[date.weekday - 1]);
    }
  }

  /// Dies, de [from] a [to] tots dos inclosos, en què passa el trajecte.
  List<DateTime> occurrencesBetween(DateTime from, DateTime to) {
    final end = dateOnly(to);
    final days = <DateTime>[];
    // `DateTime(y, m, d + 1)` evita els errors dels canvis d'hora.
    for (
      var day = dateOnly(from);
      !day.isAfter(end);
      day = DateTime(day.year, day.month, day.day + 1)
    ) {
      if (occursOn(day)) days.add(day);
    }
    return days;
  }

  ScheduledTrip copyWith({
    String? id,
    String? name,
    ScheduledTripPlace? origin,
    ScheduledTripPlace? destination,
    ScheduledTripTimeMode? timeMode,
    int? minuteOfDay,
    DateTime? startDate,
    ScheduledTripRecurrence? recurrence,
    Set<Weekday>? weekdays,
    bool? syncToGoogle,
    String? googleEventId,
    int? Function()? alertMinutesBefore,
  }) {
    return ScheduledTrip(
      id: id ?? this.id,
      name: name ?? this.name,
      origin: origin ?? this.origin,
      destination: destination ?? this.destination,
      timeMode: timeMode ?? this.timeMode,
      minuteOfDay: minuteOfDay ?? this.minuteOfDay,
      startDate: startDate ?? this.startDate,
      recurrence: recurrence ?? this.recurrence,
      weekdays: weekdays ?? this.weekdays,
      favouriteRouteId: favouriteRouteId,
      alertMinutesBefore: alertMinutesBefore == null
          ? this.alertMinutesBefore
          : alertMinutesBefore(),
      durationMinutes: durationMinutes,
      syncToGoogle: syncToGoogle ?? this.syncToGoogle,
      googleEventId: googleEventId ?? this.googleEventId,
    );
  }

  Map<String, dynamic> toJson() => {
    if (!isNew) 'id': id,
    'name': name,
    'origin': origin.toJson(),
    'destination': destination.toJson(),
    'timeMode': timeMode.apiValue,
    'time': timeLabel,
    'startDate': formatIsoDate(startDate),
    'recurrence': recurrence.apiValue,
    if (recurrence == ScheduledTripRecurrence.weekly)
      'weekdays': [
        for (final day in Weekday.values)
          if (weekdays.contains(day)) day.apiValue,
      ],
    if (favouriteRouteId != null) 'favouriteRouteId': favouriteRouteId,
    if (alertMinutesBefore != null) 'alertMinutesBefore': alertMinutesBefore,
    if (durationMinutes != null) 'durationMinutes': durationMinutes,
    'syncToGoogle': syncToGoogle,
    if (googleEventId != null) 'googleEventId': googleEventId,
  };

  @override
  bool operator ==(Object other) =>
      other is ScheduledTrip &&
      other.id == id &&
      other.name == name &&
      other.origin == origin &&
      other.destination == destination &&
      other.timeMode == timeMode &&
      other.minuteOfDay == minuteOfDay &&
      other.startDate == startDate &&
      other.recurrence == recurrence &&
      setEquals(other.weekdays, weekdays) &&
      other.favouriteRouteId == favouriteRouteId &&
      other.alertMinutesBefore == alertMinutesBefore &&
      other.durationMinutes == durationMinutes &&
      other.syncToGoogle == syncToGoogle &&
      other.googleEventId == googleEventId;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    origin,
    destination,
    timeMode,
    minuteOfDay,
    startDate,
    recurrence,
    Object.hashAllUnordered(weekdays),
    favouriteRouteId,
    alertMinutesBefore,
    durationMinutes,
    syncToGoogle,
    googleEventId,
  );
}
