class LineArrival {
  final String line;
  final String destination;
  final int minutes;

  LineArrival({
    required this.line,
    required this.destination,
    required this.minutes,
  });

  factory LineArrival.fromJson(Map<String, dynamic> json) {
    return LineArrival(
      line: json['line'] as String? ?? '',
      destination: json['destination'] as String? ?? '',
      minutes: (json['minutes'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'line': line,
      'destination': destination,
      'minutes': minutes,
    };
  }
}

class Stop {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final String transportType; // 'bus', 'train', 'metro', 'bicycle', 'tram'
  final String operatorName; // 'TMB', 'FGC', 'Rodalies', 'Bicing', 'AMBici'
  final List<String> lines;
  final List<LineArrival> arrivals; // Properes arribades
  final int? availableBikes; // For 'bicycle'
  final int? availableDocks; // For 'bicycle'

  Stop({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.transportType,
    required this.operatorName,
    required this.lines,
    this.arrivals = const [],
    this.availableBikes,
    this.availableDocks,
  });

  factory Stop.fromJson(Map<String, dynamic> json) {
    return Stop(
      id: json['id'] as String,
      name: json['name'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      transportType: json['transportType'] as String? ?? 'bus',
      operatorName: json['operatorName'] as String? ?? 'Unknown',
      lines: (json['lines'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      arrivals: (json['arrivals'] as List<dynamic>?)
              ?.map((e) => LineArrival.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      availableBikes: json['availableBikes'] as int?,
      availableDocks: json['availableDocks'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'latitude': latitude,
      'longitude': longitude,
      'transportType': transportType,
      'operatorName': operatorName,
      'lines': lines,
      'arrivals': arrivals.map((a) => a.toJson()).toList(),
      'availableBikes': availableBikes,
      'availableDocks': availableDocks,
    };
  }
}