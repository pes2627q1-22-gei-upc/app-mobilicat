import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Dia de la setmana d'una ruta guardada (`monday`...`sunday` a l'API).
enum Weekday {
  monday('monday', 'Dl'),
  tuesday('tuesday', 'Dt'),
  wednesday('wednesday', 'Dc'),
  thursday('thursday', 'Dj'),
  friday('friday', 'Dv'),
  saturday('saturday', 'Ds'),
  sunday('sunday', 'Dg');

  Weekday(this.apiValue, this.label);

  final String apiValue;

  /// Abreviatura en català.
  final String label;

  static Weekday? fromApi(Object? value) {
    for (final day in Weekday.values) {
      if (day.apiValue == value?.toString().toLowerCase()) return day;
    }
    return null;
  }
}

/// «Cada dia», «Feiners» o les abreviatures en ordre de setmana («Dl Dc»).
String weekdaysLabel(Iterable<Weekday> weekdays) {
  final days = weekdays.toSet();
  if (days.length == Weekday.values.length) return 'Cada dia';
  const workdays = {
    Weekday.monday,
    Weekday.tuesday,
    Weekday.wednesday,
    Weekday.thursday,
    Weekday.friday,
  };
  if (days.length == workdays.length && days.containsAll(workdays)) {
    return 'Feiners';
  }
  return [
    for (final day in Weekday.values)
      if (days.contains(day)) day.label,
  ].join(' ');
}

/// Si l'hora objectiu d'una ruta és de sortida o d'arribada.
enum TimePreference {
  departAt('DEPART_AT', 'Sortida a les'),
  arriveBy('ARRIVE_BY', 'Arribada a les');

  TimePreference(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static TimePreference? fromApi(Object? value) {
    for (final preference in TimePreference.values) {
      if (preference.apiValue == value?.toString().toUpperCase()) {
        return preference;
      }
    }
    return null;
  }
}

/// Mitjà d'un tram d'una ruta guardada.
enum TransportMode {
  walk,
  bike,
  car,
  publicTransport;

  static TransportMode fromApi(Object? value) {
    switch (value?.toString().toUpperCase()) {
      case 'BIKE':
        return TransportMode.bike;
      case 'CAR':
        return TransportMode.car;
      case 'PUBLIC_TRANSPORT':
        return TransportMode.publicTransport;
      default:
        return TransportMode.walk;
    }
  }
}

/// Extrem d'un tram: una localització (parada o punt).
@immutable
class StretchLocation {
  const StretchLocation({required this.locationId, this.name, this.point});

  factory StretchLocation.fromJson(Map<String, dynamic> json) {
    LatLng? point;
    final geom = json['geom'];
    final coordinates = geom is Map ? geom['coordinates'] : null;
    if (coordinates is List &&
        coordinates.length >= 2 &&
        coordinates[0] is num &&
        coordinates[1] is num) {
      // GeoJSON: [lon, lat].
      point = LatLng(
        (coordinates[1] as num).toDouble(),
        (coordinates[0] as num).toDouble(),
      );
    }
    return StretchLocation(
      locationId: json['locationId']?.toString() ?? '',
      name: json['name']?.toString(),
      point: point,
    );
  }

  final String locationId;
  final String? name;
  final LatLng? point;
}

/// Un tram de la ruta guardada, amb les hores habituals i la fiabilitat.
@immutable
class FavouriteStretch {
  const FavouriteStretch({
    required this.sequence,
    required this.mode,
    required this.startTime,
    required this.endTime,
    required this.medianTimeSeconds,
    required this.fiability,
    required this.from,
    required this.to,
    this.tripId,
  });

  factory FavouriteStretch.fromJson(Map<String, dynamic> json) {
    return FavouriteStretch(
      sequence: (json['sequence'] as num?)?.toInt() ?? 0,
      mode: TransportMode.fromApi(json['mode']),
      startTime: json['startTime']?.toString() ?? '',
      endTime: json['endTime']?.toString() ?? '',
      medianTimeSeconds: (json['medianTime'] as num?)?.toInt() ?? 0,
      fiability: (json['fiability'] as num?)?.toDouble() ?? 0,
      from: StretchLocation.fromJson(_map(json['from'])),
      to: StretchLocation.fromJson(_map(json['to'])),
      tripId: json['tripId']?.toString(),
    );
  }

  final int sequence;
  final TransportMode mode;

  /// `HH:MM:SS`.
  final String startTime;
  final String endTime;
  final int medianTimeSeconds;

  /// Entre 0 i 1.
  final double fiability;
  final StretchLocation from;
  final StretchLocation to;
  final String? tripId;
}

/// Recorregut personalitzat d'una ruta guardada.
@immutable
class FavouriteRouteDetail {
  const FavouriteRouteDetail({
    required this.startTime,
    required this.endTime,
    required this.medianOffsetSeconds,
    required this.stretches,
  });

  factory FavouriteRouteDetail.fromJson(Map<String, dynamic> json) {
    final stretches = json['stretches'];
    return FavouriteRouteDetail(
      startTime: json['startTime']?.toString() ?? '',
      endTime: json['endTime']?.toString() ?? '',
      medianOffsetSeconds: (json['medianOffset'] as num?)?.toInt() ?? 0,
      stretches: [
        if (stretches is List)
          for (final item in stretches.whereType<Map<dynamic, dynamic>>())
            FavouriteStretch.fromJson(Map<String, dynamic>.from(item)),
      ]..sort((a, b) => a.sequence.compareTo(b.sequence)),
    );
  }

  /// `HH:MM:SS`.
  final String startTime;
  final String endTime;
  final int medianOffsetSeconds;
  final List<FavouriteStretch> stretches;
}

/// Ruta guardada per l'usuari (`/me/favourite-routes`, #187).
@immutable
class FavouriteRoute {
  const FavouriteRoute({
    required this.favouriteRouteId,
    required this.personalizedRouteId,
    required this.name,
    required this.weekdays,
    required this.targetTime,
    required this.timePreference,
    required this.route,
  });

  factory FavouriteRoute.fromJson(Map<String, dynamic> json) {
    final weekdays = json['weekdays'];
    return FavouriteRoute(
      favouriteRouteId: json['favouriteRouteId']?.toString() ?? '',
      personalizedRouteId: json['personalizedRouteId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      weekdays: weekdays is List
          ? weekdays.map(Weekday.fromApi).nonNulls.toList()
          : const [],
      targetTime: json['targetTime']?.toString() ?? '',
      timePreference:
          TimePreference.fromApi(json['timePreference']) ??
          TimePreference.departAt,
      route: FavouriteRouteDetail.fromJson(_map(json['route'])),
    );
  }

  /// «Sortida a les 08:30» o «Arribada a les 08:30».
  String get scheduleLabel => '${timePreference.label} $targetTime';

  /// Primer tram amb nom d'origen, i últim amb nom de destí; null si la ruta
  /// no té trams.
  FavouriteStretch? get firstStretch =>
      route.stretches.isEmpty ? null : route.stretches.first;
  FavouriteStretch? get lastStretch =>
      route.stretches.isEmpty ? null : route.stretches.last;

  final String favouriteRouteId;
  final String personalizedRouteId;
  final String name;
  final List<Weekday> weekdays;

  /// `HH:MM`.
  final String targetTime;
  final TimePreference timePreference;
  final FavouriteRouteDetail route;
}

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};
