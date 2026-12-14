import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/expected_delay.dart';
import 'package:flutter/material.dart';

const _lateColor = Color(0xFF8A4B00);
const _lateColorDark = Color(0xFFF5C27A);

/// Text curt d'un retard previst: «Retard previst: ~3 min»...
String expectedDelayText(ExpectedDelay delay) {
  final minutes = delay.minutes;
  if (minutes > 0) return tr('Retard previst: ~{0} min', [minutes]);
  if (minutes < 0) return tr('Sol avançar-se ~{0} min', [minutes.abs()]);
  return tr('Sol ser puntual');
}

/// Retard previst d'una sortida sense temps real (US #33). Té vora i no fons,
/// a diferència dels retards en directe, perquè es vegi que és una estimació.
/// En tocar-lo explica d'on surt.
class ExpectedDelayChip extends StatelessWidget {
  const ExpectedDelayChip({required this.delay, super.key});

  final ExpectedDelay delay;

  @override
  Widget build(BuildContext context) {
    final color = delay.minutes > 0
        ? (AppTheme.isDark(context) ? _lateColorDark : _lateColor)
        : AppTheme.textSecondaryOf(context);

    return Tooltip(
      message: tr(
        'Calculat amb les últimes {0} sortides d’aquesta línia en aquesta '
        'parada. No és temps real.',
        [delay.sampleSize],
      ),
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(seconds: 4),
      margin: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: color.withValues(alpha: 0.6)),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.history_rounded, size: 13, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                expectedDelayText(delay),
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
