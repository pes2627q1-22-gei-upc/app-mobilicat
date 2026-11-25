import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:latlong2/latlong.dart';

class BikeStation {
  const BikeStation({
    required this.stationId,
    required this.agencyId,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.capacity,
    required this.bikesAvailable,
    required this.docksAvailable,
    required this.isRenting,
    required this.isReturning,
    required this.status,
  });

  factory BikeStation.fromJson(Map<String, dynamic> json) {
    final geom = json['geom'] as Map<String, dynamic>? ?? {};
    final coordinates = geom['coordinates'] as List<dynamic>? ?? [];
    final stationStatus = json['status'] as Map<String, dynamic>? ?? {};

    return BikeStation(
      stationId: json['stationId']?.toString() ?? '',
      agencyId: json['agencyId']?.toString() ?? '',
      name:
          json['name']?.toString() ??
          json['shortName']?.toString() ??
          tr('Estació de bicicletes'),
      // GeoJSON: [longitud, latitud].
      longitude: coordinates.length >= 2
          ? (coordinates[0] as num).toDouble()
          : 0,
      latitude: coordinates.length >= 2
          ? (coordinates[1] as num).toDouble()
          : 0,
      capacity: (json['capacity'] as num?)?.toInt() ?? 0,
      bikesAvailable:
          (stationStatus['numBikesAvailable'] as num?)?.toInt() ?? 0,
      docksAvailable:
          (stationStatus['numDocksAvailable'] as num?)?.toInt() ?? 0,
      isRenting: stationStatus['isRenting'] == true,
      isReturning: stationStatus['isReturning'] == true,
      status: stationStatus['status']?.toString() ?? 'UNKNOWN',
    );
  }

  final String stationId;
  final String agencyId;
  final String name;
  final double latitude;
  final double longitude;
  final int capacity;
  final int bikesAvailable;
  final int docksAvailable;
  final bool isRenting;
  final bool isReturning;
  final String status;

  LatLng get location => LatLng(latitude, longitude);

  bool get hasValidCoordinates =>
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180 &&
      (latitude != 0 || longitude != 0);
}
