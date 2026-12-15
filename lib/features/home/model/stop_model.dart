import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/expected_delay.dart';
import 'package:app_mobilicat/features/occupancy/model/occupancy.dart';
import 'package:flutter/painting.dart';
import 'package:latlong2/latlong.dart';

bool? _parseBool(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;

  if (value is String) {
    final normalized = value.toLowerCase().trim();
    if (normalized == 'true' || normalized == '1') return true;
    if (normalized == 'false' || normalized == '0') return false;
  }

  return null;
}

double? _parseDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '');
}

int? _parseInt(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

String? _parseString(dynamic value) {
  if (value == null) return null;
  final result = value.toString().trim();
  return result.isEmpty ? null : result;
}

DateTime? _parseDate(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString())?.toLocal();
}

class LineDirection {
  const LineDirection({
    required this.destinationName,
    required this.stopNames,
    this.directionId,
    this.stopPoints = const [],
  });

  factory LineDirection.fromJson(Map<String, dynamic> json) {
    final rawStops = json['stops'] as List? ?? [];
    final parsedNames = <String>[];
    final parsedPoints = <LatLng>[];

    if (rawStops.isNotEmpty) {
      for (final item in rawStops) {
        if (item is Map) {
          final name = _parseString(item['stopName'] ?? item['name']);
          if (name != null) parsedNames.add(name);

          final geom = item['geom'];
          final coords = geom is Map ? geom['coordinates'] : null;
          if (coords is List && coords.length >= 2) {
            final lon = _parseDouble(coords[0]);
            final lat = _parseDouble(coords[1]);
            if (lat != null && lon != null) {
              parsedPoints.add(LatLng(lat, lon));
            }
          }
        } else if (item != null) {
          parsedNames.add(item.toString());
        }
      }
    } else if (json['stopNames'] is List) {
      parsedNames.addAll(
        (json['stopNames'] as List).map((value) => value.toString()),
      );
    }

    return LineDirection(
      destinationName:
          _parseString(
            json['tripHeadsign'] ?? json['destinationName'] ?? json['headsign'],
          ) ??
          tr('Destinació desconeguda'),
      stopNames: parsedNames,
      directionId: _parseBool(json['directionId']),
      stopPoints: parsedPoints,
    );
  }

  final String destinationName;
  final List<String> stopNames;

  /// Sentit del GTFS; null si l'operador no en dona.
  final bool? directionId;
  final List<LatLng> stopPoints;
}

/// Estat d'una sortida (DepartureStatus del backend).
enum DepartureStatus {
  scheduled,

  /// El viatge no circula.
  cancelled,

  /// El viatge circula però no para en aquesta parada.
  skipped;

  static DepartureStatus fromApi(dynamic value) {
    switch (_parseString(value)?.toUpperCase()) {
      case 'CANCELLED':
        return DepartureStatus.cancelled;
      case 'SKIPPED':
        return DepartureStatus.skipped;
      default:
        return DepartureStatus.scheduled;
    }
  }
}

/// Una sortida d'una parada, tal com la retorna `GET /departures`.
class LineArrival {
  const LineArrival({
    required this.line,
    required this.destination,
    this.routeId,
    this.directionId,
    this.journeyId,
    this.stopId,
    this.scheduledTime,
    this.realtimeTime,
    this.isRealtime = false,
    this.status = DepartureStatus.scheduled,
    this.platform,
    this.occupancy,
    this.expectedDelay,
  });

  factory LineArrival.fromJson(Map<String, dynamic> json) {
    final routeId = _parseString(json['routeId']);

    return LineArrival(
      // El backend només envia el routeId: el nom de la línia es resol amb
      // les línies de la parada (vegeu Stop.nameArrivals).
      line: _parseString(json['routeShortName']) ?? routeId ?? '',
      routeId: routeId,
      directionId: json['directionId'] is bool
          ? json['directionId'] as bool
          : null,
      journeyId: _parseString(json['journeyId']),
      stopId: _parseString(json['stopId']),
      destination: _parseString(json['headsign']) ?? 'Destinació no disponible',
      scheduledTime: _parseDate(
        json['scheduledDeparture'] ?? json['scheduledArrival'],
      ),
      realtimeTime: _parseDate(
        json['realtimeDeparture'] ?? json['realtimeArrival'],
      ),
      isRealtime: _parseString(json['timeSource'])?.toUpperCase() == 'REALTIME',
      status: DepartureStatus.fromApi(json['status']),
      platform: _parseString(json['platform']),
      occupancy: OccupancyEstimate.tryParse(json['occupancy']),
      expectedDelay: ExpectedDelay.tryParse(json['expectedDelay']),
    );
  }

