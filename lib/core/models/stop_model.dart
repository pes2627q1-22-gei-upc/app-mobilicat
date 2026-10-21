class LineArrival {
  final String line;
  final String destination;
  final String? originalTime; // ex: '08:12'
  final String scheduledTime; // ex: '08:16'
  final String platform; // ex: 'Via 9' o 'Andana 2'
  final bool isConfirmedByUsers; // true: confirmat per usuaris, false: predicció
  final int confirmedUserCount; // ex: 12 usuaris
  final String confidenceLevel; // 'alta', 'mitjana', 'baixa'

  LineArrival({
    required this.line,
    required this.destination,
    required this.scheduledTime,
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
      platform: json['platform'] as String? ?? '',
      isConfirmedByUsers: json['isConfirmedByUsers'] as bool? ?? false,
      confirmedUserCount: json['confirmedUserCount'] as int? ?? 0,
      confidenceLevel: json['confidenceLevel'] as String? ?? 'mitjana',
    );
  }
}

class PunctualityDay {
  final String dayLabel; // 'dl', 'dt', 'dc', 'dj', 'dv', 'ds', 'dg'
  final int percentage; // ex: 92
  final bool isWarning; // ex: dc en tarongina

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
}

class Stop {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final String transportType; // 'bus', 'train', 'metro', 'bicycle', 'tram'
  final String operatorName; // ex: 'Rodalies i Metro'
  final String zone; // ex: 'Zona 1'
  final List<String> lines;
  final List<LineArrival> arrivals;
  final List<PunctualityDay> weeklyPunctuality;
  final int? availableBikes;
  final int? availableDocks;
  final bool isFavorite;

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
    this.weeklyPunctuality = const [],
    this.availableBikes,
    this.availableDocks,
    this.isFavorite = false,
  });

  factory Stop.fromJson(Map<String, dynamic> json) {
    return Stop(
      id: json['id'] as String,
      name: json['name'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      transportType: json['transportType'] as String? ?? 'bus',
      operatorName: json['operatorName'] as String? ?? 'Rodalies',
      zone: json['zone'] as String? ?? 'Zona 1',
      lines: (json['lines'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      arrivals: (json['arrivals'] as List<dynamic>?)
              ?.map((e) => LineArrival.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      weeklyPunctuality: (json['weeklyPunctuality'] as List<dynamic>?)
              ?.map((e) => PunctualityDay.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      availableBikes: json['availableBikes'] as int?,
      availableDocks: json['availableDocks'] as int?,
      isFavorite: json['isFavorite'] as bool? ?? false,
    );
  }
}