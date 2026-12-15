import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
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

  /// La petició de mostrar l'estació de bicicletes al mapa: la centra i, si
  /// se'n coneix l'operador, n'obre la fitxa. Null sense coordenades.
  ShowPointRequest? toShowPointRequest() {
    final location = point;
    if (location == null) return null;
    final realName = stationName?.trim();
    return ShowPointRequest(
      location,
      agencyId: agencyId,
      stationId: stationId,
      stationName: realName == null || realName.isEmpty ? name : realName,
    );
  }

  /// La parada per obrir-ne la fitxa al mapa. Null per a les estacions de
  /// bicicletes i si no se'n sap l'operador. Sense coordenades, la fitxa
  /// s'obre igualment però el mapa no es mou.
  Stop? toStop() {
    final agency = agencyId;
    if (isBikeStation || agency == null || agency.isEmpty) return null;
    final realName = stationName?.trim();
    return Stop(
      id: stationId,
      name: realName == null || realName.isEmpty ? name : realName,
      latitude: point?.latitude ?? 0,
      longitude: point?.longitude ?? 0,
      agencyId: agency,
    );
  }
}
