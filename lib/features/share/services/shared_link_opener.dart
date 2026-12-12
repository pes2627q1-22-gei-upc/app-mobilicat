import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/incidents/services/incidents_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:app_mobilicat/features/share/model/shared_link.dart';
import 'package:flutter/widgets.dart';

/// Per què no s'ha pogut obrir un enllaç, per a l'usuari.
class SharedLinkException implements Exception {
  const SharedLinkException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Enllaços que arriben amb l'app ja oberta (Android). S'ha de registrar
/// abans de `runApp`: si no, Flutter obriria una altra app a sobre.
class SharedLinkInbox with WidgetsBindingObserver {
  static SharedLinkInbox instance = SharedLinkInbox();

  /// L'últim enllaç. `AppShell` l'atén.
  final ValueNotifier<SharedLink?> links = ValueNotifier(null);

  @override
  Future<bool> didPushRouteInformation(
    RouteInformation routeInformation,
  ) async {
    final link = SharedLink.tryParse(routeInformation.uri);
    if (link == null) return false;
    links.value = link;
    return true;
  }
}

/// Busca les dades d'un enllaç compartit (#292) i diu què s'ha d'obrir.
class SharedLinkOpener {
  SharedLinkOpener({StopsApiService? stops, IncidentsService? incidents})
    : _stops = stops ?? StopsApiService(),
      _ownsStops = stops == null,
      _incidents = incidents ?? IncidentsService.instance;

  final StopsApiService _stops;
  final bool _ownsStops;
  final IncidentsService _incidents;

  /// Llança [SharedLinkException] si ja no existeix o no es pot carregar.
  Future<MapTargetRequest> resolve(SharedLink link) async {
    try {
      return switch (link) {
        SharedRouteLink(:final origin, :final destination, :final itinerary) =>
          OpenRouteRequest(
            origin: origin,
            destination: destination,
            itinerary: itinerary,
          ),
        SharedStopLink(:final agencyId, :final stopId) => OpenStopRequest(
          await _stop(agencyId, stopId),
        ),
        SharedIncidentLink(:final incidentId) => await _incident(incidentId),
      };
    } on SharedLinkException {
      rethrow;
    } on IncidentsException catch (error) {
      throw SharedLinkException(error.message);
    } on Exception catch (error) {
      debugPrint('No s’ha pogut obrir l’enllaç compartit: $error');
      throw SharedLinkException(
        tr('No s’ha pogut obrir l’enllaç. Pot ser que ja no existeixi.'),
      );
    }
  }

  Future<Stop> _stop(String agencyId, String stopId) async {
    final json = await _stops.fetchStopDetails(agencyId, stopId);
    return Stop.fromJson({'stopId': stopId, 'agencyId': agencyId, ...json});
  }

  /// Obre la parada o la línia afectada, amb les incidències a la vista.
  Future<MapTargetRequest> _incident(String incidentId) async {
    final incident = await _incidents.getIncident(incidentId);
    if (incident.status == IncidentStatus.expired) {
      throw SharedLinkException(tr('La incidència compartida ja ha acabat.'));
    }
    final agencyId = incident.agencyId;
    final stopId = incident.stopId;
    final routeId = incident.routeId;
    if (agencyId != null && stopId != null) {
      return OpenStopRequest(
        await _stop(agencyId, stopId),
        showIncidents: true,
      );
    }
    if (agencyId != null && routeId != null) {
      return OpenLineRequest(
        _line(
          agencyId,
          routeId,
          await _stops.fetchLineDetails(agencyId, routeId),
        ),
        showIncidents: true,
      );
    }
    throw const FormatException('Incidència sense parada ni línia');
  }

  FavouriteLine _line(
    String agencyId,
    String routeId,
    Map<String, dynamic> json,
  ) {
    final type = json['routeType']?.toString().toLowerCase();
    final name = json['routeShortName'] ?? json['routeLongName'];
    return FavouriteLine(
      agencyId: agencyId,
      routeId: routeId,
      name: name?.toString() ?? '',
      colorValue:
          (lineColorFromApi(json['routeColor']) ?? const Color(0xFF2B3A67))
              .toARGB32(),
      transportType: type == 'rail' ? 'train' : type,
    );
  }

  void dispose() {
    if (_ownsStops) _stops.dispose();
  }
}
