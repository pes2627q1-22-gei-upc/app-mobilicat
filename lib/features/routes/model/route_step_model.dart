class RouteStep {
  final String mode;
  final String instruction;
  final String? lineName;
  final String? direction;
  final int durationMinutes;
  final int? numStops;

  const RouteStep({
    required this.mode,
    required this.instruction,
    this.lineName,
    this.direction,
    required this.durationMinutes,
    this.numStops,
  });

  factory RouteStep.fromJson(Map<String, dynamic> json) {
    return RouteStep(
      mode: json['mode']?.toString() ?? 'WALK',
      instruction: json['instruction']?.toString() ?? '',
      lineName: json['lineName']?.toString(),
      direction: json['direction']?.toString(),
      durationMinutes:
          (json['durationMinutes'] as num?)?.toInt() ?? 0,
      numStops: (json['numStops'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'mode': mode,
      'instruction': instruction,
      'lineName': lineName,
      'direction': direction,
      'durationMinutes': durationMinutes,
      'numStops': numStops,
    };
  }
}