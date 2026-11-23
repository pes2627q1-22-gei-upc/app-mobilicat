import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Parada (o estació de bicicletes) desada per l'usuari:
/// `/me/favourite-stations`.
@immutable
class FavouriteStation {
  const FavouriteStation({
    required this.stationId,
    required this.name,
    this.isBikeStation = false,
    this.stationName,
    this.agencyId,
    this.point,
    this.color,
  });

  factory FavouriteStation.fromJson(Map<String, dynamic> json) {
    final geom = json['geom'];
    final coordinates = geom is Map ? geom['coordinates'] : null;
    LatLng? point;
    if (coordinates is List &&
        coordinates.length >= 2 &&
        coordinates[0] is num &&
        coordinates[1] is num) {
      // GeoJSON: [lon, lat].
      point = LatLng(
        (coordinates[1] as num).toDouble(),
        (coordinates[0] as num).toDouble(),
      );
    }

    return FavouriteStation(
      stationId: json['stationId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      isBikeStation: json['type'] == 'docking_station',
      stationName: json['stationName']?.toString(),
      agencyId: json['agencyId']?.toString(),
      point: point,
      color: (json['color'] as num?)?.toInt(),
    );
  }

  /// `location_id` de la parada: el mateix id que `Stop.id`.
  final String stationId;

  /// Nom que li ha donat l'usuari.
  final String name;
  final bool isBikeStation;

  /// Nom real de la parada.
  final String? stationName;
  final String? agencyId;
  final LatLng? point;

  /// Color com a 0xRRGGBBAA.
  final int? color;
}