  /// Text que es mostra quan no se sap el nom de la línia.
  static const String unknownLine = '—';

  /// Nom curt de la línia (p. ex. "L1"). Abans de [Stop.nameArrivals] pot
  /// ser el routeId; no s'ha de mostrar mai.
  final String line;
  final String? routeId;

  /// Sentit GTFS (false = 0, true = 1), o null si no es coneix.
  final bool? directionId;

  /// Viatge concret; és el mateix `journeyId` que porta el vehicle a
  /// `GET /vehicles`, i serveix per trobar-lo.
  final String? journeyId;

  /// Parada d'on surt: en una estació amb diversos andens, la de l'andà.
  final String? stopId;
  final String destination;

  /// Hora teòrica segons l'horari.
  final DateTime? scheduledTime;

  /// Hora prevista segons el temps real de l'operador.
  final DateTime? realtimeTime;

  /// Si l'hora ve del temps real de l'operador (timeSource = REALTIME).
  final bool isRealtime;
  final DepartureStatus status;
  final String? platform;

  /// Ocupació estimada del viatge (#318), si el backend la coneix.
  final OccupancyEstimate? occupancy;

  /// Retard habitual (US #33), només si no hi ha temps real. Les hores no
  /// l'inclouen.
  final ExpectedDelay? expectedDelay;

  /// Millor hora coneguda: la de temps real si n'hi ha, si no la teòrica.
  DateTime? get effectiveTime =>
      isRealtime ? (realtimeTime ?? scheduledTime) : scheduledTime;

  /// Ordena per hora de sortida; les que no en tenen, al final.
  static int compareByTime(LineArrival a, LineArrival b) {
    final first = a.effectiveTime;
    final second = b.effectiveTime;
    if (first == null || second == null) {
      return (first == null ? 1 : 0) - (second == null ? 1 : 0);
    }
    return first.compareTo(second);
  }

  /// Diferència entre l'hora real i la teòrica, en minuts (positiu = retard).
  ///
  /// Null si la sortida no té temps real.
  int? get delayMinutes {
    final realtime = realtimeTime;
    final scheduled = scheduledTime;
    if (!isRealtime || realtime == null || scheduled == null) return null;
    return (realtime.difference(scheduled).inSeconds / 60).round();
  }

  /// Minuts que falten fins a la sortida, calculats en el moment de pintar
  /// perquè el text no quedi desfasat entre actualitzacions.
  int? minutesLeft([DateTime? now]) {
    final time = effectiveTime;
    if (time == null) return null;
    return time.difference(now ?? DateTime.now()).inMinutes;
  }

  LineArrival copyWith({String? line}) {
    return LineArrival(
      line: line ?? this.line,
      destination: destination,
      routeId: routeId,
      directionId: directionId,
      journeyId: journeyId,
      stopId: stopId,
      scheduledTime: scheduledTime,
      realtimeTime: realtimeTime,
      isRealtime: isRealtime,
      status: status,
      platform: platform,
      occupancy: occupancy,
      expectedDelay: expectedDelay,
    );
  }
}

/// Converteix un color de línia de l'API a [Color].
///
/// El backend envia enters 0xRRGGBBAA (també com a text); s'accepta també
/// hexadecimal "#RRGGBB". Retorna null si no és vàlid o és transparent.
Color? lineColorFromApi(dynamic value) {
  int? rgba;
  if (value is int) {
    rgba = value;
  } else if (value != null) {
    final text = value.toString().trim();
    if (text.startsWith('#')) {
      final hex = text.substring(1);
      rgba = int.tryParse(hex, radix: 16);
      if (rgba != null && hex.length <= 6) rgba = (rgba << 8) | 0xFF;
    } else {
      rgba = int.tryParse(text);
    }
  }

  if (rgba == null) return null;
  final alpha = rgba & 0xFF;
  if (alpha == 0) return null;
  return Color((alpha << 24) | ((rgba >> 8) & 0xFFFFFF));
}

class PunctualityDay {
  const PunctualityDay({
    required this.dayLabel,
    required this.percentage,
    String? shortLabel,
    this.isWarning = false,
  }) : shortLabel = shortLabel ?? dayLabel;

  final String dayLabel;

  /// Dia abreujat, per sota de la barra.
  final String shortLabel;
  final double percentage;
  final bool isWarning;
}

