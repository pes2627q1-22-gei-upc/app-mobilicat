import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/arrival_reports/widgets/arrival_report_sheet.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/auth/widgets/sign_in_prompt.dart';
import 'package:app_mobilicat/features/chat/view/open_line_chat.dart';
import 'package:app_mobilicat/features/home/model/line_path.dart';
import 'package:app_mobilicat/features/home/model/line_route.dart';
import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/model/stop_kind.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/home/widgets/map_sheet_inset.dart';
import 'package:app_mobilicat/features/home/widgets/station_quick_actions.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/incidents/model/transport_operator.dart';
import 'package:app_mobilicat/features/incidents/services/incidents_service.dart';
import 'package:app_mobilicat/features/incidents/widgets/incident_vote_buttons.dart';
import 'package:app_mobilicat/features/incidents/widgets/report_incident_sheet.dart';
import 'package:app_mobilicat/features/incidents/widgets/report_to_operator.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:app_mobilicat/features/moderation/widgets/blocked_notice.dart';
import 'package:app_mobilicat/features/moderation/widgets/report_content_sheet.dart';
import 'package:app_mobilicat/features/moderation/widgets/reported_content_placeholder.dart';
import 'package:app_mobilicat/features/occupancy/model/occupancy.dart';
import 'package:app_mobilicat/features/occupancy/widgets/occupancy_report_sheet.dart';
import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_lines_store.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_stations_store.dart';
import 'package:app_mobilicat/features/share/services/link_sharer.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

extension LineDirectionExt on LineDirection {
  List<String> get stops => stopNames;
}

extension PunctualityDayExt on PunctualityDay {
  double get onTimePercentage => percentage;

  String get dayName => dayLabel;
}

class PrintStops extends StatefulWidget {
  const PrintStops({
    required this.stops,
    super.key,
    this.onStopTap,
    this.onLineRouteLoaded,
    this.onClearRoute,
    this.onArrivalTap,
    this.onSetOrigin,
    this.onSetDestination,
    this.kindOf,
    this.operatorOf,
    this.targetRequests,
    this.stopsApiService,
    this.sheetInset,
  });

  final List<Stop> stops;
  final MapSheetInset? sheetInset;
  final StopsApiService? stopsApiService;
  final ValueListenable<MapTargetRequest?>? targetRequests;
  final StopKind Function(Stop stop)? kindOf;

  /// Operador de cada parada, per al botó "Informar l'operador".
  final TransportOperator? Function(Stop stop)? operatorOf;
  final void Function(Stop)? onStopTap;
  final ValueChanged<LineRoute>? onLineRouteLoaded;
  final VoidCallback? onClearRoute;
  final Future<bool> Function(LineArrival arrival)? onArrivalTap;
  final void Function(Stop)? onSetOrigin;
  final void Function(Stop)? onSetDestination;

  @override
  State<PrintStops> createState() => _PrintStopsState();
}

class _PrintStopsState extends State<PrintStops> with TickerProviderStateMixin {
  late final StopsApiService _stopsApiService =
      widget.stopsApiService ?? StopsApiService();

  Stop? _loadingStop;
  int _stopRequest = 0;
  PersistentBottomSheetController? _lineSheet;

