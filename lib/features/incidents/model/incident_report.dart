import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

enum IncidentTargetKind {
  stop('stop'),
  line('line'),
  general('general');

  IncidentTargetKind(this.apiValue);

  final String apiValue;
}

enum IncidentType {
  trafficCut('traffic_cut', 'Tall de trànsit', Icons.block_rounded),
  transportDelay('transport_delay', 'Retard transport', Icons.schedule_rounded),
  breakdown('breakdown', 'Avaria / Obres', Icons.construction_rounded),
  crowding('crowding', 'Aglomeració', Icons.groups_rounded),
  other('other', 'Altres', Icons.warning_amber_rounded);

  IncidentType(this.apiValue, this.labelCa, this.icon);

  final String apiValue;
  final String labelCa;
  final IconData icon;

  /// Nom traduït a l'idioma de l'app.
  String get label => tr(labelCa);

  static IncidentType fromApiValue(String? raw) {
    return IncidentType.values.firstWhere(
      (item) => item.apiValue == raw,
      orElse: () => IncidentType.other,
    );
  }
}

enum IncidentSeverity {
  low('low', 'Lleu', Colors.amber),
  medium('medium', 'Moderada', Colors.orange),
  high('high', 'Greu', Colors.red);

  IncidentSeverity(this.apiValue, this.labelCa, this.color);

  final String apiValue;
  final String labelCa;
  final Color color;

  /// Nom traduït a l'idioma de l'app.
  String get label => tr(labelCa);

  static IncidentSeverity fromApiValue(String? raw) {
    return IncidentSeverity.values.firstWhere(
      (item) => item.apiValue == raw,
      orElse: () => IncidentSeverity.medium,
    );
  }
}

class IncidentReport {
  const IncidentReport({
    required this.type,
    required this.severity,
    required this.location,
    this.id,
    this.targetKind = IncidentTargetKind.general,
    this.stopId,
    this.stopName,
    this.routeId,
    this.routeName,
    this.lineOrStreet,
    this.description,
    this.createdAt,
  });

  factory IncidentReport.fromJson(Map<String, dynamic> json) {
    final rawLat = json['latitude'];
    final rawLon = json['longitude'];

    final lat = rawLat is num ? rawLat.toDouble() : 41.3851;
    final lon = rawLon is num ? rawLon.toDouble() : 2.1734;

    final stopId = (json['stop_id'] ?? json['stopId']) as String?;
    final routeId = (json['route_id'] ?? json['routeId']) as String?;
    final rawKind = (json['target_kind'] ?? json['targetKind']) as String?;

    var resolvedKind = IncidentTargetKind.general;

    if (rawKind == IncidentTargetKind.stop.apiValue || stopId != null) {
      resolvedKind = IncidentTargetKind.stop;
    } else if (rawKind == IncidentTargetKind.line.apiValue || routeId != null) {
      resolvedKind = IncidentTargetKind.line;
    }

    final rawDate = (json['created_at'] ?? json['createdAt']) as String?;

    return IncidentReport(
      id: json['id']?.toString(),
      targetKind: resolvedKind,
      stopId: stopId,
      stopName: (json['stop_name'] ?? json['stopName']) as String?,
      routeId: routeId,
      routeName: (json['route_name'] ?? json['routeName']) as String?,
      type: IncidentType.fromApiValue(json['type'] as String?),
      severity: IncidentSeverity.fromApiValue(json['severity'] as String?),
      location: LatLng(lat, lon),
      lineOrStreet:
          (json['affected_target'] ?? json['line_or_street']) as String?,
      description: json['description'] as String?,
      createdAt: rawDate == null ? null : DateTime.tryParse(rawDate),
    );
  }

  final String? id;
  final IncidentTargetKind targetKind;
  final String? stopId;
  final String? stopName;
  final String? routeId;
  final String? routeName;
  final IncidentType type;
  final IncidentSeverity severity;
  final LatLng location;
  final String? lineOrStreet;
  final String? description;
  final DateTime? createdAt;

  String get effectiveTargetLabel {
    final trimmedLineOrStreet = lineOrStreet?.trim();

    if (trimmedLineOrStreet != null && trimmedLineOrStreet.isNotEmpty) {
      return trimmedLineOrStreet;
    }

    final trimmedStopName = stopName?.trim();

    if (trimmedStopName != null && trimmedStopName.isNotEmpty) {
      return trimmedStopName;
    }

    final trimmedRouteName = routeName?.trim();

    if (trimmedRouteName != null && trimmedRouteName.isNotEmpty) {
      return trimmedRouteName;
    }

    return '';
  }

  Map<String, dynamic> toJson() {
    final target = effectiveTargetLabel;

    return <String, dynamic>{
      'target_kind': targetKind.apiValue,
      'type': type.apiValue,
      'severity': severity.apiValue,
      'latitude': location.latitude,
      'longitude': location.longitude,
      if (stopId != null && stopId!.isNotEmpty) 'stop_id': stopId,
      if (stopName != null && stopName!.isNotEmpty) 'stop_name': stopName,
      if (routeId != null && routeId!.isNotEmpty) 'route_id': routeId,
      if (routeName != null && routeName!.isNotEmpty) 'route_name': routeName,
      if (target.isNotEmpty) 'affected_target': target,
      if (description != null && description!.trim().isNotEmpty)
        'description': description!.trim(),
    };
  }
}
