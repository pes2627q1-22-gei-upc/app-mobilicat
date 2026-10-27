import 'package:latlong2/latlong.dart';

class LineDirection {
  LineDirection({required this.destinationName, required this.stopNames});

  factory LineDirection.fromJson(Map<String, dynamic> json) {
    return LineDirection(
      destinationName: json['destinationName'] as String? ?? '',
      stopNames:
          (json['stopNames'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
    );
  }

  final String destinationName;
  final List<String> stopNames;
}

class LineArrival {
  LineArrival({
    required this.line,
    required this.destination,
    required this.scheduledTime,
    required this.minutesLeft,
    required this.platform,
    this.originalTime,
    this.isConfirmedByUsers = false,
    this.confirmedUserCount = 0,
    this.confidenceLevel = 'mitjana',
  });

  factory LineArrival.fromJson(Map<String, dynamic> json) {
    return LineArrival(
      line: json['line'] as String? ?? '',
      destination: json['destination'] as String? ?? '',
      originalTime: json['originalTime'] as String?,
      scheduledTime: json['scheduledTime'] as String? ?? '',
      minutesLeft: (json['minutesLeft'] as num?)?.toInt() ?? 0,
      platform: json['platform'] as String? ?? '',
      isConfirmedByUsers: json['isConfirmedByUsers'] as bool? ?? false,
      confirmedUserCount: (json['confirmedUserCount'] as num?)?.toInt() ?? 0,
      confidenceLevel: json['confidenceLevel'] as String? ?? 'mitjana',
    );
  }

  final String line;
  final String destination;
  final String? originalTime;
  final String scheduledTime;
  final int minutesLeft;
  final String platform;
  final bool isConfirmedByUsers;
  final int confirmedUserCount;
  final String confidenceLevel;
}

class LinePunctuality {
  LinePunctuality({required this.line, required this.days});

  factory LinePunctuality.fromJson(Map<String, dynamic> json) {
    return LinePunctuality(
      line: json['line'] as String? ?? '',
      days:
          (json['days'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(PunctualityDay.fromJson)
              .toList() ??
          [],
    );
  }

  final String line;
  final List<PunctualityDay> days;
}

class PunctualityDay {
  PunctualityDay({
    required this.dayLabel,
    required this.percentage,
    this.isWarning = false,
  });

  factory PunctualityDay.fromJson(Map<String, dynamic> json) {
    return PunctualityDay(
      dayLabel: json['dayLabel'] as String? ?? '',
      percentage: (json['percentage'] as num?)?.toInt() ?? 0,
      isWarning: json['isWarning'] as bool? ?? false,
    );
  }

  final String dayLabel;
  final int percentage;
  final bool isWarning;
}

class Stop {
  Stop({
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
    this.availableBikes,
    this.availableDocks,
    this.isFavorite = false,
    this.isWheelchairBoarding,
    this.agencyId,
  });

  factory Stop.fromJson(Map<String, dynamic> json) {
    final geom = json['geom'] as Map<String, dynamic>?;
    final coordinates = geom?['coordinates'] as List<dynamic>?;

    final double? latitude;
    final double? longitude;

    if (coordinates != null && coordinates.length >= 2) {
      longitude = (coordinates[0] as num).toDouble();
      latitude = (coordinates[1] as num).toDouble();
    } else {
      latitude = (json['latitude'] as num?)?.toDouble();
      longitude = (json['longitude'] as num?)?.toDouble();
    }

    if (latitude == null || longitude == null) {
      throw FormatException(
        'Stop ${json['stopId'] ?? json['id']} has invalid coordinates',
      );
    }

    Map<String, List<LatLng>> parsePointMap(dynamic value) {
      final result = <String, List<LatLng>>{};

      if (value is Map<String, dynamic>) {
        value.forEach((key, points) {
          if (points is List) {
            result[key] = points
                .whereType<Map<String, dynamic>>()
                .where((point) => point['lat'] is num && point['lng'] is num)
                .map(
                  (point) => LatLng(
                    (point['lat'] as num).toDouble(),
                    (point['lng'] as num).toDouble(),
                  ),
                )
                .toList();
          }
        });
      }

      return result;
    }

    final parsedDirections = <String, List<LineDirection>>{};
    final rawDirections = json['lineDirections'];

    if (rawDirections is Map<String, dynamic>) {
      rawDirections.forEach((lineKey, value) {
        if (value is List) {
          parsedDirections[lineKey] = value
              .whereType<Map<String, dynamic>>()
              .map(LineDirection.fromJson)
              .toList();
        }
      });
    }

    return Stop(
      id: (json['stopId'] ?? json['id'] ?? '').toString(),
      name: (json['stopName'] ?? json['name'] ?? '').toString(),
      latitude: latitude,
      longitude: longitude,

      // These properties remain null if the API doesn't supply them.
      transportType: json['transportType'] as String?,
      operatorName: json['operatorName'] as String?,
      zone: json['zone'] as String?,
      isWheelchairBoarding: json['isWheelchairBoarding'] as bool?,

      lines:
          (json['lines'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],

      arrivals:
          (json['arrivals'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(LineArrival.fromJson)
              .toList() ??
          [],

      linePunctualityList:
          (json['linePunctualityList'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(LinePunctuality.fromJson)
              .toList() ??
          [],

      lineRoutes: parsePointMap(json['lineRoutes']),
      lineStopPoints: parsePointMap(json['lineStopPoints']),
      lineDirections: parsedDirections,
      availableBikes: (json['availableBikes'] as num?)?.toInt(),
      availableDocks: (json['availableDocks'] as num?)?.toInt(),
      isFavorite: json['isFavorite'] as bool? ?? false,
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

  final int? availableBikes;
  final int? availableDocks;
  final bool isFavorite;
  final bool? isWheelchairBoarding;
  final String? agencyId;
}