  @override
  void initState() {
    super.initState();
    widget.targetRequests?.addListener(_onTargetRequest);
    if (widget.targetRequests?.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onTargetRequest();
      });
    }
  }

  @override
  void didUpdateWidget(PrintStops oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.targetRequests != widget.targetRequests) {
      oldWidget.targetRequests?.removeListener(_onTargetRequest);
      widget.targetRequests?.addListener(_onTargetRequest);
    }
  }

  static const Duration _sheetAnimation = Duration(milliseconds: 450);
  final Set<Ticker> _frameTickers = {};

  void _tickDuringSheetAnimation(VoidCallback onFrame) {
    late final Ticker ticker;
    ticker = createTicker((elapsed) {
      onFrame();
      if (elapsed >= _sheetAnimation) {
        _frameTickers.remove(ticker);
        ticker.dispose();
      }
    });
    _frameTickers.add(ticker);
    ticker.start();
  }

  @override
  void dispose() {
    for (final ticker in _frameTickers) {
      ticker.dispose();
    }
    _frameTickers.clear();
    widget.targetRequests?.removeListener(_onTargetRequest);
    if (widget.stopsApiService == null) _stopsApiService.dispose();
    super.dispose();
  }

  void _closeSheets() {
    _stopRequest++;
    _loadingStop = null;

    final line = _lineSheet;
    if (line != null) {
      _lineSheet = null;
      line.close();
      widget.onClearRoute?.call();
    }
    Navigator.of(context).popUntil((route) => route is! ModalBottomSheetRoute);
  }

  void _onTargetRequest() {
    final request = widget.targetRequests?.value;
    if (request == null || !mounted) return;

    _closeSheets();
    switch (request) {
      case OpenStopRequest(:final stop, :final showIncidents):
        unawaited(
          _showStopDetails(context, stop, showIncidents: showIncidents),
        );
      case OpenLineRequest(:final line, :final showIncidents):
        _showFavouriteLine(line, showIncidents: showIncidents);
      case ShowPointRequest() || OpenRouteRequest():
        break;
    }
  }

  void _showFavouriteLine(FavouriteLine line, {bool showIncidents = false}) {
    final operatorName = line.operatorName?.trim();
    final stop = Stop(
      id: '',
      name: operatorName == null || operatorName.isEmpty
          ? line.name
          : operatorName,
      latitude: 0,
      longitude: 0,
      transportType: line.transportType,
      operatorName: line.operatorName,
      lines: [line.name],
      routeIds: {line.name: line.routeId},
      agencyId: line.agencyId,
    );
    _showLineDetailModal(
      context,
      stop,
      line.name,
      lineColor: Color(line.colorValue),
      fromStop: false,
      showIncidents: showIncidents,
    );
  }

  Color _getLineColor(String line) {
    switch (line.toUpperCase()) {
      case 'R1':
        return const Color(0xFF4EA2DC);
      case 'R2':
      case 'R2 NORD':
      case 'R2 SUD':
        return const Color(0xFF007A33);
      case 'R3':
        return const Color(0xFFE30613);
      case 'R4':
        return const Color(0xFFF39200);
      case 'L1':
        return const Color(0xFFE02B28);
      case 'L3':
        return const Color(0xFF32AC44);
      case 'L5':
        return const Color(0xFF00A3E0);
      case 'T4':
      case 'T5':
      case 'T6':
        return const Color(0xFF00A88F);
      case 'H12':
      case 'V15':
      case '59':
        return const Color(0xFF005CA9);
      default:
        return const Color(0xFF2B3A67);
    }
  }

  Future<List<LineArrival>> _loadLineArrivals(
    Stop stop,
    String lineName,
  ) async {
    // Rodalies té diversos routeId per a la mateixa línia: es demanen tots,
    // perquè sense filtre el límit de sortides deixaria fora les línies amb
    // pocs trens.
    final ids = stop.routeIdsOfLine(lineName);
    final results = await Future.wait([
      for (final id in ids.isEmpty ? const <String?>[null] : ids)
        _stopsApiService.fetchArrivalsForStop(stop, routeId: id),
    ]);
    final arrivals =
        results
            .expand((group) => group)
            .where(
              (arrival) => arrival.line.toUpperCase() == lineName.toUpperCase(),
            )
            .toList()
          ..sort(LineArrival.compareByTime);
    return arrivals.take(5).toList();
  }

  /// L'estació sencera d'una parada: la del mapa, si hi és, o la de l'API.
  Future<Stop> _stationOf(Stop stop) async {
    for (final station in widget.stops) {
      if (station.agencyId == stop.agencyId &&
          station.allIds.contains(stop.id)) {
        return station;
      }
    }
    return await _stopsApiService.fetchStation(stop);
  }

  Future<void> _showStopDetails(
    BuildContext context,
    Stop stop, {
    bool showIncidents = false,
  }) async {
    final loading = _loadingStop;
    if (loading != null &&
        loading.id == stop.id &&
        loading.agencyId == stop.agencyId) {
      return;
    }

    final request = ++_stopRequest;
    _loadingStop = stop;

    var stopToShow = stop;
    final agencyId = stop.agencyId;

    try {
      if (agencyId != null && agencyId.isNotEmpty) {
        try {
          stopToShow = await _stopsApiService.fetchStopWithDetails(
            await _stationOf(stop),
          );
        } on Object catch (error) {
          debugPrint(
            'No s’ha pogut carregar el detall de ${stop.name}: $error',
          );

          if (!context.mounted || !mounted || request != _stopRequest) return;

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tr('No s’han pogut actualitzar les dades de la parada.'),
              ),
            ),
          );
        }
      }

      if (!context.mounted || !mounted || request != _stopRequest) return;

      _showStopDetailsModal(context, stopToShow, showIncidents: showIncidents);
    } finally {
      if (request == _stopRequest) _loadingStop = null;
    }
  }

  void _showLineDetailModal(
    BuildContext context,
    Stop stop,
    String lineName, {
    Color? lineColor,
    bool fromStop = true,
    bool showIncidents = false,
  }) {
    lineColor ??= stop.colorOfLine(lineName) ?? _getLineColor(lineName);
    final color = lineColor;
    final transportType = stop.transportType?.toLowerCase() ?? '';
    final isBus = transportType == 'bus';

    final lineArrivals = (fromStop ? stop.arrivals : const <LineArrival>[])
        .where(
          (arrival) => arrival.line.toUpperCase() == lineName.toUpperCase(),
        )
        .take(5)
        .toList();

    final linePunctuality = stop.linePunctualityList.firstWhere(
      (punctuality) => punctuality.line.toUpperCase() == lineName.toUpperCase(),
      orElse: () => LinePunctuality(line: lineName, days: []),
    );

    var backToStop = false;
    final sheetSize = DraggableScrollableController();

    final inset = widget.sheetInset;
    final contentKey = GlobalKey();
    SheetHeightReporter? reportHeight;
    var measureQueued = false;
    void measure() {
      if (inset == null || measureQueued) return;
      measureQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        measureQueued = false;
        final height = inset.measure(contentKey);
        if (height != null) reportHeight?.call(height);
      });
    }

    sheetSize.addListener(measure);
    late final PersistentBottomSheetController sheet;
    sheet = Scaffold.of(context).showBottomSheet(
      backgroundColor: Colors.transparent,
      elevation: 0,
      (sheetContext) {
        return DraggableScrollableSheet(
          controller: sheetSize,
          initialChildSize: 0.45,
          minChildSize: LineDetailSheetContent.minSheetSize,
          maxChildSize: 0.90,
          expand: false,
          builder: (context, scrollController) {
            final content = Container(
              key: contentKey,
              decoration: BoxDecoration(
                color: AppTheme.surfaceOf(context),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: LineDetailSheetContent(
                scrollController: scrollController,
                stop: stop,
                lineName: lineName,
                lineColor: color,
                isBus: isBus,
                lineArrivals: lineArrivals,
                hasStop: fromStop,
                showIncidents: showIncidents,
                loadArrivals: fromStop
                    ? () => _loadLineArrivals(stop, lineName)
                    : null,
                stopsApiService: _stopsApiService,
                transportOperator: widget.operatorOf?.call(stop),
                onDirectionLoaded: (direction, path) {
                  if (!identical(_lineSheet, sheet)) return;
                  var mode = 'SUBWAY';
                  if (isBus) {
                    mode = 'BUS';
                  } else if (transportType == 'train') {
                    mode = 'RAIL';
                  } else if (transportType == 'tram') {
                    mode = 'TRAM';
                  }
                  widget.onLineRouteLoaded?.call(
                    LineRoute(
                      lineName: lineName,
                      routeId: stop.routeIds[lineName],
                      routeIds: stop.routeIdsOfLine(lineName).toSet(),
                      mode: mode,
                      color: color,
                      path: path,
                      stops: direction.stopPoints,
                    ),
                  );
                },
                linePunctuality: linePunctuality,
                initialDirections: stop.lineDirections[lineName] ?? [],
                onArrivalTap: _arrivalTapHandler(sheet.close),
                onBackPressed: () {
                  backToStop = fromStop;
                  sheet.close();
                },
                onClose: sheet.close,
                sheetController: sheetSize,
              ),
            );
            if (inset == null) return content;
            return MapSheetTracker(
              inset: inset,
              builder: (_, report) {
                reportHeight = report;
                return content;
              },
            );
          },
        );
      },
    );

    _lineSheet = sheet;
    if (inset != null) {
      measure();
      _tickDuringSheetAnimation(measure);
    }
    unawaited(
      sheet.closed.then((_) {
        sheetSize
          ..removeListener(measure)
          ..dispose();
        if (inset != null && mounted) _tickDuringSheetAnimation(measure);
        if (!identical(_lineSheet, sheet)) return;
        _lineSheet = null;
        widget.onClearRoute?.call();
        if (backToStop && mounted && context.mounted) {
          unawaited(_showStopDetails(context, stop));
        }
      }),
    );
  }

  Future<void> Function(LineArrival arrival)? _arrivalTapHandler(
    VoidCallback closeSheet,
  ) {
    final onArrivalTap = widget.onArrivalTap;
    if (onArrivalTap == null) return null;

    return (arrival) async {
      final shown = await onArrivalTap(arrival);
      if (shown) closeSheet();
    };
  }

  void _showStopDetailsModal(
    BuildContext context,
    Stop stop, {
    bool showIncidents = false,
  }) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        barrierColor: Colors.transparent,
        backgroundColor: AppTheme.surfaceOf(context),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (modalContext) {
          return StopModalContent(
            initialStop: stop,
            showIncidents: showIncidents,
            stopsApiService: _stopsApiService,
            getLineColor: _getLineColor,
            transportOperator: widget.operatorOf?.call(stop),
            onArrivalTap: _arrivalTapHandler(() => Navigator.pop(modalContext)),
            onSelectLine: (line) => _showLineDetailModal(context, stop, line),
            onSetOrigin: widget.onSetOrigin == null
                ? null
                : () => widget.onSetOrigin!(stop),
            onSetDestination: widget.onSetDestination == null
                ? null
                : () => widget.onSetDestination!(stop),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final zoom = MapCamera.of(context).zoom;
    final kindOf = widget.kindOf;

    final seen = <String>{};
    final buses = <Marker>[];
    final stations = <Marker>[];

    for (final stop in widget.stops) {
      final kind = kindOf?.call(stop) ?? StopKind.other;
      if (zoom < kind.minZoom) continue;

      final key =
          '${kind.name}|${stop.latitude.toStringAsFixed(5)}'
          '|${stop.longitude.toStringAsFixed(5)}';
      if (!seen.add(key)) continue;

      final size = stopMarkerSize(kind, zoom);
      final hitSize = size < 32 ? 32.0 : size;

      final marker = Marker(
        key: ValueKey('stop-${stop.agencyId}-${stop.id}'),
        point: LatLng(stop.latitude, stop.longitude),
        width: hitSize,
        height: hitSize,
        child: Semantics(
          button: true,
          label: '${kind.label}: ${stop.name}',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              widget.onStopTap?.call(stop);
              unawaited(_showStopDetails(context, stop));
            },
            child: Center(
              child: StopMarkerIcon(kind: kind, size: size),
            ),
          ),
        ),
      );

      (kind.isStation ? stations : buses).add(marker);
    }

    // Les icones es queden dretes encara que es giri el mapa.
    return MarkerLayer(rotate: true, markers: [...buses, ...stations]);
  }
}

