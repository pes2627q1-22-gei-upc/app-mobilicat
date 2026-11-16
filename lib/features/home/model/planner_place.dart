import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Camp del planificador que l'usuari està editant o triant al mapa.
enum PlannerField { origin, destination }

/// D'on prové un punt d'origen o de destí.
enum PlaceKind { currentLocation, mapPoint, stop, address }

/// Punt d'origen o de destí d'un trajecte.
@immutable
class PlannerPlace {
  const PlannerPlace({
    required this.label,
    required this.point,
    required this.kind,
    this.description,
  });

  /// Una adreça o un lloc trobat amb el geocodificador.
  factory PlannerPlace.address({
    required String label,
    required LatLng point,
    String? description,
  }) {
    return PlannerPlace(
      label: label,
      point: point,
      kind: PlaceKind.address,
      description: description,
    );
  }

  /// La ubicació GPS de l'usuari.
  factory PlannerPlace.currentLocation(LatLng point) {
    return PlannerPlace(
      label: currentLocationLabel,
      point: point,
      kind: PlaceKind.currentLocation,
    );
  }

  /// Un punt triat directament al mapa.
  factory PlannerPlace.mapPoint(LatLng point) {
    return PlannerPlace(
      label:
          'Punt al mapa (${point.latitude.toStringAsFixed(5)}, '
          '${point.longitude.toStringAsFixed(5)})',
      point: point,
      kind: PlaceKind.mapPoint,
    );
  }

  /// Una parada o estació de transport.
  factory PlannerPlace.stop(Stop stop) {
    return PlannerPlace(
      label: stop.name,
      point: LatLng(stop.latitude, stop.longitude),
      kind: PlaceKind.stop,
    );
  }

  static const String currentLocationLabel = 'La teva ubicació';

  final String label;
  final LatLng point;
  final PlaceKind kind;

  /// Detall secundari per als suggeriments (p. ex. "Barri · Barcelonès").
  final String? description;

  @override
  bool operator ==(Object other) {
    return other is PlannerPlace &&
        other.label == label &&
        other.point == point &&
        other.kind == kind &&
        other.description == description;
  }

  @override
  int get hashCode => Object.hash(label, point, kind, description);
}

/// Mitjà de transport d'una opció de trajecte.
enum TravelMode { transit, walk, bike }

/// Una manera d'arribar al destí, amb la durada i la distància si es coneixen.
@immutable
class RouteOption {
  const RouteOption({
    required this.mode,
    this.duration,
    this.distanceMeters,
    this.isEstimate = false,
    this.unavailableReason,
  });

  final TravelMode mode;
  final Duration? duration;
  final double? distanceMeters;

  /// Cert quan la durada és aproximada (calculada sense el servidor).
  final bool isEstimate;

  /// Motiu pel qual aquesta opció encara no es pot calcular.
  final String? unavailableReason;

  bool get isAvailable => duration != null;
}
