import 'dart:async';
import 'dart:math' as math;

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/widgets/swipeable_card.dart';
import 'package:app_mobilicat/features/home/model/bike_station_model.dart';
import 'package:app_mobilicat/features/home/model/departure_advice.dart';
import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:app_mobilicat/features/home/model/line_route.dart';
import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/model/mobility_recommendation.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/model/planner_route_request.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/model/vehicle_model.dart';
import 'package:app_mobilicat/features/home/services/departure_alert_actions.dart';
import 'package:app_mobilicat/features/home/services/frequent_places_service.dart';
import 'package:app_mobilicat/features/home/view/frequent_places_screen.dart';
import 'package:app_mobilicat/features/home/viewmodel/departure_advice_controller.dart';
import 'package:app_mobilicat/features/home/viewmodel/map_viewmodel.dart';
import 'package:app_mobilicat/features/home/viewmodel/recommendations_controller.dart';
import 'package:app_mobilicat/features/home/viewmodel/route_planner_viewmodel.dart';
import 'package:app_mobilicat/features/home/viewmodel/vehicles_viewmodel.dart';
import 'package:app_mobilicat/features/home/widgets/base_map_layer.dart';
import 'package:app_mobilicat/features/home/widgets/bike_station_sheet.dart';
import 'package:app_mobilicat/features/home/widgets/departure_advice_card.dart';
import 'package:app_mobilicat/features/home/widgets/departure_alert_sheet.dart';
import 'package:app_mobilicat/features/home/widgets/favourite_chips_widget.dart';
import 'package:app_mobilicat/features/home/widgets/geolocation_button.dart';
import 'package:app_mobilicat/features/home/widgets/itinerary_layer.dart';
import 'package:app_mobilicat/features/home/widgets/line_stops_layer.dart';
import 'package:app_mobilicat/features/home/widgets/map_legend_button.dart';
import 'package:app_mobilicat/features/home/widgets/map_pick_overlay.dart';
import 'package:app_mobilicat/features/home/widgets/map_sheet_inset.dart';
import 'package:app_mobilicat/features/home/widgets/mobilicat_watermark_widget.dart';
import 'package:app_mobilicat/features/home/widgets/planner_markers_layer.dart';
import 'package:app_mobilicat/features/home/widgets/recommendation_card.dart';
import 'package:app_mobilicat/features/home/widgets/route_options_sheet.dart';
import 'package:app_mobilicat/features/home/widgets/route_planner_panel.dart';
import 'package:app_mobilicat/features/home/widgets/route_preferences_sheet.dart';
import 'package:app_mobilicat/features/home/widgets/search_bar_widget.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:app_mobilicat/features/home/widgets/vehicle_details_card.dart';
import 'package:app_mobilicat/features/home/widgets/vehicles_layer.dart';
import 'package:app_mobilicat/features/home/widgets/vehicles_toggle_button.dart';
import 'package:app_mobilicat/features/home/widgets/zoom_controls_widget.dart';
import 'package:app_mobilicat/features/occupancy/model/occupancy.dart';
import 'package:app_mobilicat/features/occupancy/viewmodel/occupancy_store.dart';
import 'package:app_mobilicat/features/occupancy/widgets/occupancy_report_sheet.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/services/route_reminders_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:app_mobilicat/features/routes/view/route_results_screen.dart';
import 'package:app_mobilicat/features/routes/view/schedule_trip_actions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Pantalla principal amb mapa, rutes, parades, cerca i geolocalització.
class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    this.routeRequests,
    this.targetRequests,
    this.visible = true,
    this.recommendations,
    this.scheduledTrips,
  });

  /// El mapa és la pestanya que es veu. Les recomanacions només es
  /// refresquen mentre ho és.
  final bool visible;

  /// Recomanacions de la pantalla; per defecte, les de l'app. Si es dona, el
  /// propietari és qui l'ha passat (no es fa `dispose` aquí).
  final RecommendationsController? recommendations;

  /// Trajectes programats on es desa una recomanació; per defecte, els de
  /// l'app.
  final ScheduledTripsService? scheduledTrips;

  /// Peticions d'obrir el planificador amb una ruta ja triada (p. ex. des de
  /// les rutes desades). Cada valor nou obre el planificador.
  final ValueListenable<PlannerRouteRequest?>? routeRequests;

  /// Peticions de portar el mapa a una parada o una línia (p. ex. des dels
  /// desats). El mapa s'hi centra i la fitxa l'obre [PrintStops].
  final ValueListenable<MapTargetRequest?>? targetRequests;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  late final MapViewModel _viewModel;
  late final RoutePlannerViewModel _planner;
  late final VehiclesViewModel _vehicles;
  late final DepartureAdviceController _departure;
  late final RecommendationsController _recommendations;
  final DepartureAlertActions _alertActions = DepartureAlertActions();

  /// Distància dels controls de la dreta (logo, zoom, ubicació, vehicles i
  /// incidències) a la barra de navegació. Es posen tots respecte d'aquesta.
  static const double _controlsBottom = 16;

  /// Alçada de la cerca i els filtres de dalt (sense la barra d'estat): cerca
  /// (54) + espai (10) + filtres (38) + marge superior (10). El botó de
  /// geolocalització s'amaga abans d'arribar-hi.
  static const double _searchAreaHeight = 112;

  /// Alçada de les fitxes arrossegables que hi ha sobre el mapa.
  final MapSheetInset _sheetInset = MapSheetInset();
  List<FrequentPlace> _frequentPlaces = [];
  bool _pickingFrequentPlace = false;

  /// Formulari del lloc freqüent a mitges mentre es tria el punt al mapa.
  FrequentPlaceDraft? _frequentDraft;

  /// L'usuari ha tancat la targeta "Surt en X min".
  bool _departureDismissed = false;

  /// El mapa ja es pot moure (després d'`onMapReady`).
  bool _mapReady = false;

  /// Punt on cal portar el mapa quan estigui a punt.
  LatLng? _pendingFocus;

  /// Estació de bicicletes de la qual cal obrir la fitxa (d'un desat).
  ShowPointRequest? _pendingBikeSheet;

  @override
  void initState() {
    super.initState();
    _viewModel = MapViewModel()..setMapVisible(visible: widget.visible);
    _planner = RoutePlannerViewModel(
      userLocation: () => _viewModel.userLocation,
      mapCenter: () => _viewModel.mapCenter,
    );
    _vehicles = VehiclesViewModel()..start();
    _departure = DepartureAdviceController();
    _recommendations = widget.recommendations ?? RecommendationsController();
    _recommendations
      ..addListener(_onRecommendationsChanged)
      ..start()
      ..setVisible(visible: widget.visible);
    WidgetsBinding.instance.addObserver(this);
    widget.routeRequests?.addListener(_openRequestedRoute);
    widget.targetRequests?.addListener(_focusRequestedTarget);
    _focusRequestedTarget();
    unawaited(_loadFrequentPlaces());
  }

  @override
  void didUpdateWidget(MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible != oldWidget.visible) {
      _recommendations.setVisible(visible: widget.visible);
      _viewModel.setMapVisible(visible: widget.visible);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _recommendations.onResume();
    // Només en primer pla es refresquen les estacions de bici.
    switch (state) {
      case AppLifecycleState.resumed:
        _viewModel.setAppForeground(foreground: true);
      case AppLifecycleState.paused ||
          AppLifecycleState.hidden ||
          AppLifecycleState.detached:
        _viewModel.setAppForeground(foreground: false);
      case AppLifecycleState.inactive:
        break;
    }
  }

  void _onRecommendationsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recommendations
      ..removeListener(_onRecommendationsChanged)
      ..setVisible(visible: false);
    if (widget.recommendations == null) _recommendations.dispose();
    widget.routeRequests?.removeListener(_openRequestedRoute);
    widget.targetRequests?.removeListener(_focusRequestedTarget);
    _departure.dispose();
    _vehicles.dispose();
    _planner.dispose();
    _viewModel.dispose();
    _sheetInset.dispose();
    super.dispose();
  }

  // ── Avís abans de sortir (US #28) ────────────────────────────────────

  /// Deixa triar l'antelació i programa l'avís (si hi ha permís).
  Future<void> _setDepartureReminder(
    DepartureAdvice advice,
    FrequentPlace destination,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String message) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

    if (!_alertActions.canSchedule(advice)) {
      say(tr('Queda massa poc per sortir per programar aquest avís.'));
      return;
    }
    final minutes = await showDepartureAlertSheet(
      context,
      _alertActions.optionsFor(advice),
    );
    if (minutes == null) return;

    final result = await _alertActions.schedule(
      advice: advice,
      destinationLabel: destination.label,
      minutes: minutes,
    );
    say(result.message);
  }

  // ── Llocs freqüents (US #26) ─────────────────────────────────────────

  Future<void> _loadFrequentPlaces() async {
    final places = await FrequentPlacesService.instance.getPlaces();
    if (!mounted) return;
    setState(() => _frequentPlaces = places);
  }

  /// Obre el gestor. Amb [draft], hi reobre el formulari a mitges (en
  /// tornar de triar el punt al mapa). El punt triat només val per a aquell
  /// formulari: el lloc següent ja no el porta.
  Future<void> _openFrequentPlacesManager({FrequentPlaceDraft? draft}) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => FrequentPlacesScreen(
          initialLocation: _viewModel.userLocation,
          mapCenter: _viewModel.mapCenter,
          onPickLocation: _startPickingFrequentPlace,
          pendingDraft: draft,
        ),
      ),
    );
    await _loadFrequentPlaces();
  }

  void _startPickingFrequentPlace(FrequentPlaceDraft draft) {
    // Tanquem el gestor perquè l’usuari pugui moure el mapa principal.
    Navigator.of(context).pop();
    setState(() {
      _frequentDraft = draft;
      _pickingFrequentPlace = true;
    });
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
  }

  /// Desa el punt del centre del mapa al formulari, en lloc de l'anterior.
  void _confirmFrequentPlacePick() {
    final draft = (_frequentDraft ?? const FrequentPlaceDraft())
        .withPickedLocation(_viewModel.mapCenter);
    _finishFrequentPlacePick();
    unawaited(_openFrequentPlacesManager(draft: draft));
  }

  /// Enrere o "Cancel·la": surt del mode de triar i torna al formulari com
  /// estava, sense cap punt nou.
  void _cancelFrequentPlacePick() {
    final draft = _frequentDraft;
    _finishFrequentPlacePick();
    unawaited(
      _openFrequentPlacesManager(
        draft: draft == null || draft.isEmpty ? null : draft,
      ),
    );
  }

  void _finishFrequentPlacePick() {
    setState(() {
      _pickingFrequentPlace = false;
      _frequentDraft = null;
    });
  }

  void _onFrequentChipTap(FrequentPlace place) {
    _openPlannerWithDestination(
      PlannerPlace(
        label: place.label,
        point: place.location,
        kind: PlaceKind.address,
        description: place.address,
      ),
    );
  }

  // ── Vehicles en temps real ───────────────────────────────────────────

  void _onMapEvent(MapEvent event) {
    _viewModel.onMapEvent(event);

    final camera = event.camera;
    _vehicles.updateViewport(camera.visibleBounds, camera.zoom);

    // Si l'usuari arrossega el mapa, deixem de seguir el vehicle.
    if (event is MapEventMoveStart &&
        event.source != MapEventSource.mapController) {
      _vehicles.stopFollowing();
    }
  }

  void _onMapReady() {
    _mapReady = true;
    final pending = _pendingFocus;
    if (pending != null) {
      _pendingFocus = null;
      _focusPoint(pending);
      _scheduleBikeSheet();
    }
    try {
      final camera = _viewModel.mapController.camera;
      _vehicles.updateViewport(camera.visibleBounds, camera.zoom);
    } on Exception catch (error) {
      debugPrint('No s’ha pogut llegir la zona visible del mapa: $error');
    }
    unawaited(_viewModel.centerOnUserAtStart());
  }

  void _selectVehicle(Vehicle vehicle) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    _vehicles.selectVehicle(vehicle);
  }

  // ── Recorregut d'una línia ───────────────────────────────────────────

  /// Dibuixa la línia consultada i en mostra només els vehicles. El mapa
  /// s'ajusta a la part que queda per sobre de la fitxa de la línia.
  void _showLine(LineRoute line) {
    final media = MediaQuery.of(context);
    _viewModel.showLine(
      line,
      padding: EdgeInsets.fromLTRB(
        40,
        media.padding.top + 90,
        40,
        media.size.height * 0.45 + 24,
      ),
    );
    _vehicles.showOnlyRoutes(line.allRouteIds);
  }

  void _clearLine() {
    _viewModel.clearRoute();
    _vehicles.showOnlyRoutes(null);
  }

  /// Mostra el vehicle en directe d'una sortida (encara que el botó de
  /// vehicles estigui desactivat). Retorna si l'operador n'envia la posició.
  Future<bool> _showArrivalVehicle(LineArrival arrival) async {
    final journeyId = arrival.journeyId;
    final vehicle = journeyId == null
        ? null
        : await _vehicles.focusJourney(journeyId);
    if (!mounted) return false;

    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    if (vehicle == null) {
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 3),
          content: Text(
            tr('Aquest vehicle no envia la seva posició en directe.'),
          ),
        ),
      );
      return false;
    }

    _viewModel.mapController.move(
      vehicle.position,
      math.max(_viewModel.currentZoom, 15),
    );
    return true;
  }

  void _toggleVehicles() {
    final wasEnabled = _vehicles.enabled;
    _vehicles.toggleEnabled();

    final String message;
    if (wasEnabled) {
      message = tr('Vehicles en temps real amagats');
    } else if (_viewModel.currentZoom <
        VehiclesViewModel.minZoomToShowVehicles) {
      message = tr('Apropa el mapa per veure els vehicles');
    } else {
      message = tr('Mostrant vehicles en temps real');
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(duration: const Duration(seconds: 2), content: Text(message)),
      );
  }

  /// Ocupació d'un vehicle: la del servidor o l'últim informe de l'usuari.
  OccupancyEstimate? _occupancyOf(Vehicle vehicle) =>
      OccupancyStore.instance.resolve(vehicle.journeyId, vehicle.occupancy);

  /// Informa de l'ocupació del vehicle seleccionat (US #41).
  Future<void> _reportVehicleOccupancy(Vehicle vehicle) {
    final line = _vehicles.lineOf(vehicle);
    final lineName = line?.shortName ?? line?.longName;
    final stopName = _vehicles.stopNameOf(vehicle);
    return startOccupancyReport(
      context,
      subtitle: [
        if (lineName != null) tr('Línia {0}', [lineName]),
        ?stopName,
      ].join(' · '),
      buildReport: (level, _) => OccupancyReport(
        agencyId: vehicle.agencyId,
        routeId: vehicle.routeId!,
        journeyId: vehicle.journeyId,
        vehicleId: vehicle.vehicleId,
        level: level,
      ),
    );
  }

  Widget _buildVehicleCard(Vehicle vehicle) {
    return VehicleDetailsCard(
      key: ValueKey('vehicle-card-${vehicle.key}'),
      vehicle: vehicle,
      line: _vehicles.lineOf(vehicle),
      stopName: _vehicles.stopNameOf(vehicle),
      agencyName: _vehicles.agencyNameOf(vehicle),
      isFollowing: _vehicles.isFollowing,
      isStale: _vehicles.isStale(vehicle),
      onClose: _vehicles.clearSelection,
      onToggleFollow: _vehicles.toggleFollowing,
      occupancy: _occupancyOf(vehicle),
      // Sense línia, el backend no pot saber de què s'informa.
      onReportOccupancy: vehicle.routeId == null
          ? null
          : () => unawaited(_reportVehicleOccupancy(vehicle)),
    );
  }

  // ── Recomanacions de trajectes (US #30) ──────────────────────────────

  /// Obre el planificador amb l'origen i el destí de la recomanació. Si no
  /// se'n coneix l'origen, surt de la ubicació actual; si no se'n coneix el
  /// destí, no es pot obrir (retorna null i la targeta no es pot tocar).
  VoidCallback? _recommendationOpener(MobilityRecommendation recommendation) {
    final destinationPoint = recommendation.destination.point;
    if (destinationPoint == null) return null;
    final destination = PlannerPlace.address(
      label: recommendation.destination.label,
      point: destinationPoint,
    );
    final originPoint = recommendation.origin.point;
    if (originPoint == null) {
      return () => _openPlannerWithDestination(destination);
    }
    final origin = PlannerPlace.address(
      label: recommendation.origin.label,
      point: originPoint,
    );
    return () {
      _planner.openWithRoute(origin, destination);
      _fitPlannerPoints();
    };
  }

  /// «Programa'l»: obre el full de programar prellenat i, si es desa, amaga
  /// la recomanació.
  Future<void> _scheduleRecommendation(
    MobilityRecommendation recommendation,
  ) async {
    final saved = await scheduleTrip(
      context,
      ScheduleTripDraft.fromRecommendation(recommendation),
      service: widget.scheduledTrips,
    );
    if (saved) await _recommendations.dismiss(recommendation.id);
  }

  Widget _buildRecommendationCard(MobilityRecommendation recommendation) {
    return MapSheetTracker(
      key: ValueKey('recommendation-${recommendation.id}'),
      inset: _sheetInset,
      builder: (context, report) => SwipeableCard(
        // Arrossegar-la cap avall és el mateix que «Ara no».
        onDismissed: () =>
            unawaited(_recommendations.dismiss(recommendation.id)),
        onVisibleHeightChanged: report,
        child: RecommendationCard(
          recommendation: recommendation,
          clock: _recommendations.now,
          onOpen: _recommendationOpener(recommendation),
          onSchedule: () => unawaited(_scheduleRecommendation(recommendation)),
          onDismiss: () =>
              unawaited(_recommendations.dismiss(recommendation.id)),
        ),
      ),
    );
  }

  /// Obre el planificador amb una parada com a origen i enfoca el destí.
  void _openPlannerWithOrigin(PlannerPlace origin) {
    _planner.openWithOrigin(origin);
  }

  // ── Planificador origen → destí (Taiga #83) ─────────────────────────────

  /// Obre el planificador amb la ubicació actual com a origen.
  void _openPlanner() {
    _planner.open(currentLocation: _viewModel.userLocation);
    if (_viewModel.userLocation == null) unawaited(_locateUserForPlanner());
  }

  /// Porta el mapa al lloc d'una petició. Si el mapa encara no és a punt, es
  /// guarda i es fa quan ho sigui; les fitxes les obre [PrintStops].
  void _focusRequestedTarget() {
    final request = widget.targetRequests?.value;
    final point = switch (request) {
      OpenStopRequest(:final stop)
          when stop.latitude != 0 || stop.longitude != 0 =>
        LatLng(stop.latitude, stop.longitude),
      ShowPointRequest(:final point) => point,
      _ => null,
    };

    // Una estació desada: després de centrar-hi el mapa se n'obre la fitxa.
    // PrintStops tanca abans les fitxes obertes (en rebre la mateixa
    // petició), per això s'obre després del frame.
    _pendingBikeSheet = request is ShowPointRequest && request.opensBikeStation
        ? request
        : null;
    if (point == null) return;

    if (_mapReady) {
      _focusPoint(point);
      _scheduleBikeSheet();
    } else {
      _pendingFocus = point;
    }
  }

  void _scheduleBikeSheet() {
    if (_pendingBikeSheet == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _openBikeSheet());
  }

  /// Obre la fitxa de l'estació demanada. Si el mapa encara no la té
  /// carregada, la fitxa es construeix amb el nom i demana l'estat.
  void _openBikeSheet() {
    final request = _pendingBikeSheet;
    _pendingBikeSheet = null;
    if (request == null || !mounted) return;

    final agencyId = request.agencyId!;
    final stationId = request.stationId!;
    final known = _viewModel.bikeStations
        .where((s) => s.agencyId == agencyId && s.stationId == stationId)
        .firstOrNull;
    final station =
        known ??
        BikeStation(
          stationId: stationId,
          agencyId: agencyId,
          name: request.stationName ?? tr('Estació de bicicletes'),
          latitude: request.point.latitude,
          longitude: request.point.longitude,
          capacity: 0,
          bikesAvailable: 0,
          docksAvailable: 0,
          isRenting: false,
          isReturning: false,
          status: 'UNKNOWN',
          hasLiveStatus: false,
        );
    unawaited(
      showBikeStationSheet(
        context,
        station,
        onUpdated: _viewModel.updateBikeStation,
      ),
    );
  }

  void _focusPoint(LatLng point) {
    _viewModel.mapController.move(point, math.max(_viewModel.currentZoom, 16));
  }

  void _openRequestedRoute() {
    final request = widget.routeRequests?.value;
    if (request == null) return;

    _planner.openWithRoute(request.origin, request.destination);
    _fitPlannerPoints();
  }

  /// Obre el planificador directament amb un destí (pitjant el mapa).
  void _openPlannerWithDestination(PlannerPlace destination) {
    _planner.openWithDestination(
      destination,
      currentLocation: _viewModel.userLocation,
    );
    _fitPlannerPoints();
    if (_viewModel.userLocation == null) unawaited(_locateUserForPlanner());
  }

  Future<void> _locateUserForPlanner() async {
    await _viewModel.getUserCurrentLocation();
    final location = _viewModel.userLocation;
    if (!mounted || location == null) return;

    _planner.updateCurrentLocation(location);
    _fitPlannerPoints();
  }

  Future<void> _selectCurrentLocation() async {
    if (_viewModel.userLocation == null) {
      await _viewModel.getUserCurrentLocation();
    }
    if (!mounted) return;

    final location = _viewModel.userLocation;
    if (location == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('No s’ha pogut obtenir la teva ubicació.'))),
      );
      return;
    }

    _planner.selectPlace(PlannerPlace.currentLocation(location));
    _fitPlannerPoints();
  }

  void _selectStop(Stop stop) {
    _planner.selectPlace(PlannerPlace.stop(stop));
    _fitPlannerPoints();
  }

  /// Una adreça o lloc real trobat amb el geocodificador.
  void _selectGeocodedPlace(PlannerPlace place) {
    _planner.selectPlace(place);
    if (_planner.showsOptions) {
      _fitPlannerPoints();
    } else {
      // Encara falta l'altre extrem (p. ex. sense GPS): mostrem el lloc trobat.
      _viewModel.fitPoints([place.point]);
    }
  }

  /// En prémer "cerca" al teclat es tria el primer resultat.
  void _submitPlannerQuery() {
    final places = _planner.placeSuggestions;
    if (places.isNotEmpty) {
      _selectGeocodedPlace(places.first);
      return;
    }
    final stops = _planner.stopSuggestions(_viewModel.stops);
    if (stops.isNotEmpty) _selectStop(stops.first);
  }

  /// Un lloc de l'historial: s'assigna com si s'hagués cercat de nou.
  void _selectRecent(PlannerPlace place) => _selectGeocodedPlace(place);

  /// Obre la llista d'itineraris en transport públic (#155).
  void _openItineraries(RouteOption option) {
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => RouteResultsScreen(
          itineraries: option.itineraries,
          title: RouteOptionsSheet.modeLabel(option.mode),
          originName: _planner.origin?.label ?? tr('Origen'),
          destinationName: _planner.destination?.label ?? tr('Destí'),
          onSwap: () => _swapItineraries(option.mode),
        ),
      ),
    );
  }

  /// El trajecte al revés, en el mateix mitjà. El planificador de sota també
  /// queda girat, per quan es torna enrere.
  Future<List<Itinerary>> _swapItineraries(TravelMode mode) async {
    final options = await _planner.swapAndWait();
    final error = _planner.optionsError;
    if (error != null) throw RouteSwapException(error);
    if (mounted) _fitPlannerPoints();
    return [
      for (final option in options)
        if (option.mode == mode) ...option.itineraries,
    ];
  }

  /// Obre les preferències de ruta (US #24). En aplicar-les, es desen i es
  /// tornen a calcular les opcions del trajecte.
  Future<void> _openRoutePreferences() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final chosen = await showRoutePreferencesSheet(
      context,
      _planner.preferences,
    );
    if (!mounted || chosen == null) return;
    _planner.updatePreferences(chosen);
  }

  /// Demana l'hora a què es vol arribar (US #29).
  Future<void> _pickTargetArrival() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final initial =
        _planner.targetArrival ?? DateTime.now().add(const Duration(hours: 1));
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: tr('A quina hora vols arribar?'),
    );
    if (!mounted || picked == null) return;
    _planner.setTargetArrival(
      RoutePlannerViewModel.targetAt(picked.hour, picked.minute),
    );
  }

  void _selectFavourite(FavouriteSlot slot) {
    final saved = _planner.favourites[slot];
    _planner.selectFavourite(slot);
    if (_planner.showsOptions) {
      _fitPlannerPoints();
    } else if (saved != null) {
      // Com amb una adreça cercada: si encara falta l'altre extrem,
      // mostrem el preferit al mapa.
      _viewModel.fitPoints([saved.point]);
    }
  }

  /// Mantenir premut un preferit desat el vol canviar per un altre lloc.
  void _changeFavourite(FavouriteSlot slot) {
    _planner.startSettingFavourite(slot);
  }

  void _startPickingOnMap() {
    // Un avís anterior (p. ex. sense ubicació) taparia els botons de fixar.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    _planner.startPickingOnMap();
  }

  void _confirmMapPick() {
    _planner.confirmMapPick(_viewModel.mapCenter);
    _fitPlannerPoints();
  }

  void _onPlannerBack() {
    if (_planner.editingField != null) {
      _planner.stopEditing();
    } else {
      _planner.close();
    }
  }

  /// Centra el mapa perquè es vegin l'origen i el destí entre els panells.
  void _fitPlannerPoints() {
    final origin = _planner.origin;
    final destination = _planner.destination;
    if (!_planner.showsOptions || origin == null || destination == null) {
      return;
    }

    final topPadding = MediaQuery.of(context).padding.top;
    _viewModel.fitPoints([
      origin.point,
      destination.point,
    ], padding: EdgeInsets.fromLTRB(48, topPadding + 160, 48, 370));
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    return Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([
          _viewModel,
          _planner,
          _vehicles,
          OccupancyStore.instance,
        ]),
        builder: (context, _) {
          final plannerOpen = _planner.isOpen;
          final pickingField = _planner.pickingField;
          final vehicleSelected = _vehicles.selectedVehicle != null;

          return PopScope(
            // El botó enrere d'Android tanca primer el planificador
            // o la targeta del vehicle.
            canPop: !plannerOpen && !vehicleSelected && !_pickingFrequentPlace,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              if (!plannerOpen && vehicleSelected) {
                _vehicles.clearSelection();
              } else if (_pickingFrequentPlace) {
                _cancelFrequentPlacePick();
              } else if (pickingField != null) {
                _planner.cancelMapPick();
              } else {
                _onPlannerBack();
              }
            },
            child: _buildBody(topPadding, plannerOpen, pickingField),
          );
        },
      ),
    );
  }

  Widget _buildBody(
    double topPadding,
    bool plannerOpen,
    PlannerField? pickingField,
  ) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    // Els botons de la dreta pugen quan apareix el de la brúixola, per no
    // quedar-hi a sobre.
    final compassShift =
        ZoomControlsWidget.isRotatedBeyondThreshold(_viewModel.currentRotation)
        ? ZoomControlsWidget.compassExtent
        : 0.0;

    return Stack(
      key: _sheetInset.areaKey,
      children: [
        // 1. Mapa base, recorreguts, parades i posició GPS.
        FlutterMap(
          mapController: _viewModel.mapController,
          options: MapOptions(
            initialCenter: _viewModel.defaultCenter,
            initialZoom: _viewModel.defaultZoom,
            minZoom: _viewModel.minZoom,
            maxZoom: _viewModel.maxZoom,
            onMapEvent: _onMapEvent,
            onMapReady: _onMapReady,
            onTap: (_, _) => _vehicles.clearSelection(),
            // Mantenir premut el mapa hi posa el destí, com a Google Maps.
            onLongPress: (_, point) {
              if (pickingField != null) return;
              _openPlannerWithDestination(PlannerPlace.mapPoint(point));
            },
          ),
          children: [
            const BaseMapLayer(),

            // Recorregut seleccionat.
            if (_viewModel.activeLegs.isNotEmpty)
              ItineraryLayer(
                legs: _viewModel.activeLegs,
                lineColor: _viewModel.activeLineColor,
              ),

            // Estacions de bicicleta compartida, amb les bicis disponibles.
            if (_viewModel.shouldShowBikeStations)
              MarkerLayer(
                rotate: true,
                markers: [
                  for (final station in _viewModel.bikeStations)
                    Marker(
                      point: station.location,
                      width: BikeStationMarker.size,
                      height: BikeStationMarker.size,
                      child: GestureDetector(
                        onTap: () => unawaited(
                          showBikeStationSheet(
                            context,
                            station,
                            onUpdated: _viewModel.updateBikeStation,
                          ),
                        ),
                        child: BikeStationMarker(station: station),
                      ),
                    ),
                ],
              ),

            // Parades de transport. Es manté sempre a l'arbre (encara que
            // de lluny no dibuixi res) perquè les fitxes que obre segueixin
            // funcionant mentre es fa zoom. Amb la clau tampoc es torna a
            // crear quan apareixen o desapareixen altres capes.
            PrintStops(
              key: const ValueKey('print_stops'),
              sheetInset: _sheetInset,
              targetRequests: widget.targetRequests,
              stops: _viewModel.shouldShowMapPoints
                  ? _viewModel.filteredStops
                  : const [],
              kindOf: _viewModel.stopKindOf,
              operatorOf: _viewModel.operatorOf,
              onStopTap: (selectedStop) {
                debugPrint('Parada seleccionada: ${selectedStop.name}');
              },
              onLineRouteLoaded: _showLine,
              onClearRoute: _clearLine,
              onArrivalTap: _showArrivalVehicle,
              onSetOrigin: (selectedStop) {
                _openPlannerWithOrigin(PlannerPlace.stop(selectedStop));
              },
              onSetDestination: (selectedStop) {
                _openPlannerWithDestination(PlannerPlace.stop(selectedStop));
              },
            ),

            // Un cercle a cada parada de la línia consultada, per sobre de
            // les icones de parada però sense impedir tocar-les.
            if (_viewModel.activeLineStops.isNotEmpty)
              IgnorePointer(
                child: LineStopsLayer(
                  stops: _viewModel.activeLineStops,
                  color: _viewModel.activeLineColor,
                ),
              ),

            // Vehicles en temps real.
            if (!plannerOpen && _vehicles.isActive)
              VehiclesLayer(
                vehicles: _vehicles.vehicles,
                lineOf: _vehicles.lineOf,
                headingOf: _vehicles.headingOf,
                isStale: _vehicles.isStale,
                selectedKey: _vehicles.selectedKey,
                followSelected: _vehicles.isFollowing,
                onVehicleTap: _selectVehicle,
                occupancyOf: (vehicle) => _occupancyOf(vehicle)?.level,
              ),

            // Origen i destí del planificador.
            if (plannerOpen)
              PlannerMarkersLayer(
                origin: _planner.origin,
                destination: _planner.destination,
              ),

            // Posició actual de l'usuari i orientació.
            if (_viewModel.userLocation != null)
              MarkerLayer(
                markers: [
                  Marker(
                    point: _viewModel.userLocation!,
                    width: 36,
                    height: 36,
                    child: Transform.rotate(
                      angle: (_viewModel.userHeading ?? 0) * math.pi / 180,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF2563EB),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDarkMode ? Colors.black54 : Colors.white,
                            width: 3.5,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black26,
                              blurRadius: 6,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.navigation,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),

        // 2. Cerca i filtres preferits, o el planificador si és obert.
        if (!plannerOpen)
          Positioned(
            top: topPadding + 10,
            left: 0,
            right: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SearchBarWidget(
                  onChanged: _viewModel.updateSearchQuery,
                  onTap: _openPlanner,
                ),
                const SizedBox(height: 10),
                FavouriteChipsWidget(
                  places: _frequentPlaces,
                  onPlaceTap: _onFrequentChipTap,
                  onAddTap: () => unawaited(_openFrequentPlacesManager()),
                ),
              ],
            ),
          )
        else if (pickingField == null)
          Positioned(
            top: topPadding + 10,
            left: 0,
            right: 0,
            // Cercant, els resultats acaben on comença el teclat.
            bottom: _planner.editingField == null ? null : 8,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RoutePlannerPanel(
                  origin: _planner.origin,
                  destination: _planner.destination,
                  editingField: _planner.editingField,
                  onBack: _onPlannerBack,
                  onSwap: _planner.swap,
                  onStartEditing: _planner.startEditing,
                  onQueryChanged: _planner.updateQuery,
                  onSubmitted: _submitPlannerQuery,
                  onOpenPreferences: () => unawaited(_openRoutePreferences()),
                  activePreferences: _planner.preferences.activeCount,
                ),
                if (_planner.editingField != null) ...[
                  const SizedBox(height: 8),
                  Flexible(
                    child: PlaceSuggestionsList(
                      stops: _planner.stopSuggestions(_viewModel.stops),
                      onCurrentLocation: () =>
                          unawaited(_selectCurrentLocation()),
                      onPickOnMap: _startPickingOnMap,
                      onStopSelected: _selectStop,
                      places: _planner.placeSuggestions,
                      placesAttribution: _planner.placeAttribution,
                      distancesFromUser: _planner.distancesFromUser,
                      isSearchingPlaces: _planner.isSearchingPlaces,
                      placeSearchError: _planner.placeSearchError,
                      onPlaceSelected: _selectGeocodedPlace,
                      // Amb el camp buit: preferits i historial.
                      favourites: _planner.query.trim().isEmpty
                          ? _planner.favourites
                          : null,
                      recents: _planner.query.trim().isEmpty
                          ? _planner.recentPlaces
                          : const [],
                      favouriteBeingSet: _planner.favouriteBeingSet,
                      onFavouriteSelected: _selectFavourite,
                      onFavouriteLongPress: _changeFavourite,
                      onRecentSelected: _selectRecent,
                      onRecentRemoved: _planner.removeRecent,
                    ),
                  ),
                ],
              ],
            ),
          ),

        // 3. Marca d'aigua Mobilicat.
        if (!plannerOpen)
          const Positioned(
            bottom: _controlsBottom,
            right: 18,
            child: MobilicatWatermarkWidget(),
          ),

        // 4. Botó per mostrar o amagar els vehicles en temps real.
        if (!plannerOpen)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 200),
            right: 16,
            bottom: _controlsBottom + 190 + compassShift,
            child: VehiclesToggleButton(
              enabled: _vehicles.enabled,
              hasError: _vehicles.error != null,
              onPressed: _toggleVehicles,
            ),
          ),

        // 4a. Llegenda del mapa, just a sobre del botó dels vehicles (40 px).
        if (!plannerOpen)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 200),
            right: 16,
            bottom: _controlsBottom + 190 + 40 + 12 + compassShift,
            child: const MapLegendButton(),
          ),

        // 4b. Botó de geolocalització: a baix a l'esquerra, o just a sobre de
        //     la fitxa arrossegable que hi hagi.
        if (!plannerOpen)
          GeolocationButton(
            sheetInset: _sheetInset,
            topReserved: topPadding + _searchAreaHeight,
            isLoading: _viewModel.isLoadingLocation,
            onPressed: () => unawaited(_viewModel.getUserCurrentLocation()),
          ),

        // 5. Controls de zoom i rotació.
        if (!plannerOpen)
          Positioned(
            right: 16,
            bottom: _controlsBottom + 50,
            child: ZoomControlsWidget(
              rotation: _viewModel.currentRotation,
              onZoomIn: _viewModel.zoomIn,
              onZoomOut: _viewModel.zoomOut,
              onResetRotation: _viewModel.resetRotation,
            ),
          ),

        // 6. Targeta inferior: vehicle seleccionat o opcions per arribar al
        //    destí.
        if (!plannerOpen && _vehicles.selectedVehicle != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            // Arrossegar-la cap avall la tanca.
            child: MapSheetTracker(
              key: ValueKey(_vehicles.selectedKey),
              inset: _sheetInset,
              builder: (context, report) => SwipeableCard(
                onDismissed: _vehicles.clearSelection,
                onVisibleHeightChanged: report,
                child: _buildVehicleCard(_vehicles.selectedVehicle!),
              ),
            ),
          )
        else if (_planner.showsOptions)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            // Arrossegar-la cap avall la plega (es veu el mapa); cap amunt o
            // tocant-la, es torna a obrir.
            child: SwipeableCard(
              collapsedHeight: 72,
              child: RouteOptionsSheet(
                options: _planner.options,
                isLoading: _planner.isLoadingOptions,
                error: _planner.optionsError,
                onOptionTap: _openItineraries,
                preferences: _planner.preferences,
                onEditPreferences: () => unawaited(_openRoutePreferences()),
                onPreferencesChanged: _planner.updatePreferences,
                targetArrival: _planner.targetArrival,
                onEditTargetArrival: () => unawaited(_pickTargetArrival()),
                onClearTargetArrival: () => _planner.setTargetArrival(null),
                onClose: _planner.close,
              ),
            ),
          )
        else if (!plannerOpen &&
            pickingField == null &&
            !_pickingFrequentPlace &&
            !_departureDismissed &&
            _frequentPlaces.isNotEmpty &&
            _viewModel.userLocation != null)
          // "Surt en X min": només quan res més ocupa la part de baix.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: MapSheetTracker(
              key: const ValueKey('departure-advice'),
              inset: _sheetInset,
              builder: (context, report) => SwipeableCard(
                onDismissed: () => setState(() => _departureDismissed = true),
                onVisibleHeightChanged: report,
                child: ListenableBuilder(
                  listenable: RouteRemindersService.instance,
                  builder: (context, _) => DepartureAdviceCard(
                    controller: _departure,
                    origin: _viewModel.userLocation!,
                    places: _frequentPlaces,
                    onClose: () => setState(() => _departureDismissed = true),
                    onSetReminder: (advice, destination) =>
                        unawaited(_setDepartureReminder(advice, destination)),
                    canSetReminder: _alertActions.canSchedule,
                    pendingAlert: RouteRemindersService.instance.departureAlert,
                    onCancelReminder: () => unawaited(
                      RouteRemindersService.instance.cancelDepartureAlert(),
                    ),
                  ),
                ),
              ),
            ),
          )
        else if (!plannerOpen &&
            pickingField == null &&
            !_pickingFrequentPlace &&
            _recommendations.current != null)
          // Recomanació de trajecte: al mateix lloc que "Surt en X min" però
          // només quan aquesta no es veu (no hi ha lloc freqüent o ubicació,
          // o l'usuari l'ha tancada). Cedeix el lloc en comptes d'apilar-s'hi:
          // dues targetes amb compte enrere tapen massa mapa i diuen gairebé
          // el mateix.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _buildRecommendationCard(_recommendations.current!),
          ),

        // 7. Mode "Tria al mapa".
        if (pickingField != null)
          Positioned.fill(
            child: MapPickOverlay(
              field: pickingField,
              onConfirm: _confirmMapPick,
              onCancel: _planner.cancelMapPick,
            ),
          ),

        // Selecció d’un lloc freqüent sobre el mateix mapa principal.
        if (_pickingFrequentPlace)
          Positioned.fill(
            child: MapPickOverlay(
              field: PlannerField.destination,
              onConfirm: _confirmFrequentPlacePick,
              onCancel: _cancelFrequentPlacePick,
            ),
          ),
      ],
    );
  }
}
