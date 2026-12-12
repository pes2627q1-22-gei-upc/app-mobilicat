import 'dart:async';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/share/model/shared_link.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// Obre el menú de compartir del sistema amb [text]. [origin] és on surt a
/// l'iPad. Llança si el dispositiu no en té.
typedef SystemShare = Future<void> Function(String text, Rect? origin);

/// Comparteix parades, rutes i incidències (#291) amb el menú del sistema:
/// WhatsApp, Telegram, Instagram, correu... Els navegadors que no en tenen
/// copien l'enllaç.
class LinkSharer {
  LinkSharer({SystemShare? systemShare})
    : _systemShare = systemShare ?? _shareWithPlugin;

  /// Instància de l'app; els tests la poden substituir.
  static LinkSharer instance = LinkSharer();

  final SystemShare _systemShare;

  static Future<void> _shareWithPlugin(String text, Rect? origin) async {
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        sharePositionOrigin: origin,
        mailToFallbackEnabled: false,
      ),
    );
  }

  /// Null si la parada no es pot enllaçar (no és del backend).
  static SharedStopLink? linkToStop(Stop stop) {
    final agencyId = stop.agencyId ?? '';
    if (agencyId.isEmpty || stop.id.isEmpty) return null;
    return SharedStopLink(agencyId: agencyId, stopId: stop.id);
  }

  static SharedRouteLink linkToItinerary(Itinerary itinerary) {
    final origin = _placeOf(itinerary.origin);
    final destination = _placeOf(itinerary.destination);
    final legs = [...itinerary.legs];
    legs.first = legs.first.withPlaces(
      from: legs.first.from.withName(origin.label),
    );
    legs.last = legs.last.withPlaces(
      to: legs.last.to.withName(destination.label),
    );
    return SharedRouteLink(
      origin: origin,
      destination: destination,
      itinerary: Itinerary(legs: legs),
    );
  }

  /// «La teva ubicació» no vol dir res per a qui rep l'enllaç.
  static PlannerPlace _placeOf(ItineraryPlace place) =>
      place.name.isEmpty || place.name == PlannerPlace.currentLocationLabel
      ? PlannerPlace.mapPoint(place.point)
      : PlannerPlace.address(label: place.name, point: place.point);

  Future<void> shareStop(BuildContext context, Stop stop) async {
    final link = linkToStop(stop);
    if (link == null) return;
    await _share(context, tr('Parada {0}', [stop.name]), link);
  }

  Future<void> shareItinerary(BuildContext context, Itinerary itinerary) {
    final link = linkToItinerary(itinerary);
    final lines = [
      for (final leg in itinerary.transitLegs) ?leg.line?.shortName,
    ].join(' → ');
    final times =
        '${formatDepartureTime(itinerary.startTime)} – '
        '${formatDepartureTime(itinerary.endTime)}';
    final text = [
      tr('Ruta de {0} a {1}', [link.origin.label, link.destination.label]),
      if (lines.isEmpty) times else '$times · $lines',
    ].join('\n');
    return _share(context, text, link);
  }

  /// [place]: la parada o la línia afectada.
  Future<void> shareIncident(
    BuildContext context,
    IncidentReport incident, {
    required String place,
  }) async {
    final id = incident.id ?? '';
    if (id.isEmpty) return;
    final description = incident.description?.trim() ?? '';
    final text = [
      '${incident.type.label} · $place',
      if (description.isNotEmpty) description,
    ].join('\n');
    await _share(context, text, SharedIncidentLink(id));
  }

  Future<void> _share(
    BuildContext context,
    String text,
    SharedLink link,
  ) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    final url = link.toUri(Env.webUrl).toString();
    try {
      await _systemShare('$text\n$url', origin);
    } on Object catch (error) {
      debugPrint('Sense menú de compartir, es copia l’enllaç: $error');
      await Clipboard.setData(ClipboardData(text: url));
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(tr('Enllaç copiat.'))));
    }
  }
}
