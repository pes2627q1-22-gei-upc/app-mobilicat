import 'package:app_mobilicat/features/home/model/route_leg.dart';

class RouteStep {
  final String mode; // WALK, SUBWAY, BUS, TRAIN
  final String instruction; // ex: "Camina 3 minuts fins a Pg. de Gràcia"
  final String? lineName; // ex: "L3", "R4"
  final String? direction; // ex: "Trinitat Nova"
  final int durationMinutes;
  final int? numStops;

  RouteStep({
    required this.mode,
    required this.instruction,
    this.lineName,
    this.direction,
    required this.durationMinutes,
    this.numStops,
  });
}

class Itinerary {
  final String id;
  final int totalDurationMinutes;
  final DateTime startTime;
  final DateTime endTime;
  final int transfers;
  final List<RouteLeg> legs; // Per dibuixar la línia al mapa
  final List<RouteStep> steps; // Per a la vista pas a pas (#151)

  Itinerary({
    required this.id,
    required this.totalDurationMinutes,
    required this.startTime,
    required this.endTime,
    required this.transfers,
    required this.legs,
    required this.steps,
  });
}