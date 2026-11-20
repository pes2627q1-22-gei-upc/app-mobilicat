import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:flutter/foundation.dart';

/// Petició d'obrir el planificador amb origen i destí ja triats, p. ex. des
/// d'una ruta desada. Cada petició és un objecte nou, de manera que la mateixa
/// ruta es pot tornar a obrir.
@immutable
class PlannerRouteRequest {
  const PlannerRouteRequest({required this.origin, required this.destination});

  final PlannerPlace origin;
  final PlannerPlace destination;
}