class LinePunctuality {
  const LinePunctuality({required this.line, required this.days});

  final String line;
  final List<PunctualityDay> days;
}

class Stop {
  const Stop({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.transportType,
    this.operatorName,
    this.zone,
    this.lines = const [],
    this.arrivals = const [],
    this.linePunctualityList = const [],
    this.lineRoutes = const {},
    this.lineStopPoints = const {},
    this.lineDirections = const {},
    this.routeIds = const {},
    this.routeNames = const {},
    this.routeColors = const {},
    this.availableBikes,
    this.availableDocks,
    this.isFavorite = false,
    this.isWheelchairBoarding,
    this.agencyId,
    this.sourceId,
    this.platformIds = const [],
  });

  factory Stop.fromJson(Map<String, dynamic> json) {
    final geom = json['geom'];
    final coordinates = geom is Map ? geom['coordinates'] : null;

    var longitude = _parseDouble(json['longitude'] ?? json['lon']);
    var latitude = _parseDouble(json['latitude'] ?? json['lat']);

    // GeoJSON utilitza l'ordre [longitud, latitud].
    if (coordinates is List && coordinates.length >= 2) {
      longitude ??= _parseDouble(coordinates[0]);
      latitude ??= _parseDouble(coordinates[1]);
    }

    final rawLines = json['lines'];
    final lines = <String>[];
    final routeIds = <String, String>{};
    final routeNames = <String, String>{};
    final routeColors = <String, String>{};

    if (rawLines is List) {
      for (final item in rawLines) {
        if (item is Map) {
          final lineName = _parseString(
            item['routeShortName'] ??
                item['line'] ??
                item['routeLongName'] ??
                item['routeId'],
          );
          final routeId = _parseString(item['routeId']);
          final routeColor = _parseString(item['routeColor']);

          if (lineName != null && !lines.contains(lineName)) {
            lines.add(lineName);
          }

          if (lineName != null && routeId != null) {
            routeIds[lineName] = routeId;
            routeNames[routeId] = lineName;
          }

          if (lineName != null && routeColor != null) {
            routeColors[lineName] = routeColor;
          }
        } else if (item != null) {
          final lineName = item.toString();
          if (!lines.contains(lineName)) lines.add(lineName);
        }
      }
    }

    // Compatibilitat amb el format antic del frontend.
    if (lines.isEmpty && json['lines'] is List) {
      lines.addAll((json['lines'] as List).map((value) => value.toString()));
    }

    final rawArrivals = json['arrivals'];
    final arrivals = rawArrivals is List
        ? rawArrivals
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (item) => LineArrival.fromJson(Map<String, dynamic>.from(item)),
              )
              .toList()
        : <LineArrival>[];

    final rawDirections = json['lineDirections'];
    final directions = <String, List<LineDirection>>{};

