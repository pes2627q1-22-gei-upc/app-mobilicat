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
              // ── 1. Map Layer (OpenStreetMap + Itinerary + Stops) ──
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
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.app_mobilicat',
                  ),

                  // Capa de Polínies (Ruta activa)
                  if (_viewModel.activeLegs.isNotEmpty)
                    ItineraryLayer(
                      legs: _viewModel.activeLegs,
                      lineColor: _viewModel.activeLineColor,
                    ),

                  // Capa de Punts intermedis de la línia activa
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

                  // Capa principal de Parades interactives
                  PrintStops(
                    stops: _viewModel.stops,
                    onStopTap: (selectedStop) {
                      debugPrint('Parada seleccionada: ${selectedStop.name}');
                    },
                    onLineTap: (lineLeg, lineName, stopPoints) {
                      _viewModel.selectLine(lineLeg, lineName, stopPoints);
                    },
                    onClearRoute: () {
                      _viewModel.clearRoute();
                    },
                  ),
                ],
              ),

              // ── 2. Top Header: Search bar + Favourite chips ──────────
              Positioned(
                top: topPadding + 10,
                left: 0,
                right: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SearchBarWidget(onChanged: _viewModel.updateSearchQuery),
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

              // ── 4. Zoom and rotation controls ──────────────────────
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

              // ── 5. Bottom location card ──────────────────────────────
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
