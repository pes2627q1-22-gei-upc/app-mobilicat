import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:latlong2/latlong.dart';

/// Estació de bicicleta compartida (Bicing, Ambici...) de `GET /stations`.
///
/// L'estat (`status`) és en temps real i pot faltar: el backend el posa a
/// null si l'operador no l'informa o si el planificador no respon. Sense
/// estat, les xifres no se saben (vegeu [hasLiveStatus]).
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
    this.hasLiveStatus = true,
    this.bikesDisabled,
    this.docksDisabled,
  });

  factory BikeStation.fromJson(Map<String, dynamic> json) {
    final geom = json['geom'] is Map
        ? Map<String, dynamic>.from(json['geom'] as Map)
        : const <String, dynamic>{};
    final coordinates = geom['coordinates'] is List
        ? geom['coordinates'] as List<dynamic>
        : const <dynamic>[];
    final rawStatus = json['status'];
    final stationStatus = rawStatus is Map
        ? Map<String, dynamic>.from(rawStatus)
        : const <String, dynamic>{};

    return BikeStation(
      stationId: json['stationId']?.toString() ?? '',
      agencyId: json['agencyId']?.toString() ?? '',
      name:
          json['name']?.toString() ??
          json['shortName']?.toString() ??
          tr('Estació de bicicletes'),
      // GeoJSON: [longitud, latitud].
      longitude: coordinates.length >= 2 && coordinates[0] is num
          ? (coordinates[0] as num).toDouble()
          : 0,
      latitude: coordinates.length >= 2 && coordinates[1] is num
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
      hasLiveStatus: rawStatus is Map,
      bikesDisabled: (stationStatus['numBikesDisabled'] as num?)?.toInt(),
      docksDisabled: (stationStatus['numDocksDisabled'] as num?)?.toInt(),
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

  /// `IN_SERVICE`, `STOPPED`... o `UNKNOWN` sense estat.
  final String status;

  /// Si hi ha dades en temps real. Sense, [bikesAvailable] i
  /// [docksAvailable] són 0 però no vol dir que no n'hi hagi.
  final bool hasLiveStatus;

  /// Bicis espatllades (`numBikesDisabled`); null si l'operador no ho diu.
  final int? bikesDisabled;

  /// Ancoratges fora de servei (`numDocksDisabled`); null si no es diu.
  final int? docksDisabled;

  /// Còpia amb una altra posició (per no perdre-la si l'API en dona una
  /// d'invàlida).
  BikeStation copyWithLocation(double latitude, double longitude) {
    return BikeStation(
      stationId: stationId,
      agencyId: agencyId,
      name: name,
      latitude: latitude,
      longitude: longitude,
      capacity: capacity,
      bikesAvailable: bikesAvailable,
      docksAvailable: docksAvailable,
      isRenting: isRenting,
      isReturning: isReturning,
      status: status,
      hasLiveStatus: hasLiveStatus,
      bikesDisabled: bikesDisabled,
      docksDisabled: docksDisabled,
    );
  }

  /// Places que no són ni bicis disponibles ni llocs lliures: espatllades,
  /// ancoratges bloquejats o fora de servei. Null si no es pot calcular
  /// (sense dades en temps real o sense capacitat); mai negatiu.
  int? get unaccounted {
    if (!hasLiveStatus || capacity <= 0) return null;
    final rest = capacity - bikesAvailable - docksAvailable;
    return rest < 0 ? 0 : rest;
  }

  LatLng get location => LatLng(latitude, longitude);

  bool get hasValidCoordinates =>
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180 &&
      (latitude != 0 || longitude != 0);

  /// Se sap que s'hi pot agafar una bici ara mateix.
  bool get canRent => hasLiveStatus && isRenting && bikesAvailable > 0;

  /// Se sap que s'hi pot deixar una bici ara mateix.
  bool get canReturn => hasLiveStatus && isReturning && docksAvailable > 0;

  /// Estat en català, per a la fitxa.
  String get statusLabel {
    if (!hasLiveStatus) return tr('Sense dades en temps real');
    return switch (status) {
      'IN_SERVICE' => tr('En servei'),
      'STOPPED' || 'CLOSED' => tr('Fora de servei'),
      'PLANNED' => tr('Encara no funciona'),
      _ => tr('Estat desconegut'),
    };
  }
}
