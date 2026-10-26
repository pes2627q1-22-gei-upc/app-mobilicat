import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/features/home/viewmodel/map_viewmodel.dart';
import 'package:app_mobilicat/features/home/widgets/bottom_location_card.dart';
import 'package:app_mobilicat/features/home/widgets/favourite_chips_widget.dart';
import 'package:app_mobilicat/features/home/widgets/mobilicat_watermark_widget.dart';
import 'package:app_mobilicat/features/home/widgets/search_bar_widget.dart';
import 'package:app_mobilicat/features/home/widgets/zoom_controls_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Main Map screen (Home) with filtered architectural map tiles, search bar,
/// favourite chips, zoom and rotation controls, and bottom location card.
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
              // ── 1. Map Layer (OpenStreetMap with lightness filter) ───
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
                    urlTemplate: Env.cartoNoLabelsUrl,
                    userAgentPackageName: 'com.example.app_mobilicat',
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

              // ── 3. Mobilicat watermark (above bottom card) ───────────
              const Positioned(
                bottom: 110,
                right: 18,
                child: MobilicatWatermarkWidget(),
              ),

              // ── 4. Zoom and rotation controls (floating right) ───────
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

              // ── 5. Bottom location card ("Barcelona") ────────────────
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
