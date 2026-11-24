import 'package:flutter/foundation.dart';

/// Línia desada al dispositiu (l'API no té línies desades). La identitat és
/// l'operador més la ruta: `agencyId` + `routeId`.
@immutable
class FavouriteLine {
  const FavouriteLine({
    required this.agencyId,
    required this.routeId,
    required this.name,
    required this.colorValue,
    this.transportType,
    this.operatorName,
  });

  /// Llança [FormatException] si falta algun camp obligatori o és d'un tipus
  /// incorrecte; qui carrega la llista salta aquestes entrades.
  factory FavouriteLine.fromJson(Map<String, dynamic> json) {
    final agencyId = json['agencyId'];
    final routeId = json['routeId'];
    final name = json['name'];
    final colorValue = json['colorValue'];
    if (agencyId is! String || agencyId.isEmpty) {
      throw const FormatException('Línia desada sense agencyId.');
    }
    if (routeId is! String || routeId.isEmpty) {
      throw const FormatException('Línia desada sense routeId.');
    }
    if (name is! String || name.isEmpty) {
      throw const FormatException('Línia desada sense nom.');
    }
    if (colorValue is! int) {
      throw const FormatException('Línia desada amb color no vàlid.');
    }

    final transportType = json['transportType'];
    final operatorName = json['operatorName'];
    return FavouriteLine(
      agencyId: agencyId,
      routeId: routeId,
      name: name,
      colorValue: colorValue,
      transportType: transportType is String ? transportType : null,
      operatorName: operatorName is String ? operatorName : null,
    );
  }

  final String agencyId;
  final String routeId;

  /// Nom curt de la línia, com ara «L3».
  final String name;

  /// Color com a ARGB (0xAARRGGBB), el de `Color.toARGB32()`.
  final int colorValue;
  final String? transportType;
  final String? operatorName;

  /// Clau d'identitat d'una línia.
  static String keyOf(String agencyId, String routeId) =>
      '$agencyId\u0001$routeId';

  String get key => keyOf(agencyId, routeId);

  Map<String, dynamic> toJson() => {
    'agencyId': agencyId,
    'routeId': routeId,
    'name': name,
    'colorValue': colorValue,
    'transportType': transportType,
    'operatorName': operatorName,
  };

  @override
  bool operator ==(Object other) =>
      other is FavouriteLine &&
      other.agencyId == agencyId &&
      other.routeId == routeId;

  @override
  int get hashCode => Object.hash(agencyId, routeId);
}
