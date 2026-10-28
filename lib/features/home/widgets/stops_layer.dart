
import 'dart:async';

import 'package:app_mobilicat/features/home/model/route_leg.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class PrintStops extends StatefulWidget {
  const PrintStops({
    required this.stops,
    super.key,
    this.onStopTap,
    this.onLineTap,
    this.onClearRoute,
  });

  final List<Stop> stops;
  final void Function(Stop)? onStopTap;
  final void Function(
    RouteLeg lineLeg,
    String lineName,
    List<LatLng> stopPoints,
  )? onLineTap;
  final VoidCallback? onClearRoute;

  @override
  State<PrintStops> createState() => _PrintStopsState();
}

class _PrintStopsState extends State<PrintStops> {
  final StopsApiService _stopsApiService = StopsApiService();

  @override
  void dispose() {
    _stopsApiService.dispose();
    super.dispose();
  }

  IconData _getTransportIcon(String? type) {
    switch (type?.toLowerCase()) {
      case 'metro':
        return Icons.subway;
      case 'train':
        return Icons.directions_railway;
      case 'tram':
        return Icons.tram;
      case 'bicycle':
        return Icons.directions_bike;
      case 'bus':
        return Icons.directions_bus;
      default:
        return Icons.location_on;
    }
  }

  Color _getTransportColor(String? type) {
    switch (type?.toLowerCase()) {
      case 'metro':
        return Colors.redAccent;
      case 'train':
        return const Color(0xFF2B3A67);
      case 'tram':
        return Colors.green;
      case 'bicycle':
        return Colors.red;
      case 'bus':
        return Colors.blue;
      default:
        return Colors.grey;
    }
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

  String _arrivalTimeText(LineArrival arrival) {
    final minutes = arrival.minutesLeft;

    if (minutes == null) {
      return 'Hora pendent de confirmar';
    }

    if (minutes <= 0) {
      return 'Imminent (${arrival.scheduledTime})';
    }

    return 'en $minutes min (${arrival.scheduledTime})';
  }

  String _arrivalMinutesText(LineArrival arrival) {
    final minutes = arrival.minutesLeft;

    if (minutes == null) {
      return 'Hora pendent de confirmar';
    }

    return minutes > 0 ? 'en $minutes min' : 'Imminent';
  }

  // Carrega les dades actualitzades de la parada abans de mostrar-ne el detall.
  Future<void> _showStopDetails(
    BuildContext context,
    Stop stop,
  ) async {
    var stopToShow = stop;

    final agencyId = stop.agencyId;

    if (agencyId != null && agencyId.isNotEmpty) {
      try {
        stopToShow = await _stopsApiService.fetchStopWithDetails(stop);
      } catch (error) {
        debugPrint(
          'No s’ha pogut carregar el detall de ${stop.name}: $error',
        );

        if (!context.mounted || !mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No s’han pogut actualitzar les dades de la parada.',
            ),
          ),
        );
      }
    }

    if (!context.mounted || !mounted) return;