double stopMarkerSize(StopKind kind, double zoom) {
  const fullSizeZoom = 17.5;
  final from = kind.minZoom;
  final t = ((zoom - from) / (fullSizeZoom - from)).clamp(0.0, 1.0);
  final (min, max) = kind.isStation ? (18.0, 38.0) : (16.0, 30.0);
  return min + (max - min) * t;
}

class StopMarkerIcon extends StatelessWidget {
  const StopMarkerIcon({required this.kind, required this.size, super.key});

  final StopKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: kind.color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: size < 22 ? 1.5 : 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 3,
            offset: const Offset(0, 1.5),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Icon(kind.icon, color: Colors.white, size: size * 0.6),
    );
  }
}

Widget _buildIncidentTile(
  BuildContext context,
  IncidentReport incident, {
  required String place,
  TransportOperator? transportOperator,
}) {
  final id = incident.id;
  // Només es poden denunciar les incidències d'altres usuaris (US #276).
  final reportable =
      id != null &&
      id.isNotEmpty &&
      incident.source == IncidentSource.community &&
      !incident.isMine;
  if (!reportable) {
    return _incidentCard(context, incident, place, transportOperator, null);
  }
  final moderation = ModerationStore.instance;
  return ListenableBuilder(
    listenable: moderation,
    builder: (context, _) {
      if (moderation.isHidden(ReportTargetType.incident, id)) {
        return Align(
          alignment: Alignment.centerLeft,
          child: ReportedContentPlaceholder(
            onShow: () => moderation.reveal(ReportTargetType.incident, id),
          ),
        );
      }
      return _incidentCard(context, incident, place, transportOperator, id);
    },
  );
}

/// [place]: la parada o la línia afectada, per quan es comparteix.
/// [reportId]: si no és null, la targeta du el menú per denunciar-la.
Widget _incidentCard(
  BuildContext context,
  IncidentReport incident,
  String place,
  TransportOperator? transportOperator,
  String? reportId,
) {
  final color = incident.source.color;
  final accent = AppTheme.readableOf(context, color);
  final until = _incidentUntilText(incident);
  return Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: color.withValues(alpha: 0.35)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(incident.type.icon, size: 18, color: accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                incident.type.label,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: AppTheme.navyOf(context, const Color(0xFF1E244B)),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                incident.source.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: accent,
                ),
              ),
            ),
            if (incident.id?.isNotEmpty ?? false)
              SizedBox(
                width: 36,
                height: 28,
                child: Builder(
                  builder: (context) => IconButton(
                    padding: EdgeInsets.zero,
                    iconSize: 18,
                    tooltip: tr('Comparteix la incidència'),
                    onPressed: () => unawaited(
                      LinkSharer.instance.shareIncident(
                        context,
                        incident,
                        place: place,
                      ),
                    ),
                    icon: const Icon(Icons.share_rounded),
                  ),
                ),
              ),
            if (reportId != null)
              _IncidentMenu(
                onReport: () => unawaited(
                  startContentReport(
                    context,
                    type: ReportTargetType.incident,
                    targetId: reportId,
                    preview: incident.description?.trim().isNotEmpty ?? false
                        ? incident.description!.trim()
                        : incident.type.label,
                  ),
                ),
              ),
          ],
        ),
        if (incident.description != null &&
            incident.description!.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            incident.description!.trim(),
            style: const TextStyle(fontSize: 13),
          ),
        ],
        if (until != null) ...[
          const SizedBox(height: 4),
          Text(
            until,
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondaryOf(context),
            ),
          ),
        ],
        if (incident.canBeRated ||
            incident.isMine ||
            transportOperator != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: IncidentVoteButtons(incident: incident)),
              if (transportOperator != null)
                ReportToOperatorButton(
                  transportOperator: transportOperator,
                  compact: true,
                ),
            ],
          ),
        ],
      ],
    ),
  );
}

