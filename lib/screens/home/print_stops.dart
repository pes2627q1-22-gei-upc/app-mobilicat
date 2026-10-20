import 'dart:async';

import 'package:app_mobilicat/core/models/stop_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class PrintStops extends StatelessWidget {
  final List<Stop> stops;
  final void Function(Stop)? onStopTap;

  const PrintStops({
    required this.stops,
    super.key,
    this.onStopTap,
  });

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
        return Colors.purple;
      case 'train':
        return Colors.orange;
      case 'tram':
        return Colors.green;
      case 'bicycle':
        return Colors.red;
      case 'bus':
      default:
        return Colors.blue;
    }
  }

  Color _getOperatorColor(String operatorName) {
    switch (operatorName.toUpperCase()) {
      case 'TMB':
        return Colors.red.shade700;
      case 'FGC':
        return Colors.orange.shade800;
      case 'RODALIES':
        return Colors.blue.shade900;
      case 'BICING':
        return Colors.red.shade900;
      case 'AMBICI':
        return Colors.purple.shade700;
      default:
        return Colors.grey.shade700;
    }
  }

  void _showStopDetails(BuildContext context, Stop stop) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (context) {
          final isBike = stop.transportType.toLowerCase() == 'bicycle';
          final halfScreenHeight = MediaQuery.of(context).size.height * 0.5;

          return SizedBox(
            height: halfScreenHeight,
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header (Icon, Name, Operator Badge & Code)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        backgroundColor: _getTransportColor(stop.transportType),
                        child: Icon(
                          _getTransportIcon(stop.transportType),
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              stop.name,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _getOperatorColor(stop.operatorName),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    stop.operatorName,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Code: ${stop.id}',
                                  style: TextStyle(
                                    color: Colors.grey[600],
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Section 1: Available Lines Chips
                  const Text(
                    'Available Lines:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6.0,
                    runSpacing: 4.0,
                    children: stop.lines.map((line) {
                      return Chip(
                        label: Text(
                          line,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        backgroundColor: _getTransportColor(stop.transportType),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                      );
                    }).toList(),
                  ),
                  const Divider(height: 24),

                  // Section 2: Real-time arrivals or Bike availability
                  Expanded(
                    child: SingleChildScrollView(
                      child: isBike
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Station Availability:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: Colors.green.shade50,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: Colors.green.shade200),
                                        ),
                                        child: Column(
                                          children: [
                                            const Icon(Icons.directions_bike, color: Colors.green),
                                            const SizedBox(height: 4),
                                            Text(
                                              '${stop.availableBikes ?? 0}',
                                              style: const TextStyle(
                                                fontSize: 20,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.green,
                                              ),
                                            ),
                                            const Text('Bikes Available', style: TextStyle(fontSize: 12)),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: Colors.blue.shade50,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: Colors.blue.shade200),
                                        ),
                                        child: Column(
                                          children: [
                                            const Icon(Icons.local_parking, color: Colors.blue),
                                            const SizedBox(height: 4),
                                            Text(
                                              '${stop.availableDocks ?? 0}',
                                              style: const TextStyle(
                                                fontSize: 20,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.blue,
                                              ),
                                            ),
                                            const Text('Docks Free', style: TextStyle(fontSize: 12)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Next Arrivals:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                if (stop.arrivals.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 8.0),
                                    child: Text('No upcoming arrival data available.'),
                                  )
                                else
                                  Column(
                                    children: stop.arrivals.map((arrival) {
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 6.0),
                                        child: Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: _getTransportColor(stop.transportType),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                arrival.line,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Text(
                                                'Direction ${arrival.destination}',
                                                style: const TextStyle(fontWeight: FontWeight.w500),
                                              ),
                                            ),
                                            Text(
                                              arrival.minutes <= 0
                                                  ? 'Approaching'
                                                  : '${arrival.minutes} min',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: arrival.minutes <= 2
                                                    ? Colors.green.shade700
                                                    : Colors.black87,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }).toList(),
                                  ),
                              ],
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
      markers: stops.map((stop) {
        final transportColor = _getTransportColor(stop.transportType);

        return Marker(
          point: LatLng(stop.latitude, stop.longitude),
          width: 36,
          height: 36,
          child: GestureDetector(
            onTap: () {
              onStopTap?.call(stop);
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