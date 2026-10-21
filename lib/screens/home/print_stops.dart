import 'dart:async';

import 'package:app_mobilicat/core/models/stop_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class PrintStops extends StatefulWidget {
  final List<Stop> stops;
  final void Function(Stop)? onStopTap;

  const PrintStops({
    required this.stops,
    super.key,
    this.onStopTap,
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
      // Rodalies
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

      // Metro
      case 'L1':
        return const Color(0xFFE02B28);
      case 'L3':
        return const Color(0xFF32AC44);
      case 'L5':
        return const Color(0xFF00A3E0);

      // Tram
      case 'T4':
      case 'T5':
      case 'T6':
        return const Color(0xFF00A88F);

      // Bus
      case 'H12':
      case 'V15':
      case '59':
        return const Color(0xFF005CA9);

      default:
        return const Color(0xFF2B3A67);
    }
  }

  void _showStopDetails(BuildContext context, Stop stop) {
    String? selectedLine;

    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (context) {
          final transportType = stop.transportType.toLowerCase();
          final isBike = transportType == 'bicycle';
          final isBus = transportType == 'bus';

          return StatefulBuilder(
            builder: (BuildContext context, StateSetter setModalState) {
              final filteredArrivals = selectedLine == null
                  ? stop.arrivals
                  : stop.arrivals.where((a) => a.line.toUpperCase() == selectedLine!.toUpperCase()).toList();

              return SizedBox(
                height: MediaQuery.of(context).size.height * 0.85,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header: Botó Enrere, Nom i Favorit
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

                      // Operador i Zona
                      Center(
                        child: Text(
                          '${stop.operatorName} · ${stop.zone}',
                          style: TextStyle(color: Colors.grey[600], fontSize: 14),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Selector de Línies
                      if (!isBike)
                        Center(
                          child: Wrap(
                            spacing: 8.0,
                            runSpacing: 6.0,
                            alignment: WrapAlignment.center,
                            children: stop.lines.map((line) {
                              final isSelected = selectedLine?.toUpperCase() == line.toUpperCase();
                              final lineColor = _getLineColor(line);

                              return GestureDetector(
                                onTap: () {
                                  setModalState(() {
                                    if (isSelected) {
                                      selectedLine = null;
                                    } else {
                                      selectedLine = line;
                                    }
                                  });
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: isSelected ? lineColor : lineColor.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: lineColor,
                                      width: isSelected ? 2 : 1,
                                    ),
                                  ),
                                  child: Text(
                                    line,
                                    style: TextStyle(
                                      color: isSelected ? Colors.white : lineColor,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      const SizedBox(height: 20),

                      // Contingut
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
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Pròximes arribades',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1E244B),
                                      ),
                                    ),
                                    if (selectedLine != null)
                                      TextButton(
                                        onPressed: () {
                                          setModalState(() {
                                            selectedLine = null;
                                          });
                                        },
                                        child: const Text('Mostra totes', style: TextStyle(fontSize: 12)),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                if (filteredArrivals.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 12.0),
                                    child: Text(
                                      'No hi ha arribades programades per a aquesta línia.',
                                      style: TextStyle(color: Colors.grey),
                                    ),
                                  )
                                else
                                  ListView.separated(
                                    shrinkWrap: true,
                                    physics: const NeverScrollableScrollPhysics(),
                                    itemCount: filteredArrivals.length,
                                    separatorBuilder: (context, index) => const Divider(height: 32),
                                    itemBuilder: (context, index) {
                                      final arrival = filteredArrivals[index];
                                      final lineColor = _getLineColor(arrival.line);

                                      // Cerquem la puntualitat específica d'aquesta línia
                                      final linePunctuality = stop.linePunctualityList.firstWhere(
                                        (p) => p.line.toUpperCase() == arrival.line.toUpperCase(),
                                        orElse: () => LinePunctuality(line: arrival.line, days: []),
                                      );

                                      return Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          // Targeta d'Arribada
                                          Row(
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
                                                          arrival.scheduledTime,
                                                          style: const TextStyle(
                                                            fontWeight: FontWeight.bold,
                                                            fontSize: 15,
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
                                                              ? 'Confirmat per ${arrival.confirmedUserCount} usuaris · confiança alta'
                                                              : 'Predicció · confiança ${arrival.confidenceLevel}',
                                                          style: TextStyle(
                                                            fontSize: 12,
                                                            color: arrival.isConfirmedByUsers ? Colors.green.shade700 : Colors.grey[600],
                                                            fontWeight: arrival.isConfirmedByUsers ? FontWeight.w600 : FontWeight.normal,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),

                                          // Gràfic de Puntualitat de la Línia
                                          if (linePunctuality.days.isNotEmpty) ...[
                                            const SizedBox(height: 16),
                                            const Text(
                                              'Puntualitat última setmana',
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF1E244B),
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                                              crossAxisAlignment: CrossAxisAlignment.end,
                                              children: linePunctuality.days.map((p) {
                                                return Column(
                                                  children: [
                                                    Text(
                                                      '${p.percentage}%',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        color: Colors.grey[600],
                                                        fontWeight: FontWeight.w500,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Container(
                                                      width: 24,
                                                      height: (p.percentage * 0.5), // Escala adaptada
                                                      decoration: BoxDecoration(
                                                        color: p.isWarning ? const Color(0xFFB45309) : lineColor,
                                                        borderRadius: BorderRadius.circular(4),
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      p.dayLabel,
                                                      style: TextStyle(fontSize: 11, color: Colors.grey[700]),
                                                    ),
                                                  ],
                                                );
                                              }).toList(),
                                            ),
                                          ],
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

                      // Botó Desactivat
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