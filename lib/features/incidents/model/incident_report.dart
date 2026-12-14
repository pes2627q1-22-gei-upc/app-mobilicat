import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/incidents/model/incident_vote.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// On és una incidència: a una parada o a una línia. El backend en demana
/// almenys una (`routeId` o `stopId`).
enum IncidentTargetKind { stop, line }

/// Tipus d'incidència: els mateixos que `TIncident` del backend.
enum IncidentType {
  delay('DELAY', 'Retard', Icons.schedule_rounded),
  serviceCut('SERVICE_CUT', 'Tall de servei', Icons.block_rounded),
  detour('DETOUR', 'Desviament', Icons.alt_route_rounded),
  traffic('TRAFFIC', 'Trànsit', Icons.traffic_rounded),
  other('OTHER', 'Altres', Icons.warning_amber_rounded);

  IncidentType(this.apiValue, this.labelCa, this.icon);

  final String apiValue;
  final String labelCa;
  final IconData icon;

  /// Nom traduït a l'idioma de l'app.
  String get label => tr(labelCa);

  static IncidentType fromApiValue(Object? raw) {
    final value = raw?.toString().trim().toUpperCase();
    return IncidentType.values.firstWhere(
      (item) => item.apiValue == value,
      orElse: () => IncidentType.other,
    );
  }
}

/// D'on surt una incidència (`TDataSource` del backend).
enum IncidentSource {
  /// D'un operador de transport.
  official('OFFICIAL', 'Oficial', Color(0xFF1C7ED6)),

  /// D'un usuari de Mobilicat. Només aquestes es poden valorar.
  community('COMMUNITY', 'Usuari', Color(0xFFD97706));

  IncidentSource(this.apiValue, this.labelCa, this.color);

  final String apiValue;
  final String labelCa;
  final Color color;

  String get label => tr(labelCa);

  static IncidentSource fromApiValue(Object? raw) {
    final value = raw?.toString().trim().toUpperCase();
    return value == official.apiValue ? official : community;
  }
}

/// Estat d'una incidència segons les seves dates (`IncidentStatus`).
enum IncidentStatus {
  scheduled('SCHEDULED'),
  active('ACTIVE'),
  expired('EXPIRED');

  IncidentStatus(this.apiValue);

  final String apiValue;

  static IncidentStatus fromApiValue(Object? raw) {
    final value = raw?.toString().trim().toUpperCase();
    return IncidentStatus.values.firstWhere(
      (item) => item.apiValue == value,
      orElse: () => IncidentStatus.active,
    );
  }
}

/// Què ha decidit un administrador d'una incidència d'un usuari
/// (`TIncidentValidation`). Les oficials no es revisen.
enum IncidentValidation {
  unconfirmed('UNCONFIRMED'),
  confirmed('CONFIRMED'),

  /// És falsa: l'app no la mostra.
  dismissed('DISMISSED');

  IncidentValidation(this.apiValue);

  final String apiValue;

  static IncidentValidation fromApiValue(Object? raw) {
    final value = raw?.toString().trim().toUpperCase();
    return IncidentValidation.values.firstWhere(
      (item) => item.apiValue == value,
      orElse: () => IncidentValidation.unconfirmed,
    );
  }
}

/// Una incidència de `GET /incidents`, o una de nova per a `POST /incidents`.
class IncidentReport {
  const IncidentReport({
    required this.type,
    this.id,
    this.description,
    this.source = IncidentSource.community,
    this.status = IncidentStatus.active,
    this.agencyId,
    this.routeId,
    this.stopId,
    this.location,
    this.startsAt,
    this.endsAt,
    this.createdAt,
    this.isMine = false,
    this.votes = const IncidentVotes(),
  });

  /// Llegeix un `IncidentResponseDto` del backend.
  factory IncidentReport.fromJson(Map<String, dynamic> json) {
    return IncidentReport(
      id: (json['incidentId'] ?? json['id'])?.toString(),
      type: IncidentType.fromApiValue(json['type']),
      description: json['description']?.toString(),
      source: IncidentSource.fromApiValue(json['source']),
      status: IncidentStatus.fromApiValue(json['status']),
      agencyId: _string(json['agencyId']),
      routeId: _string(json['routeId']),
      stopId: _string(json['stopId']),
      location: _geoPoint(json['location']),
      startsAt: _date(json['startsAt']),
      endsAt: _date(json['endsAt']),
      createdAt: _date(json['createdAt']),
      isMine: json['isMine'] == true,
      votes: IncidentVotes.fromJson(json),
    );
  }

  final String? id;
  final IncidentType type;
  final String? description;
  final IncidentSource source;
  final IncidentStatus status;
  final String? agencyId;
  final String? routeId;
  final String? stopId;

  /// On és la parada afectada; null si només afecta una línia.
  final LatLng? location;
  final DateTime? startsAt;

  /// Null: fins que es tanqui (només les oficials).
  final DateTime? endsAt;
  final DateTime? createdAt;

  /// L'ha publicada l'usuari que ha iniciat sessió (no la pot valorar).
  final bool isMine;

  /// Valoracions «útil / no útil» dels altres usuaris.
  final IncidentVotes votes;

  IncidentTargetKind get targetKind =>
      stopId != null ? IncidentTargetKind.stop : IncidentTargetKind.line;

  /// Només es poden valorar les incidències d'altres usuaris.
  bool get canBeRated =>
      source == IncidentSource.community && !isMine && id != null;

  IncidentReport copyWithVotes(IncidentVotes votes) {
    return IncidentReport(
      id: id,
      type: type,
      description: description,
      source: source,
      status: status,
      agencyId: agencyId,
      routeId: routeId,
      stopId: stopId,
      location: location,
      startsAt: startsAt,
      endsAt: endsAt,
      createdAt: createdAt,
      isMine: isMine,
      votes: votes,
    );
  }

  /// Cos de `POST /incidents` (`CreateIncidentDto`). Sense dates, el backend
  /// la fa començar ara i durar 2 h.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'type': type.apiValue,
      'description': description?.trim() ?? '',
      if (routeId != null && routeId!.isNotEmpty) 'routeId': routeId,
      if (stopId != null && stopId!.isNotEmpty) 'stopId': stopId,
    };
  }

  static String? _string(Object? raw) {
    final value = raw?.toString().trim();
    return value == null || value.isEmpty ? null : value;
  }

  static DateTime? _date(Object? raw) =>
      raw == null ? null : DateTime.tryParse(raw.toString())?.toLocal();

  /// GeoJSON `{ "type": "Point", "coordinates": [lon, lat] }`.
  static LatLng? _geoPoint(Object? raw) {
    if (raw is! Map) return null;
    final coordinates = raw['coordinates'];
    if (coordinates is! List || coordinates.length < 2) return null;
    final lon = coordinates[0];
    final lat = coordinates[1];
    if (lon is! num || lat is! num) return null;
    return LatLng(lat.toDouble(), lon.toDouble());
  }
}
