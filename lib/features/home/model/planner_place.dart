import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/routes/model/arrival_estimate.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/material.dart';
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
    this.distanceMeters,
  });

  /// Una adreça o un lloc trobat amb el geocodificador.
  factory PlannerPlace.address({
    required String label,
    required LatLng point,
    String? description,
    double? distanceMeters,
  }) {
    return PlannerPlace(
      label: label,
      point: point,
      kind: PlaceKind.address,
      description: description,
      distanceMeters: distanceMeters,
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
      label: tr('Punt al mapa ({0}, {1})', [
        point.latitude.toStringAsFixed(5),
        point.longitude.toStringAsFixed(5),
      ]),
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

  static String get currentLocationLabel => tr('La teva ubicació');

  final String label;
  final LatLng point;
  final PlaceKind kind;

  /// Detall secundari per als suggeriments (p. ex. "Barri · Barcelonès").
  final String? description;

  /// Metres fins al punt de la cerca (l'usuari o el centre del mapa), si el
  /// geocodificador els dona. No es desa: només val per a aquella cerca.
  final double? distanceMeters;

  @override
  bool operator ==(Object other) {
    return other is PlannerPlace &&
        other.label == label &&
        other.point == point &&
        other.kind == kind &&
        other.description == description &&
        other.distanceMeters == distanceMeters;
  }

  @override
  int get hashCode =>
      Object.hash(label, point, kind, description, distanceMeters);

  /// Mateix lloc encara que canviï el detall (per evitar repetits).
  bool isSamePlace(PlannerPlace other) =>
      other.label == label && other.point == point;

  Map<String, Object?> toJson() => {
    'label': label,
    'lat': point.latitude,
    'lon': point.longitude,
    'kind': kind.name,
    if (description != null) 'description': description,
  };

  /// Llegeix un lloc desat. Retorna `null` si les dades no són vàlides.
  static PlannerPlace? fromJson(Object? json) {
    if (json is! Map) return null;
    final label = json['label'];
    final lat = json['lat'];
    final lon = json['lon'];
    if (label is! String || label.isEmpty || lat is! num || lon is! num) {
      return null;
    }
    final kind = PlaceKind.values.asNameMap()[json['kind']];
    final description = json['description'];
    return PlannerPlace(
      label: label,
      point: LatLng(lat.toDouble(), lon.toDouble()),
      kind: kind ?? PlaceKind.address,
      description: description is String ? description : null,
    );
  }
}

/// Llocs preferits fixos que l'usuari pot desar (Casa, Universitat, Feina).
enum FavouriteSlot {
  home('Casa', Icons.home),
  university('Universitat', Icons.account_balance),
  work('Feina', Icons.work);

  FavouriteSlot(this.labelCa, this.icon);

  /// Nom en català.
  final String labelCa;

  /// Nom traduït a l'idioma de l'app.
  String get label => tr(labelCa);
  final IconData icon;
}

/// Mitjà de transport d'una opció de trajecte.
enum TravelMode {
  transit,

  /// Bicicleta compartida d'estació (Bicing, Ambici...), sense transport
  /// públic (US #21).
  bikeShare,
  walk,
  bike,
}

/// Una manera d'arribar al destí, amb la durada i la distància si es coneixen.
@immutable
class RouteOption {
  const RouteOption({
    required this.mode,
    this.duration,
    this.distanceMeters,
    this.isEstimate = false,
    this.unavailableReason,
    this.itineraries = const [],
    this.departureTime,
    this.arrivalTime,
    this.arrivalEstimate,
  });

  final TravelMode mode;
  final Duration? duration;
  final double? distanceMeters;

  /// Hora de sortida. A les estimacions locals és l'hora actual; al transport
  /// públic la donarà el servidor.
  final DateTime? departureTime;

  /// Hora d'arribada al destí.
  final DateTime? arrivalTime;

  /// Si s'arriba a l'hora demanada (US #29). Null si no se n'ha demanat cap.
  final ArrivalEstimate? arrivalEstimate;

  /// Cert quan la durada és aproximada (calculada sense el servidor).
  final bool isEstimate;

  /// Motiu pel qual aquesta opció encara no es pot calcular.
  final String? unavailableReason;

  /// Itineraris reals del backend. Sense, l'opció és una estimació o no
  /// està disponible.
  final List<Itinerary> itineraries;

  bool get isAvailable => duration != null;

  bool get hasItineraries => itineraries.isNotEmpty;
}
