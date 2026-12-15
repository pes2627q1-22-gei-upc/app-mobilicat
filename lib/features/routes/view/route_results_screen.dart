import 'dart:async';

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
import 'package:app_mobilicat/features/routes/widgets/swap_ends_button.dart';
import 'package:app_mobilicat/features/routes/widgets/user_incidents_notice.dart';
import 'package:flutter/material.dart';

/// No s'ha pogut calcular el trajecte al revés.
class RouteSwapException implements Exception {
  const RouteSwapException(this.message);

  /// Per a l'usuari.
  final String message;

  @override
  String toString() => message;
}

/// Itineraris entre l'origen i el destí del planificador (en transport
/// públic, en bici compartida...). En tocar-ne un s'obre el detall pas a pas.
class RouteResultsScreen extends StatefulWidget {
  const RouteResultsScreen({
    required this.itineraries,
    required this.originName,
    required this.destinationName,
    super.key,
    this.userIncidents,
    this.title,
    this.onSwap,
  });

  final List<Itinerary> itineraries;

  /// Títol de la pantalla; per defecte, «Transport públic».
  final String? title;
  final String originName;
  final String destinationName;

  /// Avisos dels usuaris. Per defecte, els d'[IncidentsService].
  final List<IncidentReport>? userIncidents;

  /// Calcula els itineraris del trajecte al revés; si no pot, llança una
  /// [RouteSwapException]. Sense, el botó de girar el trajecte no surt.
  final Future<List<Itinerary>> Function()? onSwap;

  @override
  State<RouteResultsScreen> createState() => _RouteResultsScreenState();
}

class _RouteResultsScreenState extends State<RouteResultsScreen> {
  late List<Itinerary> _itineraries = widget.itineraries;
  late String _originName = widget.originName;
  late String _destinationName = widget.destinationName;
  bool _swapping = false;

  List<IncidentReport> get _userIncidents =>
      widget.userIncidents ?? IncidentsService.instance.knownIncidents;

  Future<void> _swap() async {
    final onSwap = widget.onSwap;
    if (onSwap == null || _swapping) return;

    final messenger = ScaffoldMessenger.of(context);
    final previousOrigin = _originName;
    setState(() {
      _originName = _destinationName;
      _destinationName = previousOrigin;
      _itineraries = const [];
      _swapping = true;
    });
    var itineraries = const <Itinerary>[];
    try {
      itineraries = await onSwap();
    } on RouteSwapException catch (error) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    }
    if (!mounted) return;
    setState(() {
      _itineraries = itineraries;
      _swapping = false;
    });
  }

  void _open(BuildContext context, Itinerary itinerary) {
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (detailContext) => RouteDetailScreen(
          itinerary: itinerary,
          userIncidents: _userIncidents,
          onSwap: widget.onSwap == null
              ? null
              : () {
                  // Els itineraris del trajecte girat es trien a la llista.
                  Navigator.pop(detailContext);
                  unawaited(_swap());
                },
        ),
      ),
    );
  }

  Widget _ends(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            '$_originName → $_destinationName',
            style: TextStyle(
              fontSize: 14,
              color: AppTheme.textSecondaryOf(context),
            ),
          ),
        ),
        if (widget.onSwap != null)
          SwapEndsButton(
            onPressed: _swapping ? null : () => unawaited(_swap()),
          ),
      ],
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
          widget.title ?? tr('Transport públic'),
          style: TextStyle(
            color: AppTheme.primaryOf(context),
            fontWeight: FontWeight.bold,
            fontSize: 22,
          ),
        ),
      ),
      body: _itineraries.isEmpty
          ? Column(
              children: [
                if (widget.onSwap != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                    child: _ends(context),
                  ),
                Expanded(
                  child: _swapping
                      ? const Center(child: CircularProgressIndicator())
                      : const _NoRoutes(),
                ),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              itemCount: _itineraries.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                if (index == 0) return _ends(context);
                // L'API no dona nom a l'origen ni al destí: hi posem el que
                // ha triat l'usuari al planificador.
                final itinerary = _itineraries[index - 1].withEndpointNames(
                  origin: _originName,
                  destination: _destinationName,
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
                      color: incidentColorOf(context),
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
