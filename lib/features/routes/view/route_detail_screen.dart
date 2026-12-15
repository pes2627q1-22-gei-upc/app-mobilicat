import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/active_route/widgets/active_route_controls.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:app_mobilicat/features/home/model/map_fit.dart';
import 'package:app_mobilicat/features/home/model/route_leg.dart';
import 'package:app_mobilicat/features/home/widgets/base_map_layer.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/home/widgets/itinerary_layer.dart';
import 'package:app_mobilicat/features/home/widgets/route_options_sheet.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/incidents/services/incidents_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/route_reminder.dart';
import 'package:app_mobilicat/features/routes/model/user_incidents.dart';
import 'package:app_mobilicat/features/routes/services/favourite_routes_api_service.dart';
import 'package:app_mobilicat/features/routes/services/route_reminders_service.dart';
import 'package:app_mobilicat/features/routes/services/saved_itineraries_store.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:app_mobilicat/features/routes/view/schedule_trip_actions.dart';
import 'package:app_mobilicat/features/routes/widgets/arrival_estimate_indicator.dart';
import 'package:app_mobilicat/features/routes/widgets/itinerary_timeline.dart';
import 'package:app_mobilicat/features/routes/widgets/multimodal_widgets.dart';
import 'package:app_mobilicat/features/routes/widgets/route_congestion_notice.dart';
import 'package:app_mobilicat/features/routes/widgets/route_reliability_indicator.dart';
import 'package:app_mobilicat/features/routes/widgets/save_route_sheet.dart';
import 'package:app_mobilicat/features/routes/widgets/swap_ends_button.dart';
import 'package:app_mobilicat/features/routes/widgets/user_incidents_notice.dart';
import 'package:app_mobilicat/features/share/services/link_sharer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Detall d'un itinerari pas a pas (#150 / #151): mapa amb el recorregut a
/// dalt i, a sota, la capçalera i la llista de trams. Tocar un tram de la
/// llista el ressalta i hi apropa el mapa.
class RouteDetailScreen extends StatefulWidget {
  const RouteDetailScreen({
    required this.itinerary,
    super.key,
    this.onSave,
    this.favouriteRoutesService,
    this.showMapTiles = true,
    this.userIncidents,
    this.isShared = false,
    this.scheduledTrips,
    this.onSwap,
    this.savedRoute,
    this.onSearchNow,
    this.savedItineraries = const SavedItinerariesStore(),
  });

  final Itinerary itinerary;

  /// La ruta desada d'on ve l'itinerari, si s'ha obert des de Rutes.
  final FavouriteRoute? savedRoute;

  /// Busca les opcions d'ara entre els mateixos llocs. Només amb una ruta
  /// desada.
  final VoidCallback? onSearchNow;

  final SavedItinerariesStore savedItineraries;

  /// Trajectes programats (#273). Per als tests; per defecte, els de l'app.
  final ScheduledTripsService? scheduledTrips;

  /// Busca el trajecte al revés. Sense, el botó no surt.
  final VoidCallback? onSwap;

  /// Ve d'un enllaç compartit (#292): es diu de quin dia és.
  final bool isShared;

  /// Substitueix el desat de la ruta (per als tests). Si és null, s'obre el
  /// full «Desa la ruta» i es crida el backend.
  /// Avisos dels usuaris on buscar els que afecten la ruta. Per defecte, els
  /// d'[IncidentsService].
  final List<IncidentReport>? userIncidents;

  /// Desar la ruta (#187). Si és null, es mostra que arribarà aviat.
  final VoidCallback? onSave;

  /// Servei per desar la ruta (#187); per defecte, el del backend.
  final FavouriteRoutesApiService? favouriteRoutesService;

  /// Les teselles del mapa es poden amagar als tests (no hi ha xarxa).
  final bool showMapTiles;

  @override
  State<RouteDetailScreen> createState() => _RouteDetailScreenState();
}

class _RouteDetailScreenState extends State<RouteDetailScreen> {
  final MapController _mapController = MapController();

  /// Tram ressaltat al mapa, o null per veure tot el recorregut.
  int? _selectedLeg;

  static const _mapPadding = EdgeInsets.fromLTRB(48, 96, 48, 56);

  /// Part de la pantalla que ocupa el mapa. Arrossegar la barra del panell
  /// la canvia: cap amunt, més llista; cap avall, més mapa.
  double _mapFraction = 0.40;
  static const double _minMapFraction = 0.15;
  static const double _maxMapFraction = 0.75;

  void _dragPanel(DragUpdateDetails details) {
    final height = MediaQuery.sizeOf(context).height;
    setState(() {
      _mapFraction = (_mapFraction + details.delta.dy / height).clamp(
        _minMapFraction,
        _maxMapFraction,
      );
    });
  }

  Itinerary get _itinerary => widget.itinerary;

  /// Avisos d'usuaris (no oficials) a prop de la ruta.
  late final List<IncidentReport> _userIncidents = userIncidentsOn(
    _itinerary,
    widget.userIncidents ?? IncidentsService.instance.knownIncidents,
  );

  ScaffoldMessengerState? _messenger;
  bool _showedUserIncidentsToast = false;

  @override
  void initState() {
    super.initState();
    if (_userIncidents.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _showUserIncidentsToast(),
      );
    }
    if (_savedRoute == null &&
        widget.onSave == null &&
        SessionService.instance.isSignedIn) {
      unawaited(_checkAlreadySaved());
    }
  }

  /// Si l'usuari ja té desada aquesta ruta, el botó ho indica des del
  /// principi.
  Future<void> _checkAlreadySaved() async {
    try {
      final saved = await _service.fetchAll();
      if (!mounted || _savedRoute != null) return;
      for (final route in saved) {
        if (isSameRoute(route, _itinerary)) {
          setState(() => _savedRoute = route);
          return;
        }
      }
    } on FavouriteRoutesException catch (error) {
      debugPrint('No s’han pogut consultar les rutes desades: $error');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
  }

  @override
  void dispose() {
    _ownedService?.dispose();
    // L'avís és d'aquesta ruta: no ha de quedar a la pantalla anterior.
    final messenger = _messenger;
    if (_showedUserIncidentsToast && messenger != null && messenger.mounted) {
      messenger.hideCurrentSnackBar();
    }
    _mapController.dispose();
    super.dispose();
  }

  /// Avís petit en obrir la ruta si altres usuaris hi han reportat alguna
  /// cosa. Més discret que les incidències oficials.
  void _showUserIncidentsToast() {
    if (!mounted) return;
    _showedUserIncidentsToast = true;
    _messenger?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        content: Row(
          children: [
            const Icon(Icons.groups_rounded, size: 18, color: Colors.white70),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tr('{0} a la ruta (no oficial)', [
                  userIncidentsLabel(_userIncidents.length),
                ]),
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: tr('Veure'),
          onPressed: () {
            if (mounted) {
              unawaited(showUserIncidentsPopup(context, _userIncidents));
            }
          },
        ),
      ),
    );
  }

  void _selectLeg(int index) {
    final selected = _selectedLeg == index ? null : index;
    setState(() => _selectedLeg = selected);

    final leg = selected == null ? null : _itinerary.legs[selected];
    final points = leg == null
        ? _itinerary.allPoints
        : (leg.points.isEmpty ? [leg.from.point, leg.to.point] : leg.points);

    try {
      _mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: points,
          padding: mapFitPadding(
            _mapPadding,
            _mapController.camera.nonRotatedSize,
          ),
          maxZoom: 17,
        ),
      );
    } on Exception catch (error) {
      debugPrint('No s’ha pogut centrar el mapa al tram: $error');
    }
  }

  /// Ruta desada, un cop el backend ha confirmat el desat.
  late FavouriteRoute? _savedRoute = widget.savedRoute;

  FavouriteRoutesApiService? _ownedService;

  FavouriteRoutesApiService get _service =>
      widget.favouriteRoutesService ??
      (_ownedService ??= FavouriteRoutesApiService());

  Future<void> _save() async {
    final onSave = widget.onSave;
    if (onSave != null) {
      onSave();
      return;
    }

    final messenger = ScaffoldMessenger.of(context);

    if (_savedRoute != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(tr('Aquesta ruta ja està desada.'))),
        );
      return;
    }

    if (!SessionService.instance.isSignedIn) {
      await _askToSignIn(tr('Inicia sessió per desar rutes'));
      return;
    }

    // Sense ids del planificador no es pot enviar al backend: es desa al
    // dispositiu.
    final payload = _itinerary.toFavouritePayload();
    var savedLocally = false;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SaveRouteSheet(
        itinerary: _itinerary,
        onSave: (request) async {
          FavouriteRoute route;
          try {
            if (payload == null) {
              throw const FavouriteRoutesException(
                FavouriteRoutesErrorKind.unknownTripOrStop,
              );
            }
            route = await _service.create(
              name: request.name,
              itinerary: payload,
              weekdays: request.weekdays,
              targetTime: request.targetTime,
              timePreference: request.timePreference,
            );
          } on FavouriteRoutesException catch (error) {
            // Sense sessió cal tornar a entrar: ho mostra el full.
            if (error.kind == FavouriteRoutesErrorKind.sessionExpired) {
              rethrow;
            }
            // El backend no l'ha acceptat: la guardem al dispositiu perquè
            // aparegui igualment a Rutes mentre l'app és oberta.
            route = FavouriteRoute.local(
              itinerary: _itinerary,
              name: request.name,
              weekdays: [
                for (final day in Weekday.values)
                  if (request.weekdays.contains(day)) day,
              ],
              targetTime: request.targetTime,
              timePreference: request.timePreference,
            );
            FavouriteRoutesApiService.saveLocally(route);
            savedLocally = true;
          }
          // Perquè des de Rutes es pugui tornar a obrir aquest itinerari.
          await widget.savedItineraries.save(route, _itinerary);
          final reminderMinutes = request.reminderMinutes;
          if (reminderMinutes != null) {
            await RouteRemindersService.instance.setReminder(
              RouteReminder.forRoute(
                routeId: route.favouriteRouteId,
                routeName: request.name,
                weekdays: request.weekdays,
                targetTime: request.targetTime,
                timePreference: request.timePreference,
                tripDuration: _itinerary.endTime.difference(
                  _itinerary.startTime,
                ),
                minutesBefore: reminderMinutes,
              ),
            );
          }
          if (mounted) setState(() => _savedRoute = route);
        },
      ),
    );

    if (saved == true) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            savedLocally
                ? tr('Ruta desada en aquest dispositiu. La trobaràs a Rutes.')
                : tr('Ruta desada. La trobaràs a Rutes.'),
          ),
        ),
      );
    }
  }

  Future<void> _askToSignIn(String title) async {
    final wantsSignIn = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancel·la')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Inicia sessió')),
          ),
        ],
      ),
    );

    if (wantsSignIn == true && mounted) {
      await Navigator.push<bool>(
        context,
        MaterialPageRoute<bool>(builder: (context) => const LoginScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final mapHeight = MediaQuery.of(context).size.height * _mapFraction;

    return Scaffold(
      backgroundColor: AppTheme.surfaceOf(context),
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: mapHeight,
            child: _buildMap(),
          ),
          Positioned(
            top: mapHeight - 28,
            left: 0,
            right: 0,
            bottom: 0,
            child: _buildPanel(),
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 12,
            left: 16,
            child: Material(
              color: AppTheme.surfaceOf(context),
              shape: const CircleBorder(),
              elevation: 3,
              child: IconButton(
                tooltip: tr('Tornar'),
                onPressed: () => Navigator.maybePop(context),
                icon: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 20,
                  color: AppTheme.primaryOf(context),
                ),
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 12,
            right: 16,
            child: Material(
              color: AppTheme.surfaceOf(context),
              shape: const CircleBorder(),
              elevation: 3,
              child: Builder(
                builder: (context) => IconButton(
                  tooltip: tr('Comparteix la ruta'),
                  onPressed: () => unawaited(
                    LinkSharer.instance.shareItinerary(context, _itinerary),
                  ),
                  icon: Icon(
                    Icons.share_rounded,
                    size: 20,
                    color: AppTheme.primaryOf(context),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMap() {
    final legs = _itinerary.legs;

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCameraFit: CameraFit.coordinates(
          coordinates: _itinerary.allPoints,
          padding: _mapPadding,
          maxZoom: 17,
        ),
      ),
      children: [
        if (widget.showMapTiles) const BaseMapLayer(),
        // Un ItineraryLayer per tram, cadascun amb el color de la seva línia.
        for (var i = 0; i < legs.length; i++)
          ItineraryLayer(
            legs: [
              RouteLeg(
                mode: switch (legs[i].mode) {
                  LegMode.walk => ItineraryLayer.walkMode,
                  LegMode.bike || LegMode.bikeShare => ItineraryLayer.bikeMode,
                  _ => 'TRANSIT',
                },
                points: legs[i].points.isEmpty
                    ? [legs[i].from.point, legs[i].to.point]
                    : legs[i].points,
              ),
            ],
            lineColor: _selectedLeg == null || _selectedLeg == i
                ? legs[i].color
                : legs[i].color.withValues(alpha: 0.3),
          ),
        MarkerLayer(rotate: true, markers: _buildMarkers()),
      ],
    );
  }

  List<Marker> _buildMarkers() {
    final markers = <Marker>[];

    // Pujades i baixades de cada línia.
    for (final leg in _itinerary.transitLegs) {
      for (final place in [leg.from, leg.to]) {
        markers.add(
          Marker(
            point: place.point,
            width: 16,
            height: 16,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: leg.color, width: 3.5),
              ),
            ),
          ),
        );
      }
    }

    // On s'agafa i es deixa la bici (US #21, #116).
    for (final leg in _itinerary.legs.where((leg) => leg.mode.isCycling)) {
      markers.add(
        Marker(
          point: leg.from.point,
          width: 28,
          height: 28,
          child: BikeStopMarker(mode: leg.mode),
        ),
      );
      if (leg.mode == LegMode.bikeShare) {
        markers.add(
          Marker(
            point: leg.to.point,
            width: 28,
            height: 28,
            child: const BikeStopMarker(mode: LegMode.bikeShare, dropOff: true),
          ),
        );
      }
    }

    markers
      ..add(
        Marker(
          point: _itinerary.origin.point,
          width: 22,
          height: 22,
          child: Container(
            decoration: BoxDecoration(
              color: AppTheme.primaryDark,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3.5),
              boxShadow: AppTheme.softShadow,
            ),
          ),
        ),
      )
      ..add(
        Marker(
          point: _itinerary.destination.point,
          width: 40,
          height: 40,
          alignment: Alignment.topCenter,
          child: Icon(
            Icons.location_on_rounded,
            color: AppTheme.primaryOf(context),
            size: 40,
          ),
        ),
      );

    return markers;
  }

  Widget _buildPanel() {
    final itinerary = _itinerary;
    final alerts = itinerary.alerts;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(20),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          24 + MediaQuery.of(context).padding.bottom,
        ),
        children: [
          // La barra (amb una zona de toc més gran) mou el panell.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: _dragPanel,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: Container(
                  width: 50,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: const Color(0xFF8E95A5),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _Header(
            itinerary: itinerary,
            onSave: _save,
            onSchedule: () => unawaited(
              scheduleTrip(
                context,
                ScheduleTripDraft.fromItinerary(_itinerary),
                service: widget.scheduledTrips,
              ),
            ),
            isSaved: _savedRoute != null,
            onSwap: widget.onSwap,
          ),
          if (widget.isShared) ...[
            const SizedBox(height: 10),
            _SharedNotice(itinerary: itinerary),
          ],
          if (widget.savedRoute != null) ...[
            const SizedBox(height: 10),
            _SavedNotice(onSearchNow: widget.onSearchNow),
          ],
          const SizedBox(height: 14),
          ActiveRouteControls(
            itinerary: itinerary,
            askToSignIn: () =>
                _askToSignIn(tr('Inicia sessió per iniciar el trajecte')),
            onOpen: (alternative) => Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (_) => RouteDetailScreen(itinerary: alternative),
              ),
            ),
          ),
          _LegSummary(itinerary: itinerary),
          if (itinerary.arrivalEstimate case final estimate?) ...[
            const SizedBox(height: 14),
            ArrivalEstimateCard(estimate: estimate),
          ],
          if (itinerary.reliability case final reliability?) ...[
            const SizedBox(height: 14),
            ReliabilityCard(reliability: reliability),
          ],
          if (itinerary.congestionLevel case final level?
              when level.isCrowded) ...[
            const SizedBox(height: 14),
            CongestionNotice(level: level, stops: itinerary.crowdedStops),
          ],
          if (alerts.isNotEmpty) ...[
            const SizedBox(height: 14),
            _AlertsBanner(count: alerts.length),
          ],
          if (_userIncidents.isNotEmpty) ...[
            const SizedBox(height: 10),
            UserIncidentsChip(incidents: _userIncidents),
          ],
          const SizedBox(height: 12),
          Text(
            tr('Toca un tram per veure’l al mapa.'),
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textMutedOf(context),
            ),
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          const SizedBox(height: 8),
          ItineraryTimeline(
            itinerary: itinerary,
            selectedLeg: _selectedLeg,
            onLegTap: _selectLeg,
          ),
        ],
      ),
    );
  }
}

