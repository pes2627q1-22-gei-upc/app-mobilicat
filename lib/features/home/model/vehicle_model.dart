import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/occupancy/model/occupancy.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

double? _parseDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '');
}

String? _parseString(dynamic value) {
  if (value == null) return null;
  final result = value.toString().trim();
  return result.isEmpty ? null : result;
}

/// On és el vehicle respecte de la seva parada (GTFS-RT VehicleStopStatus).
enum VehicleStopStatus {
  incomingAt,
  stoppedAt,
  inTransitTo;

  static VehicleStopStatus? fromApi(dynamic value) {
    switch (_parseString(value)?.toUpperCase()) {
      case 'INCOMING_AT':
        return VehicleStopStatus.incomingAt;
      case 'STOPPED_AT':
        return VehicleStopStatus.stoppedAt;
      case 'IN_TRANSIT_TO':
        return VehicleStopStatus.inTransitTo;
      default:
        return null;
    }
  }

  /// Text de la interfície, seguit del nom de la parada.
  String get label {
    switch (this) {
      case VehicleStopStatus.incomingAt:
        return tr('Arribant a');
      case VehicleStopStatus.stoppedAt:
        return tr('Aturat a');
      case VehicleStopStatus.inTransitTo:
        return tr('En trànsit cap a');
    }
  }

  /// Text quan encara no se sap el nom de la parada.
  String get shortLabel {
    switch (this) {
      case VehicleStopStatus.incomingAt:
        return tr('Arribant a la parada');
      case VehicleStopStatus.stoppedAt:
        return tr('Aturat a la parada');
      case VehicleStopStatus.inTransitTo:
        return tr('En trànsit');
    }
  }
}

/// Tipus de transport d'una línia (TRoute del backend).
enum VehicleMode {
  tram,
  subway,
  rail,
  bus,
  ferry,
  funicular,
  other;

  static VehicleMode fromApi(dynamic value) {
    switch (_parseString(value)?.toUpperCase()) {
      case 'TRAM':
      case 'CABLE_TRAM':
        return VehicleMode.tram;
      case 'SUBWAY':
      case 'MONORAIL':
        return VehicleMode.subway;
      case 'RAIL':
        return VehicleMode.rail;
      case 'BUS':
      case 'TROLLEYBUS':
        return VehicleMode.bus;
      case 'FERRY':
        return VehicleMode.ferry;
      case 'FUNICULAR':
      case 'AERIAL_LIFT':
        return VehicleMode.funicular;
      default:
        return VehicleMode.other;
    }
  }

  IconData get icon {
    switch (this) {
      case VehicleMode.tram:
        return Icons.tram_rounded;
      case VehicleMode.subway:
        return Icons.subway_rounded;
      case VehicleMode.rail:
        return Icons.train_rounded;
      case VehicleMode.bus:
        return Icons.directions_bus_rounded;
      case VehicleMode.ferry:
        return Icons.directions_boat_rounded;
      case VehicleMode.funicular:
        return Icons.cable_rounded;
      case VehicleMode.other:
        return Icons.directions_transit_rounded;
    }
  }

  /// Color quan encara no sabem el color oficial de la línia.
  Color get fallbackColor {
    switch (this) {
      case VehicleMode.tram:
        return const Color(0xFF00A88E);
      case VehicleMode.subway:
        return const Color(0xFFD62C2C);
      case VehicleMode.rail:
        return const Color(0xFF6A3D9A);
      case VehicleMode.bus:
        return const Color(0xFFD9381E);
      case VehicleMode.ferry:
        return const Color(0xFF0077B6);
      case VehicleMode.funicular:
      case VehicleMode.other:
        return const Color(0xFF243054);
    }
  }
}

/// Converteix un color de l'API (enter 0xRRGGBBAA) a [Color].
///
/// Retorna null si el valor no és vàlid o és totalment transparent.
Color? colorFromRgba(dynamic value) {
  int? rgba;
  if (value is int) {
    rgba = value;
  } else if (value is String) {
    final hex = value.replaceFirst('#', '');
    rgba = int.tryParse(hex, radix: 16);
    // Un hex de 6 xifres no porta alfa: el considerem opac.
    if (rgba != null && hex.length <= 6) rgba = (rgba << 8) | 0xFF;
  }

  if (rgba == null) return null;

  final alpha = rgba & 0xFF;
  if (alpha == 0) return null;

  final rgb = (rgba >> 8) & 0xFFFFFF;
  return Color((alpha << 24) | rgb);
}

