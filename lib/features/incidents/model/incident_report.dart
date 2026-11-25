import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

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
}

class IncidentReport {
  const IncidentReport({
    required this.type,
    required this.severity,
    required this.location,
    this.lineOrStreet,
    this.description,
  });

  final IncidentType type;
  final IncidentSeverity severity;
  final LatLng location;
  final String? lineOrStreet;
  final String? description;

  Map<String, dynamic> toJson() {
    return {
      'type': type.apiValue,
      'severity': severity.apiValue,
      'latitude': location.latitude,
      'longitude': location.longitude,
      if (lineOrStreet != null && lineOrStreet!.isNotEmpty)
        'affected_target': lineOrStreet,
      if (description != null && description!.isNotEmpty)
        'description': description,
    };
  }
}
