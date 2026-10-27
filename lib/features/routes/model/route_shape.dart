class RouteShape {
  final String shapeId;
  final String agencyId;
  final String? sourceId;
  final List<List<double>> coordinates;

  const RouteShape({
    required this.shapeId,
    required this.agencyId,
    this.sourceId,
    required this.coordinates,
  });

  factory RouteShape.fromJson(
    Map<String, dynamic> json, {
    required String agencyId,
  }) {
    final geom = json['geom'];
    final rawCoordinates =
        geom is Map ? geom['coordinates'] : null;

    final coordinates = <List<double>>[];

    if (rawCoordinates is List) {
      for (final point in rawCoordinates) {
        if (point is List && point.length >= 2) {
          final longitude = point[0];
          final latitude = point[1];

          if (longitude is num && latitude is num) {
            coordinates.add([
              longitude.toDouble(),
              latitude.toDouble(),
            ]);
          }
        }
      }
    }

    return RouteShape(
      shapeId: json['shapeId']?.toString() ?? '',
      agencyId: json['agencyId']?.toString() ?? agencyId,
      sourceId: json['sourceId']?.toString(),
      coordinates: coordinates,
    );
  }
}