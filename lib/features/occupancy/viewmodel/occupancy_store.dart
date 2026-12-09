import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/occupancy/model/occupancy.dart';
import 'package:app_mobilicat/features/occupancy/services/occupancy_api_service.dart';
import 'package:flutter/foundation.dart';

/// Ocupació dels vehicles compartida entre el mapa, la fitxa del vehicle i
/// les pròximes sortides (US #41).
///
/// Les estimacions arriben dins de `GET /vehicles` i `GET /departures`. Aquí
/// només es guarda el que l'usuari acaba d'informar, perquè es vegi a l'acte
/// a tot arreu fins que les dades del servidor el substitueixin.
class OccupancyStore extends ChangeNotifier {
  OccupancyStore({
    OccupancyApiService? service,
    SessionService? session,
    DateTime Function()? clock,
  }) : _service = service ?? OccupancyApiService(),
       _session = session ?? SessionService.instance,
       _clock = clock ?? DateTime.now;

  /// Instància de l'app. Es pot substituir als tests.
  static OccupancyStore instance = OccupancyStore();

  final OccupancyApiService _service;
  final SessionService _session;
  final DateTime Function() _clock;

  /// Passat aquest temps, l'informe propi deixa de prevaldre.
  static const Duration ownReportLifetime = Duration(minutes: 15);

  /// journeyId -> estimació després de l'últim informe de l'usuari.
  final Map<String, OccupancyEstimate> _ownReports = {};

  bool get isSignedIn => _session.isSignedIn;

  /// L'ocupació que s'ha de mostrar per al viatge [journeyId]: la del
  /// servidor ([fromServer]) o, si és més recent, la de l'últim informe de
  /// l'usuari.
  OccupancyEstimate? resolve(String? journeyId, OccupancyEstimate? fromServer) {
    final own = journeyId == null ? null : _ownReports[journeyId];
    if (own == null) return fromServer;

    if (_clock().difference(own.updatedAt) > ownReportLifetime) {
      _ownReports.remove(journeyId);
      return fromServer;
    }
    if (fromServer == null) return own;
    return fromServer.updatedAt.isBefore(own.updatedAt) ? own : fromServer;
  }

  /// Envia l'informe. Llança [OccupancyException] si no s'ha pogut enviar;
  /// en aquest cas no es mostra res com si s'hagués enviat.
  Future<void> report(OccupancyReport report) async {
    if (!_session.isSignedIn) {
      throw const OccupancyException(OccupancyErrorKind.sessionExpired);
    }

    final estimate = await _service.report(report);

    final journeyId = report.journeyId;
    if (journeyId != null) {
      _ownReports[journeyId] =
          estimate ?? OccupancyEstimate.ownReport(report.level, _clock());
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }
}