/// Les hores d'una ruta desada són les de quan es va desar.
class _SavedNotice extends StatelessWidget {
  const _SavedNotice({required this.onSearchNow});

  final VoidCallback? onSearchNow;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('Itinerari desat: les hores poden haver canviat.'),
          style: TextStyle(fontSize: 13, color: AppTheme.textMutedOf(context)),
        ),
        if (onSearchNow != null)
          TextButton.icon(
            onPressed: onSearchNow,
            icon: const Icon(Icons.search_rounded, size: 18),
            label: Text(tr('Cerca les opcions d’ara')),
          ),
      ],
    );
  }
}

/// Dia d'un itinerari compartit i si ja ha passat: pot arribar tard.
class _SharedNotice extends StatelessWidget {
  const _SharedNotice({required this.itinerary});

  final Itinerary itinerary;

  @override
  Widget build(BuildContext context) {
    final start = itinerary.startTime.toLocal();
    final day =
        '${start.day.toString().padLeft(2, '0')}/'
        '${start.month.toString().padLeft(2, '0')}/${start.year}';
    final isOver = itinerary.endTime.isBefore(DateTime.now());
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.share_rounded,
          size: 16,
          color: AppTheme.textMutedOf(context),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            isOver
                ? tr(
                    'Itinerari compartit del {0}. Ja ha passat: torna enrere '
                    'per veure les opcions d’ara.',
                    [day],
                  )
                : tr('Itinerari compartit per al {0}.', [day]),
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.textMutedOf(context),
            ),
          ),
        ),
      ],
    );
  }
}