    _showStopDetailsModal(context, stopToShow);
  }

  // Desplegable del detall de la línia.
  void _showLineDetailModal(
    BuildContext context,
    Stop stop,
    String lineName,
  ) {
    final lineColor = _getLineColor(lineName);
    final transportType = stop.transportType?.toLowerCase() ?? '';
    final isBus = transportType == 'bus';

    final lineArrivals = stop.arrivals
        .where(
          (arrival) =>
              arrival.line.toUpperCase() == lineName.toUpperCase(),
        )
        .take(5)
        .toList();

    final linePunctuality = stop.linePunctualityList.firstWhere(
      (punctuality) =>
          punctuality.line.toUpperCase() == lineName.toUpperCase(),
      orElse: () => LinePunctuality(line: lineName, days: []),
    );

    final directions = stop.lineDirections[lineName] ?? [];

    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        barrierColor: Colors.transparent,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) {
          return DraggableScrollableSheet(
            initialChildSize: 0.45,
            minChildSize: 0.20,
            maxChildSize: 0.90,
            expand: false,
            builder: (context, scrollController) {
              return Container(
                decoration: BoxDecoration(
                  color: Colors.white,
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
                  lineColor: lineColor,
                  isBus: isBus,
                  lineArrivals: lineArrivals,
                  linePunctuality: linePunctuality,
                  directions: directions,
                  onBackPressed: () {
                    widget.onClearRoute?.call();
                    Navigator.pop(sheetContext);

                    if (mounted && context.mounted) {
                      _showStopDetails(context, stop);
                    }
                  },
                ),
              );
            },
          );
        },
      ).then((_) {
        widget.onClearRoute?.call();
      }),
    );
  }

  // Mostra la finestra de detall amb les dades ja carregades.
  void _showStopDetailsModal(
    BuildContext context,
    Stop stop,
  ) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        barrierColor: Colors.transparent,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(24),
          ),
        ),
        builder: (modalContext) {
          final transportType = stop.transportType?.toLowerCase() ?? '';
          final isBike = transportType == 'bicycle';
          final isBus = transportType == 'bus';
          final displayArrivals = stop.arrivals.take(5).toList();

          return SizedBox(
            height: MediaQuery.of(modalContext).size.height * 0.85,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.arrow_back_ios,
                          size: 20,
                        ),
                        onPressed: () => Navigator.pop(modalContext),
                      ),
                      Expanded(
                        child: Text(
                          stop.name,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1E244B),
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          stop.isFavorite
                              ? Icons.star
                              : Icons.star_border,
                          color: const Color(0xFF2B3A67),
                          size: 28,
                        ),
                        onPressed: () {},
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Center(
                    child: Text(
                      [
                        stop.operatorName,
                        stop.zone,
                      ]
                          .whereType<String>()
                          .where((value) => value.isNotEmpty)
                          .join(' · '),
                      style: TextStyle(
                        color: Colors.grey[600],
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
                          final lineColor = _getLineColor(line);

                          return GestureDetector(
                            onTap: () {
                              final stopPoints =
                                  stop.lineStopPoints[line];

                              if (stopPoints != null &&
                                  stopPoints.isNotEmpty) {
                                var mode = 'SUBWAY';

                                if (isBus) {
                                  mode = 'BUS';
                                } else if (transportType == 'train') {
                                  mode = 'RAIL';
                                } else if (transportType == 'tram') {
                                  mode = 'TRAM';
                                }

                                widget.onLineTap?.call(
                                  RouteLeg(
                                    mode: mode,
                                    points: stopPoints,
                                  ),
                                  line,
                                  stopPoints,
                                );
                              }

                              Navigator.pop(modalContext);

                              _showLineDetailModal(
                                context,
                                stop,
                                line,
                              );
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
                  const SizedBox(height: 20),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isBike) ...[
                            Text(
                              'Estat de la parada (${stop.operatorName})',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1E244B),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: Colors.green.shade50,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Column(
                                      children: [
                                        const Icon(
                                          Icons.directions_bike,
                                          color: Colors.green,
                                          size: 28,
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          '${stop.availableBikes ?? '—'}',
                                          style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.green,
                                          ),
                                        ),
                                        const Text(
                                          'Bicis disponibles',
                                          style: TextStyle(fontSize: 12),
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
                                      color: Colors.blue.shade50,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Column(
                                      children: [
                                        const Icon(
                                          Icons.local_parking,
                                          color: Colors.blue,
                                          size: 28,
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          '${stop.availableDocks ?? '—'}',
                                          style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.blue,
                                          ),
                                        ),
                                        const Text(
                                          'Ancoratges lliures',
                                          style: TextStyle(fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ] else ...[
                            Text(
                              'Pròximes arribades '
                              '(fins a ${displayArrivals.length})',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1E244B),
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (displayArrivals.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 16),
                                child: Center(
                                  child: Text(
                                    'No hi ha pròximes arribades disponibles.',
                                    style: TextStyle(color: Colors.grey),
                                  ),
                                ),
                              )
                            else
                              ListView.separated(
                                shrinkWrap: true,
                                physics:
                                    const NeverScrollableScrollPhysics(),
                                itemCount: displayArrivals.length,
                                separatorBuilder: (_, _) =>
                                    const Divider(height: 24),
                                itemBuilder: (context, index) {
                                  final arrival =
                                      displayArrivals[index];
                                  final lineColor =
                                      _getLineColor(arrival.line);

                                  return Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding:
                                            const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: lineColor,
                                          borderRadius:
                                              BorderRadius.circular(8),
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
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight:
                                                    FontWeight.bold,
                                                color: Color(0xFF1E244B),
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Wrap(
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              spacing: 6,
                                              children: [
                                                if (arrival.originalTime !=
                                                    null)
                                                  Text(
                                                    arrival.originalTime!,
                                                    style: const TextStyle(
                                                      decoration:
                                                          TextDecoration
                                                              .lineThrough,
                                                      color: Colors.grey,
                                                      fontSize: 14,
                                                    ),
                                                  ),
                                                Text(
                                                  _arrivalTimeText(arrival),
                                                  style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.bold,
                                                    fontSize: 14,
                                                    color:
                                                        Color(0xFFD97706),
                                                  ),
                                                ),
                                                if (!isBus &&
                                                    arrival.platform
                                                            ?.isNotEmpty ==
                                                        true)
                                                  Text(
                                                    '· ${arrival.platform}',
                                                    style: TextStyle(
                                                      color:
                                                          Colors.grey[600],
                                                      fontSize: 14,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2B3A67),
                        disabledBackgroundColor: Colors.grey.shade300,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28),
                        ),
                      ),
                      onPressed: null,
                      child: Text(
                        'Reportar arribada',
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MarkerLayer(
      markers: widget.stops.map((stop) {
        final transportColor = _getTransportColor(stop.transportType);

        return Marker(
          point: LatLng(stop.latitude, stop.longitude),
          width: 36,
          height: 36,
          child: GestureDetector(
            onTap: () {
              widget.onStopTap?.call(stop);
              unawaited(_showStopDetails(context, stop));
            },
            child: Container(
              decoration: BoxDecoration(
                color: transportColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Icon(
                _getTransportIcon(stop.transportType),
                color: Colors.white,
                size: 22,
              ),
            ),
          ),
        );
      }).toList(),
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
    required this.directions,
    required this.onBackPressed,
    super.key,
  });

  final ScrollController scrollController;
  final Stop stop;
  final String lineName;
  final Color lineColor;
  final bool isBus;
  final List<LineArrival> lineArrivals;
  final LinePunctuality linePunctuality;
  final List<LineDirection> directions;
  final VoidCallback onBackPressed;

  @override
  State<LineDetailSheetContent> createState() =>
      _LineDetailSheetContentState();
}

class _LineDetailSheetContentState extends State<LineDetailSheetContent>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _selectedDirectionIndex = 0;

  String _arrivalMinutesText(LineArrival arrival) {
    final minutes = arrival.minutesLeft;

    if (minutes == null) {
      return 'Hora no disponible';
    }

    if (minutes <= 0) {
      return 'Ara';
    }

    return 'En $minutes min';
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeDirection = widget.directions.isNotEmpty
        ? widget.directions[
            _selectedDirectionIndex.clamp(
              0,
              widget.directions.length - 1,
            )
          ]
        : null;

    return Column(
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
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back_ios, size: 20),
              onPressed: widget.onBackPressed,
            ),
            Container(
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
            const SizedBox(width: 48),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          widget.stop.name,
          style: TextStyle(color: Colors.grey[600], fontSize: 14),
        ),
        const SizedBox(height: 8),
        TabBar(
          controller: _tabController,
          labelColor: const Color(0xFF1E244B),
          unselectedLabelColor: Colors.grey,
          indicatorColor: widget.lineColor,
          indicatorWeight: 3,
          tabs: const [
            Tab(text: 'Arribades'),
            Tab(text: 'Parades'),
            Tab(text: 'Puntualitat'),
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
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildArrivalsList() {
    if (widget.lineArrivals.isEmpty) {
      return const Center(
        child: Text(
          'No hi ha pròximes arribades programades.',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }

    return ListView.separated(
      controller: widget.scrollController,
      padding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 8,
      ),
      itemCount: widget.lineArrivals.length,
      separatorBuilder: (_, _) => const Divider(height: 20),
      itemBuilder: (context, index) {
        final arrival = widget.lineArrivals[index];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    arrival.destination,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E244B),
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
                    color: const Color(0xFFD97706)
                        .withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _arrivalMinutesText(arrival),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Color(0xFFD97706),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                if (arrival.originalTime != null)
                  Text(
                    arrival.originalTime!,
                    style: const TextStyle(
                      decoration: TextDecoration.lineThrough,
                      color: Colors.grey,
                      fontSize: 14,
                    ),
                  ),
                Text(
                  'Arribada: ${arrival.scheduledTime}',
                  style: TextStyle(
                    color: Colors.grey[700],
                    fontSize: 14,
                  ),
                ),
                if (!widget.isBus &&
                    arrival.platform?.isNotEmpty == true)
                  Text(
                    '· ${arrival.platform}',
                    style: TextStyle(
                      color: Colors.grey[600],
                      fontSize: 14,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  arrival.isConfirmedByUsers
                      ? Icons.check_circle
                      : Icons.access_time,
                  size: 14,
                  color: arrival.isConfirmedByUsers
                      ? Colors.green
                      : Colors.grey,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    arrival.isConfirmedByUsers
                        ? 'Confirmat per ${arrival.confirmedUserCount} usuaris'
                        : 'Predicció · confiança ${arrival.confidenceLevel}',
                    style: TextStyle(
                      fontSize: 12,
                      color: arrival.isConfirmedByUsers
                          ? Colors.green.shade700
                          : Colors.grey[600],
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildStopsRoute(LineDirection? activeDirection) {
    if (widget.directions.isEmpty || activeDirection == null) {
      return const Center(
        child: Text(
          'No hi ha informació de recorregut disponible.',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 8,
          ),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.grey[200],
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: List.generate(widget.directions.length, (index) {
              final isSelected = _selectedDirectionIndex == index;
              final direction = widget.directions[index];

              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedDirectionIndex = index;
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? widget.lineColor
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Cap a ${direction.destinationName}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: isSelected
                            ? Colors.white
                            : Colors.grey[700],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.builder(
            controller: widget.scrollController,
            padding: const EdgeInsets.symmetric(
              horizontal: 28,
              vertical: 8,
            ),
            itemCount: activeDirection.stopNames.length,
            itemBuilder: (context, index) {
              final stopName = activeDirection.stopNames[index];
              final isCurrentStop =
                  stopName.toLowerCase() ==
                  widget.stop.name.toLowerCase();
              final isFirst = index == 0;
              final isLast =
                  index == activeDirection.stopNames.length - 1;

              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 24,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Positioned(
                            top: isFirst ? 12 : 0,
                            bottom: isLast ? 12 : 0,
                            child: Container(
                              width: 3,
                              color: widget.lineColor,
                            ),
                          ),
                          Container(
                            width: isCurrentStop ? 16 : 10,
                            height: isCurrentStop ? 16 : 10,
                            decoration: BoxDecoration(
                              color: isCurrentStop
                                  ? Colors.white
                                  : widget.lineColor,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: widget.lineColor,
                                width: isCurrentStop ? 4 : 2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                        ),
                        child: Text(
                          stopName,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: isCurrentStop
                                ? FontWeight.bold
                                : FontWeight.w500,
                            color: isCurrentStop
                                ? widget.lineColor
                                : const Color(0xFF1E244B),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPunctualityChart() {
    if (widget.linePunctuality.days.isEmpty) {
      return const Center(
        child: Text(
          'Sense dades de puntualitat.',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }

    return SingleChildScrollView(
      controller: widget.scrollController,
      padding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 24,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: widget.linePunctuality.days.map((day) {
          return Column(
            children: [
              Text(
                '${day.percentage}%',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: 28,
                height: day.percentage * 0.7,
                decoration: BoxDecoration(
                  color: day.isWarning
                      ? const Color(0xFFB45309)
                      : widget.lineColor,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                day.dayLabel,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[700],
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }
}
