import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:flutter/material.dart';

const _lateColor = Color(0xFFD62C2C);
const _earlyColor = Color(0xFF1C7ED6);
const _onTimeColor = Color(0xFF22A35A);
const _scheduledColor = Color(0xFF6C6C80);
const _timeColor = Color(0xFF1E244B);

/// Hora en format HH:mm, en l'hora local del dispositiu.
String formatDepartureTime(DateTime time) {
  final local = time.toLocal();
  final hours = local.hour.toString().padLeft(2, '0');
  final minutes = local.minute.toString().padLeft(2, '0');
  return '$hours:$minutes';
}

/// Temps que falta per a una sortida: "Ara", "En 4 min"...
String departureCountdownText(LineArrival arrival, [DateTime? now]) {
  if (arrival.status == DepartureStatus.cancelled) return 'Cancel·lat';
  if (arrival.status == DepartureStatus.skipped) return 'No para';

  final minutes = arrival.minutesLeft(now);
  if (minutes == null) return 'Hora no disponible';
  if (minutes <= 0) return 'Ara';
  return 'En $minutes min';
}

/// Hora d'una sortida amb la diferència entre el temps real i l'horari
/// teòric: hora teòrica ratllada si no coincideix, hora real, i una etiqueta
/// amb el retard ("+3 min"), l'avançament, "Puntual" o "Horari previst" quan
/// l'operador no dona temps real.
class DepartureTimeInfo extends StatelessWidget {
  const DepartureTimeInfo({
    required this.arrival,
    super.key,
    this.showCountdown = true,
    this.showPlatform = true,
  });

  final LineArrival arrival;
  final bool showCountdown;
  final bool showPlatform;

  @override
  Widget build(BuildContext context) {
    final scheduled = arrival.scheduledTime;
    final effective = arrival.effectiveTime;
    final delay = arrival.delayMinutes;
    final platform = arrival.platform;

    final children = <Widget>[];

    switch (arrival.status) {
      case DepartureStatus.cancelled:
        if (scheduled != null) children.add(_struck(scheduled));
        children.add(const _StatusChip(text: 'Cancel·lat', color: _lateColor));
      case DepartureStatus.skipped:
        if (scheduled != null) children.add(_struck(scheduled));
        children.add(
          const _StatusChip(
            text: 'No para en aquesta parada',
            color: _scheduledColor,
          ),
        );
      case DepartureStatus.scheduled:
        // Hora teòrica ratllada només si el temps real la canvia.
        if (delay != null && delay != 0 && scheduled != null) {
          children.add(_struck(scheduled));
        }
        if (effective != null) {
          children.add(
            Text(
              formatDepartureTime(effective),
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: _timeColor,
              ),
            ),
          );
        }
        if (showCountdown) {
          children.add(
            Text(
              departureCountdownText(arrival).toLowerCase(),
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: Color(0xFFD97706),
              ),
            ),
          );
        }
        children.add(_delayChip(delay));
    }

    if (showPlatform && platform != null && platform.isNotEmpty) {
      children.add(
        Text(
          '· Via $platform',
          style: TextStyle(color: Colors.grey[600], fontSize: 14),
        ),
      );
    }

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: children,
    );
  }

  Widget _struck(DateTime time) {
    return Text(
      formatDepartureTime(time),
      style: const TextStyle(
        decoration: TextDecoration.lineThrough,
        color: Colors.grey,
        fontSize: 14,
      ),
    );
  }

  Widget _delayChip(int? delay) {
    if (!arrival.isRealtime || delay == null) {
      return const _StatusChip(
        text: 'Horari previst',
        color: _scheduledColor,
        icon: Icons.schedule_rounded,
      );
    }
    if (delay > 0) {
      return _StatusChip(text: '+$delay min', color: _lateColor);
    }
    if (delay < 0) {
      return _StatusChip(
        text: '${delay.abs()} min avançat',
        color: _earlyColor,
      );
    }
    return const _StatusChip(
      text: 'Puntual',
      color: _onTimeColor,
      icon: Icons.sensors_rounded,
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.text, required this.color, this.icon});

  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
