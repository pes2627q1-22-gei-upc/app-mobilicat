
import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/features/home/viewmodel/map_viewmodel.dart';
import 'package:app_mobilicat/features/home/widgets/bottom_location_card.dart';
import 'package:app_mobilicat/features/home/widgets/favourite_chips_widget.dart';
import 'package:app_mobilicat/features/home/widgets/itinerary_layer.dart';
import 'package:app_mobilicat/features/home/widgets/mobilicat_watermark_widget.dart';
import 'package:app_mobilicat/features/home/widgets/search_bar_widget.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:app_mobilicat/features/home/widgets/zoom_controls_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Main Map screen (Home) with custom map tiles, active routes,
/// transport stops, search, favourites, zoom/rotation controls,
/// user GPS geolocation marker and geolocation trigger button.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  late final MapViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = MapViewModel();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    return Scaffold(
      body: ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) {
          return Stack(
            children: [
              // ── 1. Map Layer (Custom tiles + Routes + Stops + GPS) ───
              FlutterMap(
                mapController: _viewModel.mapController,
                options: MapOptions(
                  initialCenter: _viewModel.defaultCenter,
                  initialZoom: _viewModel.defaultZoom,
                  minZoom: _viewModel.minZoom,
                  maxZoom: _viewModel.maxZoom,
                  onMapEvent: _viewModel.onMapEvent,
                ),
                children: [
                  // Base map with the same style as the reference screen.
                  TileLayer(
                    urlTemplate: Env.cartoNoLabelsUrl,
                    userAgentPackageName: 'com.example.app_mobilicat',
                  ),

                  // Active route polylines.
                  if (_viewModel.activeLegs.isNotEmpty)
                    ItineraryLayer(
                      legs: _viewModel.activeLegs,
                      lineColor: _viewModel.activeLineColor,
                    ),

                  // Stops belonging to the selected line.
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

                  // Interactive transport stops filtered by zoom/radius (#60, #97).
                  PrintStops(
                    stops: _viewModel.filteredStops,
                    onStopTap: (selectedStop) {
                      debugPrint(
                        'Parada seleccionada: ${selectedStop.name}',
                      );
                    },
                    onLineTap: (lineLeg, lineName, stopPoints) {
                      _viewModel.selectLine(
                        lineLeg,
                        lineName,
                        stopPoints,
                      );
                    },
                    onClearRoute: () {
                      _viewModel.clearRoute();
                    },
                  ),

                  // User GPS position marker (#96).
                  if (_viewModel.userLocation != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: _viewModel.userLocation!,
                          width: 28,
                          height: 28,
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF2563EB),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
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
                              child: SizedBox(
                                width: 8,
                                height: 8,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  // Interactive transport stops and line selection.
                  // Les parades només es mostren quan el zoom és prou proper.
                  if (_viewModel.currentZoom >= 15.5)
                    PrintStops(
                      stops: _viewModel.stops,
                      onStopTap: (selectedStop) {
                        debugPrint(
                          'Parada seleccionada: ${selectedStop.name}',
                        );
                      },
                      onLineTap: (lineLeg, lineName, stopPoints) {
                        _viewModel.selectLine(
                          lineLeg,
                          lineName,
                          stopPoints,
                        );
                      },
                      onClearRoute: () {
                        _viewModel.clearRoute();
                      },
                    ),
                ],
              ),

              // ── 2. Search bar + Favourite chips ─────────────────────
              Positioned(
                top: topPadding + 10,
                left: 0,
                right: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SearchBarWidget(
                      onChanged: _viewModel.updateSearchQuery,
                    ),
                    const SizedBox(height: 10),
                    const FavouriteChipsWidget(),
                  ],
                ),
              ),

              // ── 3. Mobilicat watermark ───────────────────────────────
              const Positioned(
                bottom: 110,
                right: 18,
                child: MobilicatWatermarkWidget(),
              ),

              // ── 4. Geolocation Trigger Button (US #60) ──────────────
              Positioned(
                right: 16,
                bottom: 300,
                child: FloatingActionButton(
                  heroTag: 'geolocation_btn',
                  mini: true,
                  backgroundColor: Colors.white,
                  elevation: 4,
                  onPressed: () {
                    _viewModel.getUserCurrentLocation();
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
                      : const Icon(
                          Icons.my_location,
                          color: Color(0xFF2B3A67),
                        ),
                ),
              ),

              // ── 5. Zoom and rotation controls ────────────────────────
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

              // ── 6. Bottom location card ──────────────────────────────
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: BottomLocationCard(),
              ),
            ],
          );
        },
      ),
    );
  }
}