/// Hora de sortida i d'arribada, durada, transbords i botó per desar.
class _Header extends StatelessWidget {
  const _Header({
    required this.itinerary,
    required this.onSave,
    required this.onSchedule,
    required this.isSaved,
    this.onSwap,
  });

  final Itinerary itinerary;
  final VoidCallback onSave;
  final VoidCallback onSchedule;
  final bool isSaved;
  final VoidCallback? onSwap;

  @override
  Widget build(BuildContext context) {
    final transfers = itinerary.transfers;
    final transfersText = switch (transfers) {
      0 => tr('Sense transbords'),
      1 => tr('1 transbord'),
      _ => tr('{0} transbords', [transfers]),
    };
    final walk = itinerary.walkDistanceMeters;

    final details = [
      RouteOptionsSheet.formatDuration(itinerary.duration),
      transfersText,
      if (walk > 0) tr('{0} a peu', [RouteOptionsSheet.formatDistance(walk)]),
    ].join(' · ');

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${formatDepartureTime(itinerary.startTime)} – '
                '${formatDepartureTime(itinerary.endTime)}',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textPrimaryOf(context),
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                details,
                style: TextStyle(
                  fontSize: 14,
                  color: AppTheme.textSecondaryOf(context),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      '${itinerary.origin.name} → '
                      '${itinerary.destination.name}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.textSecondaryOf(context),
                      ),
                    ),
                  ),
                  if (onSwap != null) SwapEndsButton(onPressed: onSwap),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 48,
          height: 48,
          child: IconButton.outlined(
            tooltip: tr('Programa aquest trajecte'),
            onPressed: onSchedule,
            style: IconButton.styleFrom(
              side: BorderSide(color: AppTheme.primaryOf(context), width: 2),
            ),
            icon: Icon(
              Icons.edit_calendar_outlined,
              color: AppTheme.primaryOf(context),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 48,
          height: 48,
          child: IconButton.outlined(
            tooltip: isSaved ? tr('Ruta desada') : tr('Desar ruta'),
            onPressed: onSave,
            style: IconButton.styleFrom(
              side: BorderSide(color: AppTheme.primaryOf(context), width: 2),
            ),
            icon: Icon(
              isSaved ? Icons.bookmark : Icons.bookmark_add_outlined,
              color: AppTheme.primaryOf(context),
            ),
          ),
        ),
      ],
    );
  }
}

