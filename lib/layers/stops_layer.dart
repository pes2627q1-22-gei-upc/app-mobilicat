import 'dart:async';

import 'package:app_mobilicat/models/route_leg.dart';
import 'package:app_mobilicat/models/stop_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class PrintStops extends StatefulWidget {
  final List<Stop> stops;
  final void Function(Stop)? onStopTap;
  final void Function(RouteLeg lineLeg, String lineName, List<LatLng> stopPoints)? onLineTap;
  final VoidCallback? onClearRoute; // Callback per esborrar la ruta al sortir

  const PrintStops({
    required this.stops,
    super.key,
    this.onStopTap,
    this.onLineTap,
    this.onClearRoute,
  });

  @override
  State<PrintStops> createState() => _PrintStopsState();
}

class _PrintStopsState extends State<PrintStops> {
  IconData _getTransportIcon(String type) {
    switch (type.toLowerCase()) {
      case 'metro':
        return Icons.subway;
      case 'train':
        return Icons.directions_railway;
      case 'tram':
        return Icons.tram;
      case 'bicycle':
        return Icons.directions_bike;
      case 'bus':
      default:
        return Icons.directions_bus;
    }
  }

  Color _getTransportColor(String type) {
    switch (type.toLowerCase()) {
      case 'metro':
        return Colors.redAccent;
      case 'train':
        return const Color(0xFF2B3A67);
      case 'tram':
        return Colors.green;
      case 'bicycle':
        return Colors.red;
      case 'bus':
      default:
        return Colors.blue;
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

  // Desplegable de Detall de la Línia
  void _showLineDetailModal(BuildContext context, Stop stop, String lineName) {
    final lineColor = _getLineColor(lineName);
    final transportType = stop.transportType.toLowerCase();
    final isBus = transportType == 'bus';

    final lineArrivals = stop.arrivals
        .where((a) => a.line.toUpperCase() == lineName.toUpperCase())
        .take(5)
        .toList();

    final linePunctuality = stop.linePunctualityList.firstWhere(
      (p) => p.line.toUpperCase() == lineName.toUpperCase(),
      orElse: () => LinePunctuality(line: lineName, days: []),
    );

    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        barrierColor: Colors.transparent,
        backgroundColor: Colors.transparent,
        builder: (context) {
          return DraggableScrollableSheet(
            initialChildSize: 0.32,
            minChildSize: 0.15,
            maxChildSize: 0.80,
            builder: (context, scrollController) {
              return Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.12),
                      blurRadius: 8,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
                  children: [
                    // 2. Eliminada la fletxa cap amunt, només es manté la barra gris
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

                    // Capçalera de la Línia
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // 1 & 3. Al retrocedir, esborrem la ruta i tornem al menú de la parada
                        IconButton(
                          icon: const Icon(Icons.arrow_back_ios, size: 20),
                          onPressed: () {
                            widget.onClearRoute?.call(); // Esborra la ruta del mapa
                            Navigator.pop(context);      // Tanca el detall de línia
                            _showStopDetails(context, stop); // Obre el detall de la parada
                          },
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          decoration: BoxDecoration(
                            color: lineColor,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            lineName,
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
                    Center(
                      child: Text(
                        stop.name,
                        style: TextStyle(color: Colors.grey[600], fontSize: 14),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Pròximes Arribades
                    Text(
                      'Pròximes arribades (${lineArrivals.length})',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E244B),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (lineArrivals.isEmpty)
                      const Text(
                        'No hi ha pròximes arribades programades.',
                        style: TextStyle(color: Colors.grey),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: lineArrivals.length,
                        separatorBuilder: (context, index) => const Divider(height: 20),
                        itemBuilder: (context, index) {
                          final arrival = lineArrivals[index];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    arrival.destination,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1E244B),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFD97706).withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      arrival.minutesLeft > 0 ? 'en ${arrival.minutesLeft} min' : 'Imminent',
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
                              Row(
                                children: [
                                  if (arrival.originalTime != null) ...[
                                    Text(
                                      arrival.originalTime!,
                                      style: const TextStyle(
                                        decoration: TextDecoration.lineThrough,
                                        color: Colors.grey,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Text(
                                    'Arribada: ${arrival.scheduledTime}',
                                    style: TextStyle(color: Colors.grey[700], fontSize: 14),
                                  ),
                                  if (!isBus && arrival.platform.isNotEmpty)
                                    Text(
                                      ' · ${arrival.platform}',
                                      style: TextStyle(color: Colors.grey[600], fontSize: 14),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(
                                    arrival.isConfirmedByUsers ? Icons.check_circle : Icons.access_time,
                                    size: 14,
                                    color: arrival.isConfirmedByUsers ? Colors.green : Colors.grey,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    arrival.isConfirmedByUsers
                                        ? 'Confirmat per ${arrival.confirmedUserCount} usuaris'
                                        : 'Predicció · confiança ${arrival.confidenceLevel}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: arrival.isConfirmedByUsers ? Colors.green.shade700 : Colors.grey[600],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      ),

                    const SizedBox(height: 28),

                    // Puntualitat
                    if (linePunctuality.days.isNotEmpty) ...[
                      const Text(
                        'Puntualitat última setmana',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E244B),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: linePunctuality.days.map((p) {
                          return Column(
                            children: [
                              Text(
                                '${p.percentage}%',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                width: 28,
                                height: (p.percentage * 0.7),
                                decoration: BoxDecoration(
                                  color: p.isWarning ? const Color(0xFFB45309) : lineColor,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                p.dayLabel,
                                style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ).then((_) {
        // En cas que l'usuari tanqui el desplegable fent glissada cap a baix
        widget.onClearRoute?.call();
      }),
    );
  }

  // Desplegable general de la parada
  void _showStopDetails(BuildContext context, Stop stop) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        barrierColor: Colors.transparent,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (context) {
          final transportType = stop.transportType.toLowerCase();
          final isBike = transportType == 'bicycle';
          final isBus = transportType == 'bus';
          final displayArrivals = stop.arrivals.take(5).toList();

          return SizedBox(
            height: MediaQuery.of(context).size.height * 0.85,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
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
                          stop.isFavorite ? Icons.star : Icons.star_border,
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
                      '${stop.operatorName} · ${stop.zone}',
                      style: TextStyle(color: Colors.grey[600], fontSize: 14),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!isBike)
                    Center(
                      child: Wrap(
                        spacing: 8.0,
                        runSpacing: 6.0,
                        alignment: WrapAlignment.center,
                        children: stop.lines.map((line) {
                          final lineColor = _getLineColor(line);

                          return GestureDetector(
                            onTap: () {
                              if (stop.lineStopPoints.containsKey(line)) {
                                final stopPoints = stop.lineStopPoints[line]!;
                                String mode = 'SUBWAY';
                                if (isBus) mode = 'BUS';
                                else if (transportType == 'train') mode = 'RAIL';
                                else if (transportType == 'tram') mode = 'TRAM';

                                widget.onLineTap?.call(
                                  RouteLeg(mode: mode, points: stopPoints),
                                  line,
                                  stopPoints,
                                );
                              }

                              Navigator.pop(context);
                              _showLineDetailModal(context, stop, line);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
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
                                  const Icon(Icons.chevron_right, color: Colors.white, size: 16),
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
                                        const Icon(Icons.directions_bike, color: Colors.green, size: 28),
                                        const SizedBox(height: 6),
                                        Text(
                                          '${stop.availableBikes ?? 0}',
                                          style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.green,
                                          ),
                                        ),
                                        const Text('Bicis disponibles', style: TextStyle(fontSize: 12)),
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
                                        const Icon(Icons.local_parking, color: Colors.blue, size: 28),
                                        const SizedBox(height: 6),
                                        Text(
                                          '${stop.availableDocks ?? 0}',
                                          style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.blue,
                                          ),
                                        ),
                                        const Text('Ancoratges lliures', style: TextStyle(fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ] else ...[
                            Text(
                              'Pròximes arribades (fins a ${displayArrivals.length})',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1E244B),
                              ),
                            ),
                            const SizedBox(height: 12),
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: displayArrivals.length,
                              separatorBuilder: (context, index) => const Divider(height: 24),
                              itemBuilder: (context, index) {
                                final arrival = displayArrivals[index];
                                final lineColor = _getLineColor(arrival.line);

                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            arrival.destination,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF1E244B),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              if (arrival.originalTime != null) ...[
                                                Text(
                                                  arrival.originalTime!,
                                                  style: const TextStyle(
                                                    decoration: TextDecoration.lineThrough,
                                                    color: Colors.grey,
                                                    fontSize: 14,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                              ],
                                              Text(
                                                'en ${arrival.minutesLeft} min (${arrival.scheduledTime})',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                  color: Color(0xFFD97706),
                                                ),
                                              ),
                                              if (!isBus && arrival.platform.isNotEmpty)
                                                Text(
                                                  ' · ${arrival.platform}',
                                                  style: TextStyle(color: Colors.grey[600], fontSize: 14),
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
              _showStopDetails(context, stop);
            },
            child: Container(
              decoration: BoxDecoration(
                color: transportColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.25),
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