import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/routes/model/route_congestion.dart';
import 'package:flutter/material.dart';

/// «Possible aglomeració» o «Aglomeració prevista»; null si no cal avisar.
String? congestionLabel(CongestionLevel? level) => switch (level) {
  CongestionLevel.high => tr('Aglomeració prevista'),
  CongestionLevel.medium => tr('Possible aglomeració'),
  CongestionLevel.low || null => null,
};

IconData _iconOf(CongestionLevel level) =>
    level == CongestionLevel.high ? Icons.groups_rounded : Icons.group_rounded;

Color _colorOf(BuildContext context, CongestionLevel level) {
  final isDark = AppTheme.isDark(context);
  return level == CongestionLevel.high
      ? (isDark ? const Color(0xFFF2A3A3) : const Color(0xFFA3262A))
      : (isDark ? const Color(0xFFF5C27A) : const Color(0xFF8A4B00));
}

/// Avís d'aglomeració d'una opció d'itinerari (#302). No ocupa espai si no
/// se n'espera. El nivell es llegeix pel text, no només pel color.
class CongestionChip extends StatelessWidget {
  const CongestionChip({required this.level, super.key});

  final CongestionLevel level;

  @override
  Widget build(BuildContext context) {
    final label = congestionLabel(level);
    if (label == null) return const SizedBox.shrink();
    final color = _colorOf(context, level);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_iconOf(level), size: 15, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Avís d'aglomeració al detall de la ruta, amb les parades afectades.
class CongestionNotice extends StatelessWidget {
  const CongestionNotice({required this.level, required this.stops, super.key});

  final CongestionLevel level;
  final List<CrowdedStop> stops;

  static String _stopText(CrowdedStop stop) =>
      switch (stop.congestion.eventsCount) {
        <= 0 => stop.name,
        1 => tr('{0}: 1 esdeveniment a prop', [stop.name]),
        final count => tr('{0}: {1} esdeveniments a prop', [stop.name, count]),
      };

  @override
  Widget build(BuildContext context) {
    final label = congestionLabel(level);
    if (label == null) return const SizedBox.shrink();
    final color = _colorOf(context, level);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_iconOf(level), color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontWeight: FontWeight.w700, color: color),
                ),
                for (final stop in stops)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      _stopText(stop),
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.textPrimaryOf(context),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