/// Menú ⋮ d'una incidència d'un altre usuari.
class _IncidentMenu extends StatelessWidget {
  const _IncidentMenu({required this.onReport});

  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 28,
      child: PopupMenuButton<void>(
        key: const Key('incident-menu'),
        padding: EdgeInsets.zero,
        iconSize: 20,
        tooltip: tr('Més opcions'),
        icon: const Icon(Icons.more_vert_rounded),
        itemBuilder: (context) => [
          PopupMenuItem<void>(
            key: const Key('incident-menu-report'),
            onTap: onReport,
            child: Row(
              children: [
                Icon(
                  Icons.flag_outlined,
                  size: 20,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: 12),
                Text(tr('Denunciar')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Fins quan dura una incidència, si se sap.
String? _incidentUntilText(IncidentReport incident) {
  final endsAt = incident.endsAt;
  if (endsAt != null) {
    final time =
        '${endsAt.hour.toString().padLeft(2, '0')}:'
        '${endsAt.minute.toString().padLeft(2, '0')}';
    return tr('Fins a les {0}', [time]);
  }
  if (incident.source == IncidentSource.official) {
    return tr('Fins a nou avís');
  }
  return null;
}

/// Missatge quan no s'han pogut carregar les incidències.
String _incidentsErrorText(Object error) => error is IncidentsException
    ? tr('No s’han pogut carregar les incidències: {0}', [error.message])
    : tr('No s’han pogut carregar les incidències.');

/// Abans de publicar una incidència cal haver iniciat sessió (el backend
/// en guarda l'autor). Retorna si es pot continuar.
Future<bool> _ensureSignedInToReport(
  BuildContext context, {
  String? signInTitle,
}) async {
  final session = SessionService.instance;
  if (!session.isSignedIn) {
    final wentToSignIn = await askToSignIn(
      context,
      title: signInTitle ?? tr('Inicia sessió per informar d’una incidència'),
    );
    if (!wentToSignIn || !session.isSignedIn) return false;
  }
  // Amb el compte bloquejat no es pot publicar (US #276).
  if (ModerationStore.instance.isBlocked) {
    if (context.mounted) await showBlockedDialog(context);
    return false;
  }
  return true;
}

@visibleForTesting
class StopModalContent extends StatefulWidget {
  const StopModalContent({
    required this.initialStop,
    required this.stopsApiService,
    required this.getLineColor,
    required this.onSelectLine,
    this.onArrivalTap,
    this.onSetOrigin,
    this.onSetDestination,
    this.transportOperator,
    this.showIncidents = false,
  });

  final Stop initialStop;

  /// Baixa fins a les incidències quan s'han carregat.
  final bool showIncidents;
  final StopsApiService stopsApiService;
  final Color Function(String) getLineColor;
  final void Function(String line) onSelectLine;
  final Future<void> Function(LineArrival arrival)? onArrivalTap;
  final VoidCallback? onSetOrigin;
  final VoidCallback? onSetDestination;

  /// Operador de la parada; sense, no es mostra "Informar l'operador".
  final TransportOperator? transportOperator;

  @override
  State<StopModalContent> createState() => StopModalContentState();
}

class StopModalContentState extends State<StopModalContent> {
  static const Duration _refreshInterval = Duration(seconds: 30);

  late Stop _stop;
  Timer? _refreshTimer;
  bool _isRefreshing = false;
  bool _refreshFailed = false;
  List<IncidentReport> _incidents = const [];
  bool _isLoadingIncidents = false;
  String? _incidentsError;
  final GlobalKey _incidentsKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _stop = widget.initialStop;
    unawaited(FavouriteStationsStore.instance.load());
    unawaited(
      _loadStopIncidents().then((_) {
        if (widget.showIncidents) _scrollToIncidents();
      }),
    );

    _refreshTimer = Timer.periodic(
      _refreshInterval,
      (_) => unawaited(_refreshArrivals()),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _scrollToIncidents() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _incidentsKey.currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 300),
      );
    });
  }

  Future<void> _loadStopIncidents() async {
    if (_stop.id.isEmpty) return;
    if (mounted) {
      setState(() {
        _isLoadingIncidents = true;
        _incidentsError = null;
      });
    }
    try {
      final items = await _fetchIncidents(_stop.allIds);
      if (mounted) {
        setState(() {
          _incidents = items;
          _isLoadingIncidents = false;
        });
      }
    } on Object catch (error) {
      debugPrint('Error carregant incidències de parada: $error');
      if (mounted) {
        setState(() {
          _isLoadingIncidents = false;
          _incidentsError = _incidentsErrorText(error);
        });
      }
    }
  }

  /// Les incidències de tots els andens, de més nova a més antiga.
  Future<List<IncidentReport>> _fetchIncidents(List<String> stopIds) async {
    final platforms = await Future.wait([
      for (final id in stopIds) IncidentsService.instance.getStopIncidents(id),
    ]);
    if (platforms.length == 1) return platforms.single;

    final seen = <String>{};
    return [
      for (final incidents in platforms)
        for (final incident in incidents)
          if (incident.id == null || seen.add(incident.id!)) incident,
    ]..sort((a, b) {
      final first = a.startsAt;
      final second = b.startsAt;
      if (first == null || second == null) {
        return (first == null ? 1 : 0) - (second == null ? 1 : 0);
      }
      return second.compareTo(first);
    });
  }

  Future<void> _openReportStopIncident() async {
    if (!await _ensureSignedInToReport(context) || !mounted) return;
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return ReportIncidentSheet(
          targetKind: IncidentTargetKind.stop,
          stopId: _stop.id,
          targetLabel: _stop.name,
          onSubmit: (report) async {
            await IncidentsService.instance.reportIncident(report);
          },
        );
      },
    );

    if (created == true && mounted) {
      await _loadStopIncidents();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Incidència registrada correctament.'))),
      );
    }
  }

  /// Reporta l'hora real d'arribada d'un vehicle a la parada (US #37).
  Future<void> _openReportArrival() async {
    final signedIn = await _ensureSignedInToReport(
      context,
      signInTitle: tr('Inicia sessió per reportar una arribada'),
    );
    if (!signedIn || !mounted) return;
    await showArrivalReportSheet(context, stop: _stop, lineColorOf: _colorOf);
  }

  final GlobalKey<ScaffoldMessengerState> _messengerKey = GlobalKey();

  static const Key reportArrivalKey = Key('stop_report_arrival');

  static const Key reportOccupancyKey = Key('stop_report_occupancy');

  /// Sortides de les quals es pot informar de l'ocupació (les properes).
  List<LineArrival> get _reportableDepartures =>
      reportableDepartures(_stop.arrivals).take(6).toList();

  /// Informa de l'ocupació d'una de les properes sortides (US #41).
  /// [messengerContext] ha de ser a sota de l'Scaffold de la fitxa, perquè
  /// l'avís de confirmació s'hi vegi.
  Future<void> _reportOccupancy(BuildContext messengerContext) {
    final stop = _stop;
    final agencyId = stop.agencyId ?? '';
    return startOccupancyReport(
      messengerContext,
      subtitle: stop.name,
      departures: _reportableDepartures,
      lineColorOf: _colorOf,
      buildReport: (level, departure) => OccupancyReport(
        agencyId: agencyId,
        routeId: departure!.routeId!,
        journeyId: departure.journeyId,
        stopId: departure.stopId ?? stop.id,
        level: level,
      ),
    );
  }