    if (rawDirections is Map) {
      rawDirections.forEach((key, value) {
        if (value is List) {
          directions[key.toString()] = value
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (item) =>
                    LineDirection.fromJson(Map<String, dynamic>.from(item)),
              )
              .toList();
        }
      });
    }

    return Stop(
      id: _parseString(json['stopId'] ?? json['id'] ?? json['sourceId']) ?? '',
      name:
          _parseString(json['stopName'] ?? json['name'] ?? json['stopCode']) ??
          tr('Parada sense nom'),
      latitude: latitude ?? 0,
      longitude: longitude ?? 0,
      transportType: _parseString(json['transportType']),
      operatorName: _parseString(json['operatorName'] ?? json['agencyName']),
      zone: _parseString(json['zone']),
      lines: lines,
      arrivals: arrivals,
      lineDirections: directions,
      routeIds: routeIds,
      routeNames: routeNames,
      routeColors: routeColors,
      availableBikes: _parseInt(
        json['availableBikes'] ?? json['numBikesAvailable'],
      ),
      availableDocks: _parseInt(
        json['availableDocks'] ?? json['numDocksAvailable'],
      ),
      isFavorite: _parseBool(json['isFavorite']) ?? false,
      // Només una assignació: evita l'error d'arguments duplicats.
      isWheelchairBoarding: _parseBool(json['isWheelchairBoarding']),
      agencyId: _parseString(json['agencyId']),
      sourceId: _parseString(json['sourceId']),
    );
  }

  final String id;
  final String name;
  final double latitude;
  final double longitude;

  final String? transportType;
  final String? operatorName;
  final String? zone;

  final List<String> lines;
  final List<LineArrival> arrivals;
  final List<LinePunctuality> linePunctualityList;

  final Map<String, List<LatLng>> lineRoutes;
  final Map<String, List<LatLng>> lineStopPoints;
  final Map<String, List<LineDirection>> lineDirections;

  /// Nom de línia -> identificador de ruta de l'API. Si una línia en té
  /// diversos (Rodalies en publica uns quants amb el mateix nom), només en
  /// guarda un: vegeu [routeNames] i [routeIdsOfLine].
  final Map<String, String> routeIds;

  /// Identificador de ruta -> nom de línia, amb TOTS els identificadors.
  final Map<String, String> routeNames;

  /// Nom de línia -> color retornat per l'API (enter 0xRRGGBBAA com a text).
  final Map<String, String> routeColors;

  /// Color oficial d'una línia d'aquesta parada, si l'API el proporciona.
  Color? colorOfLine(String line) => lineColorFromApi(routeColors[line]);

  /// Posa el nom de línia (p. ex. "L1") a les sortides, que només porten el
  /// routeId, a partir de les línies que passen per aquesta parada.
  List<LineArrival> nameArrivals(List<LineArrival> arrivals) {
    // Les parades fetes a mà només porten routeIds.
    final namesByRoute = {
      for (final entry in routeIds.entries) entry.value: entry.key,
      ...routeNames,
    };
    return [
      for (final arrival in arrivals)
        arrival.copyWith(line: _lineNameOf(arrival, namesByRoute)),
    ];
  }

  /// Mai es mostra un routeId: si no se sap el nom, un guionet.
  static String _lineNameOf(
    LineArrival arrival,
    Map<String, String> namesByRoute,
  ) {
    final routeId = arrival.routeId;
    final known = routeId == null ? null : namesByRoute[routeId];
    if (known != null) return known;
    if (arrival.line.isEmpty || arrival.line == routeId) {
      return LineArrival.unknownLine;
    }
    return arrival.line;
  }

  /// Tots els identificadors de ruta d'una línia (p. ex. els sis de l'R4).
  List<String> routeIdsOfLine(String lineName) {
    final wanted = lineName.toUpperCase();
    final ids = <String>[
      for (final entry in routeNames.entries)
        if (entry.value.toUpperCase() == wanted) entry.key,
    ];
    for (final entry in routeIds.entries) {
      if (entry.key.toUpperCase() == wanted && !ids.contains(entry.value)) {
        ids.add(entry.value);
      }
    }
    return ids;
  }

  final int? availableBikes;
  final int? availableDocks;
  final bool isFavorite;
  final bool? isWheelchairBoarding;
  final String? agencyId;

  /// Codi de la parada al GTFS de l'operador (p. ex. `1.326` a TMB).
  final String? sourceId;

  /// Identificadors dels altres andens de l'estació (vegeu groupPlatforms).
  final List<String> platformIds;

  /// Identificadors de tots els andens; només [id] si no n'hi ha més.
  List<String> get allIds => [id, ...platformIds];

  Stop copyWith({
    double? latitude,
    double? longitude,
    List<String>? lines,
    List<LineArrival>? arrivals,
    Map<String, List<LatLng>>? lineRoutes,
    Map<String, List<LatLng>>? lineStopPoints,
    Map<String, List<LineDirection>>? lineDirections,
    Map<String, String>? routeIds,
    Map<String, String>? routeNames,
    Map<String, String>? routeColors,
    bool? isFavorite,
    int? availableBikes,
    int? availableDocks,
    List<String>? platformIds,
  }) {
    return Stop(
      id: id,
      name: name,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      transportType: transportType,
      operatorName: operatorName,
      zone: zone,
      lines: lines ?? this.lines,
      arrivals: arrivals ?? this.arrivals,
      linePunctualityList: linePunctualityList,
      lineRoutes: lineRoutes ?? this.lineRoutes,
      lineStopPoints: lineStopPoints ?? this.lineStopPoints,
      lineDirections: lineDirections ?? this.lineDirections,
      routeIds: routeIds ?? this.routeIds,
      routeNames: routeNames ?? this.routeNames,
      routeColors: routeColors ?? this.routeColors,
      availableBikes: availableBikes ?? this.availableBikes,
      availableDocks: availableDocks ?? this.availableDocks,
      isFavorite: isFavorite ?? this.isFavorite,
      isWheelchairBoarding: isWheelchairBoarding,
      agencyId: agencyId,
      sourceId: sourceId,
      platformIds: platformIds ?? this.platformIds,
    );
  }
}
