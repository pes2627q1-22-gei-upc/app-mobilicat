import 'package:flutter/material.dart';

import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/routes/model/route_step.dart';

class RouteDetailScreen extends StatelessWidget {
  final List<RouteStep> steps;

  const RouteDetailScreen({
    super.key,
    this.steps = const [],
  });

  @override
  Widget build(BuildContext context) {
    final totalMinutes = steps.fold<int>(
      0,
      (total, step) => total + step.durationMinutes,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detall del trajecte'),
        backgroundColor: AppTheme.primaryDark,
        foregroundColor: Colors.white,
      ),
      body: steps.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.directions_transit_outlined,
                      size: 56,
                      color: AppTheme.primaryDark,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Detall de l’itinerari',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Encara no hi ha passos disponibles per '
                      'aquest trajecte. Quan disposem de les '
                      'instruccions de ruta, es mostraran aquí.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  color: Colors.grey.shade100,
                  child: Row(
                    children: [
                      Icon(
                        Icons.schedule,
                        color: AppTheme.primaryDark,
                        size: 30,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Durada total estimada',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text('$totalMinutes minuts'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: steps.length,
                    itemBuilder: (context, index) {
                      final step = steps[index];

                      return _buildStepTile(
                        step,
                        isLast: index == steps.length - 1,
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildStepTile(
    RouteStep step, {
    required bool isLast,
  }) {
    final icon = _iconForMode(step.mode);
    final color = _colorForMode(step.mode);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: color,
                child: Icon(
                  icon,
                  size: 19,
                  color: Colors.white,
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: Colors.grey.shade300,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.instruction.isNotEmpty
                        ? step.instruction
                        : _labelForMode(step.mode),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  if (step.lineName != null) ...[
                    const SizedBox(height: 4),
                    Text('Línia: ${step.lineName}'),
                  ],
                  if (step.direction != null) ...[
                    const SizedBox(height: 4),
                    Text('Direcció: ${step.direction}'),
                  ],
                  const SizedBox(height: 4),
                  Text('${step.durationMinutes} min'),
                  if (step.numStops != null)
                    Text('${step.numStops} parades'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _iconForMode(String mode) {
    switch (mode.toUpperCase()) {
      case 'WALK':
        return Icons.directions_walk;
      case 'SUBWAY':
        return Icons.subway;
      case 'BUS':
        return Icons.directions_bus;
      case 'TRAIN':
        return Icons.train;
      default:
        return Icons.directions_transit;
    }
  }

  Color _colorForMode(String mode) {
    switch (mode.toUpperCase()) {
      case 'WALK':
        return Colors.grey;
      case 'SUBWAY':
        return Colors.green;
      case 'BUS':
        return Colors.blue;
      case 'TRAIN':
        return Colors.orange;
      default:
        return AppTheme.primaryDark;
    }
  }

  String _labelForMode(String mode) {
    switch (mode.toUpperCase()) {
      case 'WALK':
        return 'Caminar';
      case 'SUBWAY':
        return 'Metro';
      case 'BUS':
        return 'Autobús';
      case 'TRAIN':
        return 'Tren';
      default:
        return 'Transport públic';
    }
  }
}