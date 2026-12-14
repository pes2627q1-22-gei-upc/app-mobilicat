import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/home/widgets/route_options_sheet.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/incidents/services/incidents_service.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/user_incidents.dart';
import 'package:app_mobilicat/features/routes/view/route_detail_screen.dart';
import 'package:app_mobilicat/features/routes/widgets/arrival_estimate_indicator.dart';
import 'package:app_mobilicat/features/routes/widgets/itinerary_timeline.dart';
import 'package:app_mobilicat/features/routes/widgets/multimodal_widgets.dart';
import 'package:app_mobilicat/features/routes/widgets/route_congestion_notice.dart';
import 'package:app_mobilicat/features/routes/widgets/route_reliability_indicator.dart';
import 'package:app_mobilicat/features/routes/widgets/user_incidents_notice.dart';
import 'package:flutter/material.dart';

/// Itineraris entre l'origen i el destí del planificador (en transport
/// públic, en bici compartida...). En tocar-ne un s'obre el detall pas a pas.
class RouteResultsScreen extends StatelessWidget {
  const RouteResultsScreen({
    required this.itineraries,
    required this.originName,
    required this.destinationName,
    super.key,
    this.userIncidents,
    this.title,
  });

  final List<Itinerary> itineraries;

  /// Títol de la pantalla; per defecte, «Transport públic».
  final String? title;
  final String originName;
  final String destinationName;

  /// Avisos dels usuaris. Per defecte, els d'[IncidentsService].
  final List<IncidentReport>? userIncidents;

  List<IncidentReport> get _userIncidents =>
      userIncidents ?? IncidentsService.instance.knownIncidents;

  void _open(BuildContext context, Itinerary itinerary) {
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => RouteDetailScreen(
          itinerary: itinerary,
          userIncidents: _userIncidents,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.screenOf(context),
      appBar: AppBar(
        backgroundColor: AppTheme.screenOf(context),
        elevation: 0,
        foregroundColor: AppTheme.primaryOf(context),
        centerTitle: false,
        title: Text(
          title ?? tr('Transport públic'),
          style: TextStyle(
            color: AppTheme.primaryOf(context),
            fontWeight: FontWeight.bold,
            fontSize: 22,
          ),
        ),
      ),
      body: itineraries.isEmpty
          ? const _NoRoutes()
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              itemCount: itineraries.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Text(
                    '$originName → $destinationName',
                    style: TextStyle(
                      fontSize: 14,
                      color: AppTheme.textSecondaryOf(context),
                    ),
                  );
                }
                // L'API no dona nom a l'origen ni al destí: hi posem el que
                // ha triat l'usuari al planificador.
                final itinerary = itineraries[index - 1].withEndpointNames(
                  origin: originName,
                  destination: destinationName,
                );
                return ItineraryCard(
                  userIncidentCount: userIncidentsOn(
                    itinerary,
                    _userIncidents,
                  ).length,
                  itinerary: itinerary,
                  onTap: () => _open(context, itinerary),
                );
              },
            ),
    );
  }
}

class _NoRoutes extends StatelessWidget {
  const _NoRoutes();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.route_outlined,
              size: 56,
              color: AppTheme.primaryOf(context).withAlpha(100),
            ),
            const SizedBox(height: 16),
            Text(
              tr('No s’ha trobat cap ruta'),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimaryOf(context),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr('Prova amb un altre origen o destí.'),
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textSecondaryOf(context)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Targeta resum d'un itinerari: hores, durada, transbords i línies.
class ItineraryCard extends StatelessWidget {
  const ItineraryCard({
    required this.itinerary,
    required this.onTap,
    super.key,
    this.userIncidentCount = 0,
  });

  final Itinerary itinerary;
  final VoidCallback onTap;

  /// Avisos d'usuaris (no oficials) a prop de la ruta.
  final int userIncidentCount;

  @override
  Widget build(BuildContext context) {
    final transfers = itinerary.transfers;
    final walk = RouteOptionsSheet.formatDistance(itinerary.walkDistanceMeters);
    final details = [
      switch (transfers) {
        0 => tr('Sense transbords'),
        1 => tr('1 transbord'),
        _ => tr('{0} transbords', [transfers]),
      },
      if (itinerary.walkDistanceMeters > 0) tr('{0} a peu', [walk]),
      if (itinerary.bikeDistanceMeters > 0)
        tr('{0} en bici', [
          RouteOptionsSheet.formatDistance(itinerary.bikeDistanceMeters),
        ]),
    ].join(' · ');
    final hasRealtime = itinerary.transitLegs.any((leg) => leg.isRealtime);
    final arrival = itinerary.arrivalEstimate;
    // Amb una hora d'arribada, la fiabilitat només surt al detall: dues
    // etiquetes de colors semblants es confondrien.
    final reliability = arrival == null ? itinerary.reliability : null;
    final congestion = itinerary.congestionLevel;
    final isCrowded = congestion?.isCrowded ?? false;

    return Material(
      color: AppTheme.backgroundOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppTheme.borderOf(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${formatDepartureTime(itinerary.startTime)} – '
                      '${formatDepartureTime(itinerary.endTime)}',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textPrimaryOf(context),
                      ),
                    ),
                  ),
                  Text(
                    RouteOptionsSheet.formatDuration(itinerary.duration),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryOf(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                details,
                style: TextStyle(
                  fontSize: 13,
                  color: AppTheme.textSecondaryOf(context),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // Línies i trams en bici, en ordre (US #21).
                  for (final leg in itinerary.legs)
                    if (leg.line case final line?)
                      LineBadge(line: line, mode: leg.mode)
                    else if (leg.mode.isCycling)
                      LegModeChip(mode: leg.mode),
                  if (hasRealtime) const DepartureSourceChip(isRealtime: true),
                  if (itinerary.alerts.isNotEmpty)
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 20,
                      color: incidentColor,
                      semanticLabel: tr('Té incidències'),
                    ),
                  // Més discret que les oficials: no estan verificats.
                  if (userIncidentCount > 0)
                    Icon(
                      Icons.groups_rounded,
                      size: 18,
                      color: AppTheme.textMutedOf(context),
                      semanticLabel: userIncidentsLabel(userIncidentCount),
                    ),
                ],
              ),
              if (arrival != null || reliability != null || isCrowded) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (arrival != null) ArrivalEstimateChip(estimate: arrival),
                    if (reliability != null)
                      ReliabilityChip(level: reliability.level),
                    if (isCrowded) CongestionChip(level: congestion!),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
