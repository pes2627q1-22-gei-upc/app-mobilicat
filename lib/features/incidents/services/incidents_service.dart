import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:flutter/foundation.dart';

class IncidentsService {
  IncidentsService._();

  static final IncidentsService instance = IncidentsService._();

  final List<IncidentReport> _mockSubmittedIncidents = [];

  /// Llista en memòria de les incidències enviades durant la sessió actual.
  List<IncidentReport> get submittedIncidents =>
      List.unmodifiable(_mockSubmittedIncidents);

  /// Simula l'enviament d'una incidència al backend (`POST /api/incidents`).
  Future<void> reportIncident(
    IncidentReport report, {
    bool simulateError = false,
    Duration delay = const Duration(milliseconds: 700),
  }) async {
    await Future<void>.delayed(delay);

    if (simulateError) {
      throw Exception(
        tr('Error simulat del servidor en enviar la incidència.'),
      );
    }

    _mockSubmittedIncidents.add(report);
    debugPrint('[MOCK IncidentsService] Incidència desada: ${report.toJson()}');
    debugPrint(
      '[MOCK IncidentsService] Total enviades en sessió: '
      '${_mockSubmittedIncidents.length}',
    );
  }
}
