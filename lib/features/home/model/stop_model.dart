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
  });

  final String destinationName;
  final List<String> stopNames;

  factory LineDirection.fromJson(Map<String, dynamic> json) {
    return LineDirection(
      destinationName: _parseString(
            json['destinationName'] ??
                json['tripHeadsign'] ??
                json['headsign'],
          ) ??
          'Destinació desconeguda',
      stopNames: (json['stopNames'] as List? ?? [])
          .map((value) => value.toString())
          .toList(),
    );
  }
}

class LineArrival {
  const LineArrival({
    required this.line,
    required this.destination,
    required this.scheduledTime,
    required this.minutesLeft,
    this.platform,
    this.originalTime,
    this.isConfirmedByUsers = false,
    this.confirmedUserCount = 0,
    this.confidenceLevel = 'mitjana',
    this.status,
    this.timeSource,
    this.routeId,
  });

  final String line;
  final String destination;
  final String scheduledTime;
  final int? minutesLeft;
  final String? platform;
  final String? originalTime;

  // Camps provisionals del frontend; l'API descrita no els proporciona.
  final bool isConfirmedByUsers;
  final int confirmedUserCount;
  final String confidenceLevel;

  // Camps procedents de l'API.
  final String? status;
  final String? timeSource;
  final String? routeId;

  factory LineArrival.fromJson(Map<String, dynamic> json) {
    final time = _parseString(
      json['effectiveTime'] ??
          json['realtimeDeparture'] ??
          json['scheduledDeparture'] ??
          json['scheduledTime'] ??
          json['departureTime'],
    );

    final parsedTime = _parseDate(time);
    int? minutesLeft;

    if (parsedTime != null) {
      minutesLeft = parsedTime.difference(DateTime.now()).inMinutes;
    } else {
      minutesLeft = _parseInt(json['minutesLeft']);
    }

    return LineArrival(
      line: _parseString(
            json['line'] ?? json['routeShortName'] ?? json['routeId'],
          ) ??
          '',
      destination: _parseString(
            json['destination'] ??
                json['headsign'] ??
                json['tripHeadsign'] ??
                json['stopHeadsign'],
          ) ??
          'Destinació no disponible',
      scheduledTime: time ?? 'Hora no disponible',
      minutesLeft: minutesLeft,
      platform: _parseString(json['platform']),
      originalTime: _parseString(
        json['originalTime'] ?? json['scheduledDeparture'],
      ),
      isConfirmedByUsers: _parseBool(json['isConfirmedByUsers']) ?? false,
      confirmedUserCount: _parseInt(json['confirmedUserCount']) ?? 0,
      confidenceLevel:
          _parseString(json['confidenceLevel']) ?? 'mitjana',
      status: _parseString(json['status']),
      timeSource: _parseString(json['timeSource']),
      routeId: _parseString(json['routeId']),
    );
  }
}

class PunctualityDay {
  const PunctualityDay({
    required this.dayLabel,
    required this.percentage,
    this.isWarning = false,
  });

  final String dayLabel;
  final double percentage;
  final bool isWarning;
}

class LinePunctuality {
  const LinePunctuality({
    required this.line,
    required this.days,
  });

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
    this.routeColors = const {},
    this.availableBikes,
    this.availableDocks,
    this.isFavorite = false,
    this.isWheelchairBoarding,
    this.agencyId,
  });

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

  /// Nom de línia -> identificador de ruta de l'API.
  final Map<String, String> routeIds;

  /// Nom de línia -> color hexadecimal retornat per l'API.
  final Map<String, String> routeColors;

  final int? availableBikes;
  final int? availableDocks;
  final bool isFavorite;
  final bool? isWheelchairBoarding;
  final String? agencyId;

  factory Stop.fromJson(Map<String, dynamic> json) {
    final geom = json['geom'];
    final coordinates = geom is Map
        ? geom['coordinates']
        : null;

    double? longitude = _parseDouble(json['longitude'] ?? json['lon']);
    double? latitude = _parseDouble(json['latitude'] ?? json['lat']);

    // GeoJSON utilitza l'ordre [longitud, latitud].
    if (coordinates is List && coordinates.length >= 2) {
      longitude ??= _parseDouble(coordinates[0]);
      latitude ??= _parseDouble(coordinates[1]);
    }

    final rawLines = json['lines'];
    final lines = <String>[];
    final routeIds = <String, String>{};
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
      lines.addAll(
        (json['lines'] as List).map((value) => value.toString()),
      );
    }

    final rawArrivals = json['arrivals'];
    final arrivals = rawArrivals is List
        ? rawArrivals
            .whereType<Map>()
            .map(
              (item) => LineArrival.fromJson(
                Map<String, dynamic>.from(item),
              ),
            )
            .toList()
        : <LineArrival>[];

    final rawDirections = json['lineDirections'];
    final directions = <String, List<LineDirection>>{};

    if (rawDirections is Map) {
      rawDirections.forEach((key, value) {
        if (value is List) {
          directions[key.toString()] = value
              .whereType<Map>()
              .map(
                (item) => LineDirection.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList();
        }
      });
    }

    return Stop(
      id: _parseString(
            json['stopId'] ?? json['id'] ?? json['sourceId'],
          ) ??
          '',
      name: _parseString(
            json['stopName'] ?? json['name'] ?? json['stopCode'],
          ) ??
          'Parada sense nom',
      latitude: latitude ?? 0,
      longitude: longitude ?? 0,
      transportType: _parseString(json['transportType']),
      operatorName: _parseString(
        json['operatorName'] ?? json['agencyName'],
      ),
      zone: _parseString(json['zone']),
      lines: lines,
      arrivals: arrivals,
      linePunctualityList: const [],
      lineRoutes: const {},
      lineStopPoints: const {},
      lineDirections: directions,
      routeIds: routeIds,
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
    );
  }

  Stop copyWith({
    List<String>? lines,
    List<LineArrival>? arrivals,
    Map<String, List<LatLng>>? lineRoutes,
    Map<String, List<LatLng>>? lineStopPoints,
    Map<String, List<LineDirection>>? lineDirections,
    Map<String, String>? routeIds,
    Map<String, String>? routeColors,
    bool? isFavorite,
    int? availableBikes,
    int? availableDocks,
  }) {
    return Stop(
      id: id,
      name: name,
      latitude: latitude,
      longitude: longitude,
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
      routeColors: routeColors ?? this.routeColors,
      availableBikes: availableBikes ?? this.availableBikes,
      availableDocks: availableDocks ?? this.availableDocks,
      isFavorite: isFavorite ?? this.isFavorite,
      isWheelchairBoarding: isWheelchairBoarding,
      agencyId: agencyId,
    );
  }
}