import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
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

  Weekday(this.apiValue, this.labelCa);

  final String apiValue;

  /// Abreviatura en català.
  final String labelCa;

  /// Nom traduït a l'idioma de l'app.
  String get label => tr(labelCa);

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
  if (days.length == Weekday.values.length) return tr('Cada dia');
  const workdays = {
    Weekday.monday,
    Weekday.tuesday,
    Weekday.wednesday,
    Weekday.thursday,
    Weekday.friday,
  };
  if (days.length == workdays.length && days.containsAll(workdays)) {
    return tr('Feiners');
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

  TimePreference(this.apiValue, this.labelCa);

  final String apiValue;
  final String labelCa;

  /// Nom traduït a l'idioma de l'app.
  String get label => tr(labelCa);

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

/// Què és un extrem d'un tram (`STOP`, `STATION`, `PARKING` o `LOCATION` a
/// l'API).
enum PlaceType {
  /// Parada de transport públic.
  stop('STOP'),

  /// Estació de bicicleta compartida.
  station('STATION'),

  /// Aparcament. El backend encara no en retorna mai.
  parking('PARKING'),

  /// Punt qualsevol del mapa.
  location('LOCATION');

  PlaceType(this.apiValue);

  final String apiValue;

  /// Un tipus desconegut o absent es llegeix com a punt del mapa.
  static PlaceType fromApi(Object? value) {
    for (final type in PlaceType.values) {
      if (type.apiValue == value?.toString().toUpperCase()) return type;
    }
    return PlaceType.location;
  }
}

/// Extrem d'un tram: una parada, una estació de bicicleta o un punt.
@immutable
class StretchLocation {
  const StretchLocation({required this.type, this.id, this.name, this.point});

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
      type: PlaceType.fromApi(json['type']),
      id: json['id']?.toString(),
      name: json['name']?.toString(),
      point: point,
    );
  }

  final PlaceType type;

  /// Id de la parada (`STOP`) o de l'estació (`STATION`); null per a
  /// `PARKING` i `LOCATION`.
  final String? id;

  /// Nom de la parada o de l'estació; null per als punts del mapa.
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

  /// Ruta desada només en aquest dispositiu, mentre l'app és oberta: la que
  /// es mostra a Rutes quan el backend no l'ha pogut desar.
  factory FavouriteRoute.local({
    required Itinerary itinerary,
    required String name,
    required List<Weekday> weekdays,
    required String targetTime,
    required TimePreference timePreference,
  }) {
    String time(DateTime value) {
      final local = value.toLocal();
      String two(int n) => n.toString().padLeft(2, '0');
      return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
    }

    // Sense ids: els de l'itinerari són d'OTP, no els del backend.
    StretchLocation location(ItineraryLeg leg, ItineraryPlace place) =>
        StretchLocation(
          type: leg.mode.isTransit
              ? PlaceType.stop
              : place.isBikeStation
              ? PlaceType.station
              : PlaceType.location,
          name: place.name.isEmpty ? null : place.name,
          point: place.point,
        );

    final id = '$localIdPrefix${DateTime.now().microsecondsSinceEpoch}';
    return FavouriteRoute(
      favouriteRouteId: id,
      personalizedRouteId: id,
      name: name,
      weekdays: weekdays,
      targetTime: targetTime,
      timePreference: timePreference,
      route: FavouriteRouteDetail(
        startTime: time(itinerary.startTime),
        endTime: time(itinerary.endTime),
        medianOffsetSeconds: 0,
        stretches: [
          for (final (index, leg) in itinerary.legs.indexed)
            FavouriteStretch(
              sequence: index,
              mode: leg.mode.isTransit
                  ? TransportMode.publicTransport
                  : TransportMode.walk,
              startTime: time(leg.startTime),
              endTime: time(leg.endTime),
              medianTimeSeconds: leg.duration.inSeconds,
              fiability: 0,
              from: location(leg, leg.from),
              to: location(leg, leg.to),
            ),
        ],
      ),
    );
  }

  /// Prefix de l'id de les rutes desades només al dispositiu.
  static const String localIdPrefix = 'local-';

  /// Si la ruta només és al dispositiu (el backend no l'ha desat).
  bool get isLocal => favouriteRouteId.startsWith(localIdPrefix);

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

/// Si [route] és el mateix recorregut que [itinerary]: mateixes línies,
/// pujant i baixant a les mateixes parades. Les hores no compten (una ruta
/// desada és el trajecte habitual, no un viatge concret).
bool isSameRoute(FavouriteRoute route, Itinerary itinerary) {
  String key(String? from, String? to) =>
      '${from?.trim().toLowerCase()}→${to?.trim().toLowerCase()}';

  final saved = [
    for (final stretch in route.route.stretches)
      if (stretch.mode == TransportMode.publicTransport)
        key(stretch.from.name, stretch.to.name),
  ];
  final planned = [
    for (final leg in itinerary.transitLegs) key(leg.from.name, leg.to.name),
  ];
  return saved.isNotEmpty && listEquals(saved, planned);
}

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};
