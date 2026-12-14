import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/material.dart';

/// Què afecta la ruta activa (`AffectationType` del backend).
enum AffectationType {
  delay('DELAY', Icons.schedule_rounded),
  cancellation('CANCELLATION', Icons.block_rounded),

  /// Avís de l'operador.
  alert('ALERT', Icons.campaign_rounded),

  /// Incidència de l'app.
  incident('INCIDENT', Icons.warning_amber_rounded);

  AffectationType(this.apiValue, this.icon);

  final String apiValue;
  final IconData icon;
}

/// Una incidència o un retard que afecta la ruta activa (US #50).
@immutable
class RouteAffectation {
  const RouteAffectation({
    required this.id,
    required this.type,
    required this.sequence,
    required this.lineName,
    this.delaySeconds,
    this.incidentType,
    this.isConfirmed = true,
    this.description,
  });

  /// Null si no es pot llegir o és d'un tipus que l'app no coneix.
  static RouteAffectation? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final type = AffectationType.values
        .where((type) => type.apiValue == json['type'])
        .firstOrNull;
    final sequence = json['sequence'];
    final lineName = json['lineName'];
    final delay = json['delaySeconds'];
    final incidentType = json['incidentType'];
    final description = json['description'];
    if (id is! String ||
        type == null ||
        sequence is! num ||
        lineName is! String) {
      return null;
    }
    return RouteAffectation(
      id: id,
      type: type,
      sequence: sequence.toInt(),
      lineName: lineName,
      delaySeconds: delay is num ? delay.round() : null,
      incidentType: incidentType == null
          ? null
          : IncidentType.fromApiValue(incidentType),
      isConfirmed: json['isConfirmed'] != false,
      description: description is String && description.trim().isNotEmpty
          ? description.trim()
          : null,
    );
  }

  /// El mateix mentre dura.
  final String id;
  final AffectationType type;

  /// Posició a `Itinerary.legs` del primer tram afectat.
  final int sequence;
  final String lineName;
  final int? delaySeconds;
  final IncidentType? incidentType;

  /// Fals si és una incidència d'un usuari que ningú no ha revisat.
  final bool isConfirmed;

  /// Text de l'operador o de l'usuari, sense traduir.
  final String? description;

  /// Què passa, en una línia.
  String get title => switch (type) {
    AffectationType.delay => tr('{0}: {1} min de retard', [
      lineName,
      ((delaySeconds ?? 0) / 60).round(),
    ]),
    AffectationType.cancellation => tr('{0}: el teu viatge no passa', [
      lineName,
    ]),
    AffectationType.alert => tr('{0}: avís de l’operador', [lineName]),
    AffectationType.incident =>
      '$lineName: ${(incidentType ?? IncidentType.other).label}',
  };
}

/// La ruta que l'usuari està fent ara.
@immutable
class ActiveRoute {
  const ActiveRoute({
    required this.id,
    required this.destinationName,
    required this.endsAt,
    this.affectations = const [],
    this.itinerary,
  });

  /// La resposta de `/me/active-route`. Llança [FormatException] si no és
  /// vàlida.
  factory ActiveRoute.fromJson(Object? json, {Itinerary? itinerary}) {
    if (json case {
      'activeRouteId': final String id,
      'destinationName': final String destinationName,
      'endsAt': final String endsAt,
    }) {
      final affectations = json['affectations'];
      return ActiveRoute(
        id: id,
        destinationName: destinationName,
        endsAt: DateTime.parse(endsAt).toLocal(),
        itinerary: itinerary,
        affectations: [
          if (affectations is List)
            for (final item in affectations) ?RouteAffectation.tryParse(item),
        ],
      );
    }
    throw const FormatException('Ruta activa');
  }

  /// Canvia cada cop que s'inicia una ruta.
  final String id;
  final String destinationName;

  /// Arribada prevista.
  final DateTime endsAt;

  /// La més greu primer.
  final List<RouteAffectation> affectations;

  /// Null si es va iniciar en un altre dispositiu.
  final Itinerary? itinerary;

  ActiveRoute withItinerary(Itinerary? value) => ActiveRoute(
    id: id,
    destinationName: destinationName,
    endsAt: endsAt,
    affectations: affectations,
    itinerary: value,
  );
}