/// Resum dels trams en una línia: 🚶 › L3 › 🚶 › L5 › 🚶.
class _LegSummary extends StatelessWidget {
  const _LegSummary({required this.itinerary});

  final Itinerary itinerary;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    final legs = itinerary.legs;

    for (var i = 0; i < legs.length; i++) {
      final leg = legs[i];
      if (i > 0) {
        children.add(
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: AppTheme.textMutedOf(context),
          ),
        );
      }
      final line = leg.line;
      children.add(
        line == null
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    leg.mode.icon,
                    size: 18,
                    color: AppTheme.textSecondaryOf(context),
                  ),
                  Text(
                    '${(leg.duration.inSeconds / 60).ceil()}',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondaryOf(context),
                    ),
                  ),
                ],
              )
            : LineBadge(line: line, mode: leg.mode),
      );
    }

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 2,
      runSpacing: 6,
      children: children,
    );
  }
}

/// Avís a la capçalera quan algun tram té incidències.
class _AlertsBanner extends StatelessWidget {
  const _AlertsBanner({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: incidentBackgroundOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: incidentBorderOf(context)),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: incidentColorOf(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              count == 1
                  ? tr('1 incidència en aquesta ruta')
                  : tr('{0} incidències en aquesta ruta', [count]),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: incidentColorOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