  /// Desa l'estació amb l'andà principal, o treu els andens que hi hagi
  /// desats (abans es podien desar per separat).
  Future<void> _toggleFavourite(Stop stop) async {
    final outer = ScaffoldMessenger.maybeOf(context);
    final store = FavouriteStationsStore.instance;
    if (stop.platformIds.isNotEmpty) await store.load();
    final saved = stop.allIds.where(store.isFavourite).toList();

    var message = '';
    for (final id in saved.isEmpty ? [stop.id] : saved) {
      message = await store.toggle(stationId: id, name: stop.name);
    }
    (mounted ? _messengerKey.currentState : null) ?? outer
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _refreshArrivals() async {
    if (!mounted || _isRefreshing) return;

    final agencyId = _stop.agencyId;
    if (agencyId == null || agencyId.isEmpty) return;

    setState(() => _isRefreshing = true);

    try {
      final arrivals = await widget.stopsApiService.fetchArrivalsForStop(_stop);
      if (!mounted) return;
      setState(() {
        _stop = _stop.copyWith(arrivals: arrivals);
        _refreshFailed = false;
      });
    } on Object catch (error) {
      debugPrint('Error en actualitzar les sortides: $error');
      if (mounted) setState(() => _refreshFailed = true);
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  Color _colorOf(String line) =>
      _stop.colorOfLine(line) ?? widget.getLineColor(line);

  @override
  Widget build(BuildContext context) {
    final stop = _stop;
    final transportType = stop.transportType?.toLowerCase() ?? '';
    final isBike = transportType == 'bicycle';
    final isBus = transportType == 'bus';
    final displayArrivals = stop.arrivals.take(5).toList();

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.85,
      child: ScaffoldMessenger(
        key: _messengerKey,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          resizeToAvoidBottomInset: false,
          body: _buildContent(stop, isBike, isBus, displayArrivals),
        ),
      ),
    );
  }

  Widget _buildContent(
    Stop stop,
    bool isBike,
    bool isBus,
    List<LineArrival> displayArrivals,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        stop.name,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.navyOf(
                            context,
                            const Color(0xFF1E244B),
                          ),
                        ),
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_isRefreshing) ...[
                      const SizedBox(width: 8),
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ],
                  ],
                ),
              ),
              ListenableBuilder(
                listenable: FavouriteStationsStore.instance,
                builder: (context, _) {
                  final store = FavouriteStationsStore.instance;
                  final saved = stop.allIds.any(store.isFavourite);
                  return IconButton(
                    tooltip: saved
                        ? tr('Treu de les desades')
                        : tr('Desa la parada'),
                    icon: Icon(
                      saved ? Icons.bookmark : Icons.bookmark_border,
                      color: AppTheme.navyOf(context, const Color(0xFF2B3A67)),
                      size: 28,
                    ),
                    onPressed: stop.allIds.any(store.isPending)
                        ? null
                        : () => unawaited(_toggleFavourite(stop)),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              [stop.operatorName, stop.zone]
                  .whereType<String>()
                  .where((value) => value.isNotEmpty)
                  .join(' · '),
              style: TextStyle(
                color: AppTheme.greyTextOf(context),
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (!isBike)
            Center(
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: stop.lines.map((line) {
                  final lineColor = _colorOf(line);

                  return GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                      widget.onSelectLine(line);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: lineColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            line,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.chevron_right,
                            color: Colors.white,
                            size: 16,
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          const SizedBox(height: 16),
          StationQuickActions(
            onSetOrigin: () {
              Navigator.pop(context);
              widget.onSetOrigin?.call();
            },
            onSetDestination: () {
              Navigator.pop(context);
              widget.onSetDestination?.call();
            },
            onShare: LinkSharer.linkToStop(stop) == null
                ? null
                : (buttonContext) => unawaited(
                    LinkSharer.instance.shareStop(buttonContext, stop),
                  ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isBike) ...[
                    Text(
                      tr('Estat de la parada ({0})', [stop.operatorName]),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.navyOf(
                          context,
                          const Color(0xFF1E244B),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.pick(
                                context,
                                Colors.green.shade50,
                                Colors.green.withValues(alpha: 0.18),
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.directions_bike,
                                  color: AppTheme.successOf(
                                    context,
                                    Colors.green,
                                  ),
                                  size: 28,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${stop.availableBikes ?? '—'}',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.successOf(
                                      context,
                                      Colors.green,
                                    ),
                                  ),
                                ),
                                Text(
                                  tr('Bicis disponibles'),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.pick(
                                context,
                                Colors.blue.shade50,
                                Colors.blue.withValues(alpha: 0.18),
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.local_parking,
                                  color: AppTheme.infoOf(context, Colors.blue),
                                  size: 28,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${stop.availableDocks ?? '—'}',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.infoOf(
                                      context,
                                      Colors.blue,
                                    ),
                                  ),
                                ),
                                Text(
                                  tr('Ancoratges lliures'),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tr('Pròximes arribades (fins a {0})', [
                              displayArrivals.length,
                            ]),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.navyOf(
                                context,
                                const Color(0xFF1E244B),
                              ),
                            ),
                          ),
                        ),
                        // Informar de l'ocupació (US #41).
                        Builder(
                          builder: (messengerContext) => TextButton.icon(
                            key: reportOccupancyKey,
                            onPressed:
                                (stop.agencyId?.isNotEmpty ?? false) &&
                                    _reportableDepartures.isNotEmpty
                                ? () => unawaited(
                                    _reportOccupancy(messengerContext),
                                  )
                                : null,
                            icon: const Icon(Icons.groups_outlined, size: 18),
                            label: Text(tr('Ocupació')),
                            style: TextButton.styleFrom(
                              foregroundColor: AppTheme.primaryOf(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_refreshFailed) ...[
                      const SizedBox(height: 4),
                      Text(
                        tr(
                          'No s’han pogut actualitzar les sortides. Es '
                          'mostren les últimes conegudes.',
                        ),
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (displayArrivals.isNotEmpty) const DepartureLegendGate(),
                    if (displayArrivals.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Center(
                          child: Text(
                            tr('No hi ha pròximes arribades disponibles.'),
                            style: const TextStyle(color: Colors.grey),
                          ),
                        ),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: displayArrivals.length,
                        separatorBuilder: (_, _) => const Divider(height: 24),
                        itemBuilder: (context, index) {
                          final arrival = displayArrivals[index];
                          final lineColor = _colorOf(arrival.line);

                          return ArrivalVehicleTap(
                            arrival: arrival,
                            onTap: widget.onArrivalTap,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: lineColor,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    arrival.line,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        arrival.destination,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.navyOf(
                                            context,
                                            const Color(0xFF1E244B),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      DepartureTimeInfo(
                                        arrival: arrival,
                                        showPlatform: !isBus,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                  ],
                  const SizedBox(height: 24),
                  Row(
                    key: _incidentsKey,
                    children: [
                      Expanded(
                        child: Text(
                          tr('Incidències de la parada'),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.navyOf(
                              context,
                              const Color(0xFF1E244B),
                            ),
                          ),
                        ),
                      ),
                      if (widget.transportOperator != null)
                        ReportToOperatorButton(
                          transportOperator: widget.transportOperator!,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_isLoadingIncidents)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_incidentsError != null)
                    Text(
                      _incidentsError!,
                      style: const TextStyle(color: Colors.grey, fontSize: 13),
                    )
                  else if (_incidents.isEmpty)
                    Text(
                      tr('No hi ha incidències actives en aquesta parada.'),
                      style: const TextStyle(color: Colors.grey, fontSize: 13),
                    )
                  else
                    Column(
                      children: _incidents
                          .map(
                            (inc) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _buildIncidentTile(
                                context,
                                inc,
                                place: stop.name,
                                transportOperator: widget.transportOperator,
                              ),
                            ),
                          )
                          .toList(),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: () => unawaited(_openReportStopIncident()),
                    icon: const Icon(Icons.warning_amber_rounded),
                    label: Text(
                      tr('Informar incidència'),
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.orange.shade800,
                      side: BorderSide(color: Colors.orange.shade800),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 50,
                  child: ElevatedButton(
                    key: reportArrivalKey,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2B3A67),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                    onPressed: () => unawaited(_openReportArrival()),
                    child: Text(
                      tr('Reportar arribada'),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class LineDetailSheetContent extends StatefulWidget {
  const LineDetailSheetContent({
    required this.scrollController,
    required this.stop,
    required this.lineName,
    required this.lineColor,
    required this.isBus,
    required this.lineArrivals,
    required this.linePunctuality,
    required this.initialDirections,
    required this.onBackPressed,
    required this.stopsApiService,
    super.key,
    this.loadArrivals,
    this.hasStop = true,
    this.showIncidents = false,
    this.onDirectionLoaded,
    this.onArrivalTap,
    this.onClose,
    this.sheetController,
    this.transportOperator,
  });

  static const double minSheetSize = 0.20;

  final ScrollController scrollController;
  final Stop stop;
  final String lineName;
  final Color lineColor;
  final bool isBus;
  final List<LineArrival> lineArrivals;
  final Future<List<LineArrival>> Function()? loadArrivals;
  final bool hasStop;

  /// Comença per la pestanya d'incidències.
  final bool showIncidents;
  final LinePunctuality linePunctuality;
  final List<LineDirection> initialDirections;
  final VoidCallback onBackPressed;
  final StopsApiService stopsApiService;
  final void Function(LineDirection direction, List<LatLng> path)?
  onDirectionLoaded;
  final Future<void> Function(LineArrival arrival)? onArrivalTap;
  final VoidCallback? onClose;
  final DraggableScrollableController? sheetController;

  /// Operador de la línia; sense, no es mostra "Informar l'operador".
  final TransportOperator? transportOperator;

  @override
  State<LineDetailSheetContent> createState() => _LineDetailSheetContentState();
}

class _LineDetailSheetContentState extends State<LineDetailSheetContent>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _selectedDirectionIndex = 0;
  Timer? _refreshTimer;
  late List<LineArrival> _arrivals = widget.lineArrivals;
  bool _isRefreshing = false;

  late List<LineDirection> _directions = widget.initialDirections;
  bool _isLoadingLineDetails = false;
  String? _lineDetailsError;

  /// Traçats de la línia, un per sentit. Null mentre no s'han rebut.
  List<LinePath>? _linePaths;
  bool _isLoadingLinePaths = false;

  List<IncidentReport> _lineIncidents = const [];
  bool _isLoadingIncidents = false;
  String? _lineIncidentsError;

  static const int _punctualityTab = 2;
  int _currentTab = 0;
  late List<PunctualityDay> _punctuality = widget.linePunctuality.days;
  bool _isLoadingPunctuality = false;
  bool _punctualityLoaded = false;
  bool _punctualityFailed = false;

  String? get _routeId => widget.stop.routeIds[widget.lineName];

  @override
  void initState() {
    super.initState();
    _currentTab = widget.showIncidents ? 3 : 0;
    _tabController =
        TabController(length: 4, vsync: this, initialIndex: _currentTab)
          ..addListener(() {
            // En tocar una pestanya avisa dos cops: en començar i en acabar.
            if (_tabController.index == _currentTab) return;
            _currentTab = _tabController.index;
            if (_currentTab == _punctualityTab) unawaited(_loadPunctuality());
          });

    unawaited(FavouriteLinesStore.instance.load());
    unawaited(_refreshArrivals());
    unawaited(_loadLineDetailsAndPath());
    unawaited(_loadLineIncidents());

    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_refreshArrivals()),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  /// Puntualitat de la línia. Es demana en obrir la pestanya; si falla, es
  /// torna a provar en tornar-hi.
  Future<void> _loadPunctuality() async {
    final agencyId = widget.stop.agencyId;
    final routeId = _routeId;
    if (_isLoadingPunctuality ||
        _punctualityLoaded ||
        agencyId == null ||
        agencyId.isEmpty ||
        routeId == null ||
        routeId.isEmpty) {
      return;
    }
    setState(() {
      _isLoadingPunctuality = true;
      _punctualityFailed = false;
    });
    try {
      final days = await widget.stopsApiService.fetchLinePunctuality(
        agencyId,
        routeId,
      );
      if (!mounted) return;
      setState(() {
        _punctuality = days;
        _punctualityLoaded = true;
        _isLoadingPunctuality = false;
      });
    } on Object catch (error) {
      debugPrint('Error carregant la puntualitat de la línia: $error');
      if (!mounted) return;
      setState(() {
        _isLoadingPunctuality = false;
        _punctualityFailed = true;
      });
    }
  }

  Future<void> _loadLineIncidents() async {
    final routeId = _routeId;
    if (routeId == null || routeId.isEmpty) return;
    if (mounted) {
      setState(() {
        _isLoadingIncidents = true;
        _lineIncidentsError = null;
      });
    }
    try {
      final items = await IncidentsService.instance.getLineIncidents(routeId);
      if (mounted) {
        setState(() {
          _lineIncidents = items;
          _isLoadingIncidents = false;
        });
      }
    } on Object catch (error) {
      debugPrint('Error carregant incidències de línia: $error');
      if (mounted) {
        setState(() {
          _isLoadingIncidents = false;
          _lineIncidentsError = _incidentsErrorText(error);
        });
      }
    }
  }

  Future<void> _openReportLineIncident() async {
    if (!await _ensureSignedInToReport(context) || !mounted) return;
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return ReportIncidentSheet(
          targetKind: IncidentTargetKind.line,
          routeId: _routeId,
          targetLabel: widget.lineName,
          onSubmit: (report) async {
            await IncidentsService.instance.reportIncident(report);
          },
        );
      },
    );

    if (created == true && mounted) {
      await _loadLineIncidents();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Incidència registrada correctament.'))),
      );
    }
  }

  Future<void> _refreshArrivals() async {
    final load = widget.loadArrivals;
    if (load == null || _isRefreshing) return;

    _isRefreshing = true;
    try {
      final arrivals = await load();
      if (mounted) setState(() => _arrivals = arrivals);
    } on Object catch (error) {
      debugPrint('Error en actualitzar les sortides de la línia: $error');
    } finally {
      _isRefreshing = false;
    }
  }

  Future<void> _loadLineDetailsAndPath() async {
    final agencyId = widget.stop.agencyId;
    final routeId = _routeId;

    if (agencyId == null ||
        agencyId.isEmpty ||
        routeId == null ||
        routeId.isEmpty) {
      return;
    }

    setState(() {
      _isLoadingLineDetails = true;
      _lineDetailsError = null;
    });
    unawaited(_loadLinePaths(agencyId, routeId));

    try {
      final details = await widget.stopsApiService.fetchLineDetails(
        agencyId,
        routeId,
      );

      if (!mounted) return;

      final rawDirections = details['directions'] as List? ?? [];
      final parsedDirections = rawDirections
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (item) => LineDirection.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList();

      setState(() {
        _directions = parsedDirections;
        _selectedDirectionIndex = 0;
        _isLoadingLineDetails = false;
      });

      _drawSelectedDirection();
    } on Object catch (error) {
      debugPrint('Error carregant el recorregut de la línia: $error');
      if (mounted) {
        setState(() {
          _isLoadingLineDetails = false;
          _lineDetailsError = tr(
            'No s’ha pogut carregar el recorregut de la línia.',
          );
        });
      }
    }
  }

  /// Demana els traçats de tots els sentits un sol cop. Va a part dels
  /// detalls perquè la fitxa no els hagi d'esperar; si fallen, el mapa es
  /// queda amb les parades unides.
  Future<void> _loadLinePaths(String agencyId, String routeId) async {
    if (_linePaths != null || _isLoadingLinePaths) return;

    _isLoadingLinePaths = true;
    try {
      final paths = await widget.stopsApiService.fetchLinePaths(
        agencyId,
        routeId,
      );
      if (!mounted) return;
      _linePaths = paths;
      if (paths.isNotEmpty) _drawSelectedDirection();
    } on Object catch (error) {
      debugPrint('Error carregant el traçat de la línia: $error');
    } finally {
      _isLoadingLinePaths = false;
    }
  }

  /// Dibuixa el sentit triat amb el seu traçat. Si no n'hi ha (o encara no ha
  /// arribat), uneix les parades en ordre.
  void _drawSelectedDirection() {
    if (_directions.isEmpty) return;

    final index = _selectedDirectionIndex.clamp(0, _directions.length - 1);
    final direction = _directions[index];
    final path =
        LinePath.ofDirection(
          index,
          directions: _directions,
          paths: _linePaths ?? const [],
        ) ??
        direction.stopPoints;
    if (path.isNotEmpty) widget.onDirectionLoaded?.call(direction, path);
  }

  void _onSelectDirection(int index) {
    if (index == _selectedDirectionIndex ||
        index < 0 ||
        index >= _directions.length) {
      return;
    }

    setState(() {
      _selectedDirectionIndex = index;
    });

    _drawSelectedDirection();
  }

  FavouriteLine? get _favouriteLine {
    final agencyId = widget.stop.agencyId;
    final routeId = _routeId;
    if (agencyId == null ||
        agencyId.isEmpty ||
        routeId == null ||
        routeId.isEmpty) {
      return null;
    }
    return FavouriteLine(
      agencyId: agencyId,
      routeId: routeId,
      name: widget.lineName,
      colorValue: widget.lineColor.toARGB32(),
      transportType: widget.stop.transportType,
      operatorName: widget.stop.operatorName,
    );
  }

  Future<void> _toggleFavourite(FavouriteLine line) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final message = await FavouriteLinesStore.instance.toggle(line);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _favouriteButton(FavouriteLine line) {
    return ListenableBuilder(
      listenable: FavouriteLinesStore.instance,
      builder: (context, _) {
        final store = FavouriteLinesStore.instance;
        final saved = store.isFavourite(line.agencyId, line.routeId);
        return IconButton(
          tooltip: saved ? tr('Treu de les desades') : tr('Desa la línia'),
          icon: Icon(
            saved ? Icons.bookmark : Icons.bookmark_border,
            color: AppTheme.navyOf(context, const Color(0xFF2B3A67)),
            size: 28,
          ),
          onPressed: store.isPending(line.agencyId, line.routeId)
              ? null
              : () => unawaited(_toggleFavourite(line)),
        );
      },
    );
  }

  double _sheetOvershoot = 0;

  void _dragSheet(DragUpdateDetails details) {
    final controller = widget.sheetController;
    if (controller == null || !controller.isAttached) return;

    final height = MediaQuery.sizeOf(context).height;
    final target = controller.size - details.delta.dy / height;
    const min = LineDetailSheetContent.minSheetSize;
    if (target < min) {
      _sheetOvershoot += details.delta.dy;
      controller.jumpTo(min);
    } else {
      _sheetOvershoot = 0;
      controller.jumpTo(target.clamp(min, 0.90));
    }
  }

  void _endSheetDrag(DragEndDetails details) {
    final controller = widget.sheetController;
    final velocity = details.velocity.pixelsPerSecond.dy;
    final atMin =
        controller != null &&
        controller.isAttached &&
        controller.size <= LineDetailSheetContent.minSheetSize + 0.02;
    if (atMin && (_sheetOvershoot > 40 || velocity > 900)) {
      widget.onClose?.call();
    }
    _sheetOvershoot = 0;
  }

  @override
  Widget build(BuildContext context) {
    final activeDirection = _directions.isNotEmpty
        ? _directions[_selectedDirectionIndex.clamp(0, _directions.length - 1)]
        : null;
    final favouriteLine = _favouriteLine;

    return Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: _dragSheet,
          onVerticalDragEnd: _endSheetDrag,
          child: Column(
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // La insígnia va centrada; si no hi cap, s'aparta o s'encongeix.
              // Així el botó de tancar no surt mai de la pantalla.
              SizedBox(
                height: kMinInteractiveDimension,
                child: NavigationToolbar(
                  middleSpacing: 4,
                  leading: IconButton(
                    icon: const Icon(Icons.arrow_back_ios, size: 20),
                    onPressed: widget.onBackPressed,
                  ),
                  middle: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: widget.lineColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        widget.lineName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(
                          Icons.warning_amber_rounded,
                          color: Colors.orange.shade800,
                        ),
                        tooltip: tr('Informar incidència'),
                        onPressed: () => unawaited(_openReportLineIncident()),
                      ),
                      if (_routeId case final routeId? when routeId.isNotEmpty)
                        ChatButton(
                          onPressed: () => unawaited(
                            openLineChat(
                              context,
                              ChatLine(
                                routeId: routeId,
                                name: widget.lineName,
                                color: widget.lineColor,
                              ),
                            ),
                          ),
                        ),
                      if (favouriteLine != null)
                        _favouriteButton(favouriteLine),
                      if (widget.onClose != null)
                        IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: tr('Tancar'),
                          onPressed: widget.onClose,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.stop.name,
                style: TextStyle(
                  color: AppTheme.greyTextOf(context),
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
        TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: AppTheme.navyOf(context, const Color(0xFF1E244B)),
          unselectedLabelColor: Colors.grey,
          indicatorColor: widget.lineColor,
          indicatorWeight: 3,
          tabs: [
            Tab(text: tr('Arribades')),
            Tab(text: tr('Parades')),
            Tab(text: tr('Puntualitat')),
            Tab(text: tr('Incidències')),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildArrivalsList(),
              _buildStopsRoute(activeDirection),
              _buildPunctualityChart(),
              _buildLineIncidentsTab(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLineIncidentsTab() {
    if (_isLoadingIncidents) {
      return const Center(child: CircularProgressIndicator());
    }

    return ListView(
      controller: widget.scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      children: [
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => unawaited(_openReportLineIncident()),
            icon: const Icon(Icons.warning_amber_rounded),
            label: Text(tr('Informar incidència de la línia')),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.orange.shade800,
              side: BorderSide(color: Colors.orange.shade800),
            ),
          ),
        ),
        if (widget.transportOperator != null)
          Align(
            alignment: Alignment.centerLeft,
            child: ReportToOperatorButton(
              transportOperator: widget.transportOperator!,
            ),
          ),
        const SizedBox(height: 14),
        if (_lineIncidentsError != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text(
                _lineIncidentsError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
            ),
          )
        else if (_lineIncidents.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text(
                tr('No hi ha incidències actives en aquesta línia.'),
                style: const TextStyle(color: Colors.grey),
              ),
            ),
          )
        else
          ..._lineIncidents.map(
            (inc) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildIncidentTile(
                context,
                inc,
                place: tr('Línia {0}', [widget.lineName]),
                transportOperator: widget.transportOperator,
              ),
            ),
          ),
      ],
    );
  }

  Widget _noStopNote(String what) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Text(
        tr('Obre la línia des d’una parada per veure’n {0}.', [what]),
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.grey),
      ),
    ),
  );

  Widget _buildArrivalsList() {
    if (!widget.hasStop && _arrivals.isEmpty) {
      return _noStopNote(tr('les arribades'));
    }
    if (_arrivals.isEmpty) {
      return Center(
        child: Text(
          tr('No hi ha pròximes arribades programades.'),
          style: const TextStyle(color: Colors.grey),
        ),
      );
    }

    return ListView.separated(
      controller: widget.scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      itemCount: _arrivals.length,
      separatorBuilder: (_, _) => const Divider(height: 20),
      itemBuilder: (context, index) {
        final arrival = _arrivals[index];

        return ArrivalVehicleTap(
          arrival: arrival,
          onTap: widget.onArrivalTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      arrival.destination,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.navyOf(
                          context,
                          const Color(0xFF1E244B),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: departureCountdownColor(
                        arrival,
                        context,
                      ).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      departureCountdownText(arrival),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: departureCountdownColor(arrival, context),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              DepartureTimeInfo(
                arrival: arrival,
                showCountdown: false,
                showPlatform: !widget.isBus,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStopsRoute(LineDirection? direction) {
    if (_isLoadingLineDetails) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_lineDetailsError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _lineDetailsError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _loadLineDetailsAndPath,
                child: Text(tr('Torna-ho a provar')),
              ),
            ],
          ),
        ),
      );
    }

    if (direction == null || direction.stops.isEmpty) {
      return Center(
        child: Text(
          tr('No hi ha informació de recorregut disponible.'),
          style: const TextStyle(color: Colors.grey),
        ),
      );
    }

    return Column(
      children: [
        if (_directions.length > 1)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(_directions.length, (index) {
                  final dir = _directions[index];
                  final isSelected = index == _selectedDirectionIndex;

                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        tr('Sentit {0}', [dir.destinationName]),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isSelected
                              ? Colors.white
                              : AppTheme.navyOf(
                                  context,
                                  const Color(0xFF1E244B),
                                ),
                        ),
                      ),
                      selected: isSelected,
                      selectedColor: widget.lineColor,
                      backgroundColor: AppTheme.pick(
                        context,
                        Colors.grey.shade100,
                        AppTheme.darkSurfaceVariant,
                      ),
                      onSelected: (_) => _onSelectDirection(index),
                    ),
                  );
                }),
              ),
            ),
          ),
        Expanded(
          child: ListView.builder(
            controller: widget.scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            itemCount: direction.stops.length,
            itemBuilder: (context, index) {
              final stopName = direction.stops[index];
              final isCurrent =
                  stopName.toLowerCase() == widget.stop.name.toLowerCase();

              return Row(
                children: [
                  Column(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? widget.lineColor
                              : Colors.grey[400],
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                      if (index < direction.stops.length - 1)
                        Container(
                          width: 2,
                          height: 30,
                          color: widget.lineColor.withValues(alpha: 0.4),
                        ),
                    ],
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      stopName,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: isCurrent
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: isCurrent
                            ? AppTheme.navyOf(context, const Color(0xFF1E244B))
                            : AppTheme.pick(
                                context,
                                Colors.grey.shade700,
                                AppTheme.darkTextSecondary,
                              ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPunctualityChart() {
    final days = _punctuality;

    if (_isLoadingPunctuality) {
      return const Center(child: CircularProgressIndicator());
    }
    if (days.isEmpty) {
      return Center(
        child: Text(
          _punctualityFailed
              ? tr('No s’ha pogut carregar la puntualitat.')
              : tr('Encara no hi ha prou dades de puntualitat'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.grey),
        ),
      );
    }

    return ListView(
      controller: widget.scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final day in days) Flexible(child: PunctualityBar(day: day)),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          tr(
            'Percentatge de sortides puntuals de la línia: de 2 min abans a '
            '5 min tard.',
          ),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppTheme.textMutedOf(context)),
        ),
      ],
    );
  }
}

/// Barra vertical amb el percentatge de sortides puntuals d'un dia.
class PunctualityBar extends StatelessWidget {
  const PunctualityBar({required this.day, super.key});

  static const double height = 84;
  static const double width = 30;
  static const Key fillKey = Key('punctuality_bar_fill');

  final PunctualityDay day;

  @override
  Widget build(BuildContext context) {
    final percentage = day.onTimePercentage;
    Widget label(String text, {required bool bold}) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          color: bold
              ? AppTheme.textPrimaryOf(context)
              : AppTheme.textSecondaryOf(context),
        ),
      ),
    );

    return Semantics(
      container: true,
      label: '${day.dayName}: ${tr('{0}% puntual', [percentage.round()])}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            label('${percentage.round()}%', bold: true),
            const SizedBox(height: 4),
            Container(
              width: width,
              height: height,
              alignment: Alignment.bottomCenter,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AppTheme.borderOf(context),
                borderRadius: BorderRadius.circular(8),
              ),
              child: FractionallySizedBox(
                key: fillKey,
                heightFactor: percentage / 100,
                widthFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: percentage >= 80 ? Colors.green : Colors.orange,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            label(day.shortLabel, bold: false),
          ],
        ),
      ),
    );
  }
}

class ArrivalVehicleTap extends StatelessWidget {
  const ArrivalVehicleTap({
    required this.arrival,
    required this.child,
    super.key,
    this.onTap,
  });

  final LineArrival arrival;
  final Widget child;
  final Future<void> Function(LineArrival arrival)? onTap;

  @override
  Widget build(BuildContext context) {
    final onTap = this.onTap;
    if (onTap == null || arrival.journeyId == null) return child;

    return Semantics(
      button: true,
      label: tr('Veure el vehicle en directe'),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => unawaited(onTap(arrival)),
        child: child,
      ),
    );
  }
}
