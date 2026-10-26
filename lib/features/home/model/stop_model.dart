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
      minutesLeft: json['minutesLeft'] as int? ?? 0,
      platform: json['platform'] as String? ?? '',
      isConfirmedByUsers: json['isConfirmedByUsers'] as bool? ?? false,
      confirmedUserCount: json['confirmedUserCount'] as int? ?? 0,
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
              ?.map((e) => PunctualityDay.fromJson(e as Map<String, dynamic>))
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
      percentage: json['percentage'] as int? ?? 0,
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
    required this.transportType,
    required this.operatorName,
    required this.zone,
    required this.lines,
    this.arrivals = const [],
    this.linePunctualityList = const [],
    this.lineRoutes = const {},
    this.lineStopPoints = const {},
    this.lineDirections = const {},
    this.availableBikes,
    this.availableDocks,
    this.isFavorite = false,
  });

  factory Stop.fromJson(Map<String, dynamic> json) {
    final rawLineRoutes = json['lineRoutes'] as Map<String, dynamic>? ?? {};
    final parsedLineRoutes = <String, List<LatLng>>{};

    rawLineRoutes.forEach((key, value) {
      if (value is List) {
        parsedLineRoutes[key] = value.map((point) {
          final p = point as Map<String, dynamic>;
          return LatLng(
            (p['lat'] as num).toDouble(),
            (p['lng'] as num).toDouble(),
          );
        }).toList();
      }
    });

    final rawStopPoints = json['lineStopPoints'] as Map<String, dynamic>? ?? {};
    final parsedStopPoints = <String, List<LatLng>>{};

    rawStopPoints.forEach((key, value) {
      if (value is List) {
        parsedStopPoints[key] = value.map((point) {
          final p = point as Map<String, dynamic>;
          return LatLng(
            (p['lat'] as num).toDouble(),
            (p['lng'] as num).toDouble(),
          );
        }).toList();
      }
    });

    final rawDirections = json['lineDirections'] as Map<String, dynamic>? ?? {};
    final parsedDirections = <String, List<LineDirection>>{};

    rawDirections.forEach((lineKey, directionsList) {
      if (directionsList is List) {
        parsedDirections[lineKey] = directionsList
            .map((d) => LineDirection.fromJson(d as Map<String, dynamic>))
            .toList();
      }
    });

    return Stop(
      id: json['id'] as String,
      name: json['name'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      transportType: json['transportType'] as String? ?? 'bus',
      operatorName: json['operatorName'] as String? ?? 'Rodalies i Metro',
      zone: json['zone'] as String? ?? 'Zona 1',
      lines:
          (json['lines'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      arrivals:
          (json['arrivals'] as List<dynamic>?)
              ?.map((e) => LineArrival.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      linePunctualityList:
          (json['linePunctualityList'] as List<dynamic>?)
              ?.map((e) => LinePunctuality.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      lineRoutes: parsedLineRoutes,
      lineStopPoints: parsedStopPoints,
      lineDirections: parsedDirections,
      availableBikes: json['availableBikes'] as int?,
      availableDocks: json['availableDocks'] as int?,
      isFavorite: json['isFavorite'] as bool? ?? false,
    );
  }
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final String transportType;
  final String operatorName;
  final String zone;
  final List<String> lines;
  final List<LineArrival> arrivals;
  final List<LinePunctuality> linePunctualityList;
  final Map<String, List<LatLng>> lineRoutes;
  final Map<String, List<LatLng>> lineStopPoints;
  final Map<String, List<LineDirection>> lineDirections;
  final int? availableBikes;
  final int? availableDocks;
  final bool isFavorite;
}
