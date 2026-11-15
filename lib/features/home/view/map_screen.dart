import 'dart:async';
import 'dart:math' as math;

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/viewmodel/map_viewmodel.dart';
import 'package:app_mobilicat/features/home/viewmodel/route_planner_viewmodel.dart';
import 'package:app_mobilicat/features/home/widgets/bottom_location_card.dart';
import 'package:app_mobilicat/features/home/widgets/favourite_chips_widget.dart';
import 'package:app_mobilicat/features/home/widgets/itinerary_layer.dart';
import 'package:app_mobilicat/features/home/widgets/map_pick_overlay.dart';
import 'package:app_mobilicat/features/home/widgets/mobilicat_watermark_widget.dart';
import 'package:app_mobilicat/features/home/widgets/planner_markers_layer.dart';
import 'package:app_mobilicat/features/home/widgets/route_options_sheet.dart';
import 'package:app_mobilicat/features/home/widgets/route_planner_panel.dart';
import 'package:app_mobilicat/features/home/widgets/search_bar_widget.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:app_mobilicat/features/home/widgets/zoom_controls_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import 'package:latlong2/latlong.dart';

/// Pantalla principal amb mapa, rutes, parades, cerca i geolocalització.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  late final MapViewModel _viewModel;
  late final RoutePlannerViewModel _planner;

  @override
  void initState() {
    super.initState();
    _viewModel = MapViewModel();
    _planner = RoutePlannerViewModel();
  }

  @override
  void dispose() {
    _planner.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  // ── Planificador origen → destí (Taiga #83) ─────────────────────────────

  /// Obre el planificador amb la ubicació actual com a origen.
  void _openPlanner() {
    _planner.open(currentLocation: _viewModel.userLocation);
    if (_viewModel.userLocation == null) unawaited(_locateUserForPlanner());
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
        const SnackBar(
          content: Text('No s’ha pogut obtenir la teva ubicació.'),
        ),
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
        listenable: Listenable.merge([_viewModel, _planner]),
        builder: (context, _) {
          final plannerOpen = _planner.isOpen;
          final pickingField = _planner.pickingField;

          return PopScope(
            // El botó enrere d'Android tanca primer el planificador.
            canPop: !plannerOpen,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              if (pickingField != null) {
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
    return Stack(
      children: [
        // 1. Mapa base, recorreguts, parades i posició GPS.
        FlutterMap(
          mapController: _viewModel.mapController,
          options: MapOptions(
            initialCenter: _viewModel.defaultCenter,
            initialZoom: _viewModel.defaultZoom,
            minZoom: _viewModel.minZoom,
            maxZoom: _viewModel.maxZoom,
            onMapEvent: _viewModel.onMapEvent,
            // Mantenir premut el mapa hi posa el destí, com a Google Maps.
            onLongPress: (_, point) {
              if (pickingField != null) return;
              _openPlannerWithDestination(PlannerPlace.mapPoint(point));
            },
          ),
          children: [
            TileLayer(
              urlTemplate: Env.cartoNoLabelsUrl,
              userAgentPackageName: 'com.example.app_mobilicat',
            ),

            // Recorregut seleccionat.
            if (_viewModel.activeLegs.isNotEmpty)
              ItineraryLayer(
                legs: _viewModel.activeLegs,
                lineColor: _viewModel.activeLineColor,
              ),

            // Parades de bicicleta compartida.
            if (_viewModel.shouldShowMapPoints)
              MarkerLayer(
                markers: _viewModel.bikeStations.map((station) {
                  return Marker(
                    point: LatLng(station.latitude, station.longitude),
                    width: 44,
                    height: 44,
                    child: GestureDetector(
                      onTap: () {
                        unawaited(
                          showDialog<void>(
                            context: context,
                            builder: (dialogContext) {
                              final rentingText = station.isRenting
                                  ? 'Disponible'
                                  : 'No disponible';
                              final returningText = station.isReturning
                                  ? 'Disponible'
                                  : 'No disponible';

                              return AlertDialog(
                                title: Row(
                                  children: [
                                    const Icon(
                                      Icons.pedal_bike,
                                      color: Color(0xFF168653),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(station.name)),
                                  ],
                                ),
                                content: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Bicicletes disponibles: '
                                      '${station.bikesAvailable}',
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Ancoratges lliures: '
                                      '${station.docksAvailable}',
                                    ),
                                    const SizedBox(height: 8),
                                    Text('Capacitat: ${station.capacity}'),
                                    const SizedBox(height: 8),
                                    Text('Estat: ${station.status}'),
                                    const SizedBox(height: 8),
                                    Text('Lloguer: $rentingText'),
                                    Text('Retorn: $returningText'),
                                  ],
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(dialogContext).pop(),
                                    child: const Text('Tancar'),
                                  ),
                                ],
                              );
                            },
                          ),
                        );
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF168653),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.5),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black26,
                              blurRadius: 4,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.pedal_bike,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),

            // Marcadors de les parades de la línia seleccionada.
            if (_viewModel.activeLineStops.isNotEmpty)
              MarkerLayer(
                markers: _viewModel.activeLineStops.map((point) {
                  return Marker(
                    point: point,
                    width: 14,
                    height: 14,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _viewModel.activeLineColor,
                          width: 3.5,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 3,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),

            // Parades de transport.
            if (_viewModel.shouldShowMapPoints)
              PrintStops(
                stops: _viewModel.filteredStops,
                onStopTap: (selectedStop) {
                  debugPrint('Parada seleccionada: ${selectedStop.name}');
                },
                onLineTap: (lineLeg, lineName, stopPoints) {
                  _viewModel.selectLine(lineLeg, lineName, stopPoints);
                },
                onClearRoute: _viewModel.clearRoute,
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
                          border: Border.all(color: Colors.white, width: 3.5),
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
                const FavouriteChipsWidget(),
              ],
            ),
          )
        else if (pickingField == null)
          Positioned(
            top: topPadding + 10,
            left: 0,
            right: 0,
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
                ),
                if (_planner.editingField != null) ...[
                  const SizedBox(height: 8),
                  PlaceSuggestionsList(
                    stops: _planner.stopSuggestions(_viewModel.stops),
                    onCurrentLocation: () =>
                        unawaited(_selectCurrentLocation()),
                    onPickOnMap: _startPickingOnMap,
                    onStopSelected: _selectStop,
                  ),
                ],
              ],
            ),
          ),

        // 3. Marca d'aigua Mobilicat.
        if (!plannerOpen)
          const Positioned(
            bottom: 110,
            right: 18,
            child: MobilicatWatermarkWidget(),
          ),

        // 4. Botó de geolocalització.
        if (!plannerOpen)
          Positioned(
            right: 16,
            bottom: 300,
            child: FloatingActionButton(
              heroTag: 'geolocation_btn',
              mini: true,
              backgroundColor: Colors.white,
              elevation: 4,
              onPressed: _viewModel.isLoadingLocation
                  ? null
                  : () async {
                      await _viewModel.getUserCurrentLocation();
                    },
              child: _viewModel.isLoadingLocation
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF2B3A67),
                      ),
                    )
                  : const Icon(Icons.my_location, color: Color(0xFF2B3A67)),
            ),
          ),

        // 5. Controls de zoom i rotació.
        if (!plannerOpen)
          Positioned(
            right: 16,
            bottom: 160,
            child: ZoomControlsWidget(
              rotation: _viewModel.currentRotation,
              onZoomIn: _viewModel.zoomIn,
              onZoomOut: _viewModel.zoomOut,
              onResetRotation: _viewModel.resetRotation,
            ),
          ),

        // 6. Targeta inferior: ciutat, o opcions per arribar al destí.
        if (!plannerOpen)
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: BottomLocationCard(),
          )
        else if (_planner.showsOptions)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: RouteOptionsSheet(
              options: _planner.options,
              isLoading: _planner.isLoadingOptions,
              error: _planner.optionsError,
            ),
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
      ],
    );
  }
}