/// Informació d'una línia necessària per dibuixar un vehicle.
@immutable
class VehicleLine {
  const VehicleLine({
    required this.routeId,
    required this.mode,
    this.shortName,
    this.longName,
    this.color,
    this.textColor,
  });

  factory VehicleLine.fromJson(Map<String, dynamic> json) {
    return VehicleLine(
      routeId: _parseString(json['routeId']) ?? '',
      shortName: _parseString(json['routeShortName']),
      longName: _parseString(json['routeLongName']),
      mode: VehicleMode.fromApi(json['routeType']),
      color: colorFromRgba(json['routeColor']),
      textColor: colorFromRgba(json['routeTextColor']),
    );
  }

  final String routeId;
  final String? shortName;
  final String? longName;
  final VehicleMode mode;
  final Color? color;
  final Color? textColor;

  /// Nom curt per a la insígnia del marcador.
  String? get badge => shortName ?? longName;
}

/// Un vehicle en temps real, tal com el retorna `GET /vehicles`.
@immutable
class Vehicle {
  const Vehicle({
    required this.vehicleId,
    required this.agencyId,
    required this.position,
    required this.updatedAt,
    this.label,
    this.routeId,
    this.tripSourceId,
    this.journeyId,
    this.directionId,
    this.bearing,
    this.speed,
    this.currentStopId,
    this.currentStatus,
    this.occupancy,
    this.isEstimated = false,
  });

  /// Retorna null si el vehicle no té identificador o posició vàlida.
  static Vehicle? tryParse(Map<String, dynamic> json) {
    final vehicleId = _parseString(json['vehicleId']);
    final agencyId = _parseString(json['agencyId']);
    if (vehicleId == null || agencyId == null) return null;

    final position = json['position'];
    final coordinates = position is Map ? position['coordinates'] : null;
    if (coordinates is! List || coordinates.length < 2) return null;

    // GeoJSON utilitza l'ordre [longitud, latitud].
    final longitude = _parseDouble(coordinates[0]);
    final latitude = _parseDouble(coordinates[1]);
    if (latitude == null ||
        longitude == null ||
        latitude.abs() > 90 ||
        longitude.abs() > 180 ||
        (latitude == 0 && longitude == 0)) {
      return null;
    }

    final rawDirection = json['directionId'];

    return Vehicle(
      vehicleId: vehicleId,
      agencyId: agencyId,
      position: LatLng(latitude, longitude),
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      label: _parseString(json['label']),
      routeId: _parseString(json['routeId']),
      tripSourceId: _parseString(json['tripSourceId']),
      journeyId: _parseString(json['journeyId']),
      directionId: rawDirection is bool ? rawDirection : null,
      bearing: _parseDouble(json['bearing']),
      speed: _parseDouble(json['speed']),
      currentStopId: _parseString(json['currentStopId']),
      currentStatus: VehicleStopStatus.fromApi(json['currentStatus']),
      occupancy: OccupancyEstimate.tryParse(json['occupancy']),
      isEstimated: json['estimated'] == true,
    );
  }

  final String vehicleId;
  final String agencyId;
  final LatLng position;
  final DateTime updatedAt;
  final String? label;
  final String? routeId;
  final String? tripSourceId;
  final String? journeyId;
  final bool? directionId;

  /// Graus en sentit horari des del nord.
  final double? bearing;

  /// m/s
  final double? speed;
  final String? currentStopId;
  final VehicleStopStatus? currentStatus;

  /// Ocupació estimada (#318), si el backend la coneix.
  final OccupancyEstimate? occupancy;

  /// Si l'operador no envia la posició (TRAM) i el backend l'ha calculada a
  /// partir de les hores previstes d'arribada.
  final bool isEstimated;

  /// Identificador únic: el vehicleId només és únic dins d'una agència.
  String get key => '$agencyId/$vehicleId';

  /// Velocitat en km/h, si el feed la proporciona.
  double? get speedKmh => speed == null ? null : speed! * 3.6;
}
