import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/routes/model/route_reliability.dart';
import 'package:flutter/material.dart';

/// «Fiabilitat alta», «Fiabilitat mitjana» o «Fiabilitat baixa».
String reliabilityLabel(ReliabilityLevel level) => switch (level) {
  ReliabilityLevel.high => tr('Fiabilitat alta'),
  ReliabilityLevel.medium => tr('Fiabilitat mitjana'),
  ReliabilityLevel.low => tr('Fiabilitat baixa'),
};

IconData _iconOf(ReliabilityLevel level) => switch (level) {
  ReliabilityLevel.high => Icons.gpp_good_rounded,
  ReliabilityLevel.medium => Icons.gpp_maybe_rounded,
  ReliabilityLevel.low => Icons.gpp_bad_rounded,
};

/// Verd, taronja o vermell segons el nivell i el mode (clar o fosc).
Color reliabilityColorOf(BuildContext context, ReliabilityLevel level) {
  final isDark = AppTheme.isDark(context);
  return switch (level) {
    ReliabilityLevel.high =>
      isDark ? const Color(0xFF85D6A0) : const Color(0xFF1B6B3A),
    ReliabilityLevel.medium =>
      isDark ? const Color(0xFFF5C27A) : const Color(0xFF8A4B00),
    ReliabilityLevel.low =>
      isDark ? const Color(0xFFF2A3A3) : const Color(0xFFA3262A),
  };
}

/// Text d'un factor, o null si no s'aplica a la ruta (el marge d'una ruta
/// sense transbords).
String? reliabilityFactorText(ReliabilityFactor factor) {
  final value = factor.value;
  return switch (factor.type) {
    ReliabilityFactorType.punctuality =>
      value == null
          ? tr('Encara no hi ha prou dades de puntualitat')
          : tr('{0} % de sortides puntuals', [value]),
    ReliabilityFactorType.transfers => switch (value) {
      null => null,
      0 => tr('Sense transbords'),
      1 => tr('1 transbord'),
      _ => tr('{0} transbords', [value]),
    },
    ReliabilityFactorType.transferMargin =>
      value == null
          ? null
          : value < 60
          ? tr('Menys d’1 min de marge per fer transbord')
          : tr('{0} min de marge per fer transbord', [value ~/ 60]),
    ReliabilityFactorType.incidents => switch (value) {
      null => null,
      0 => tr('Cap incidència que afecti el trajecte'),
      1 => tr('1 incidència que afecta el trajecte'),
      _ => tr('{0} incidències que afecten el trajecte', [value]),
    },
  };
}

IconData _factorIcon(ReliabilityFactorType type) => switch (type) {
  ReliabilityFactorType.punctuality => Icons.schedule_rounded,
  ReliabilityFactorType.transfers => Icons.transfer_within_a_station_rounded,
  ReliabilityFactorType.transferMargin => Icons.hourglass_bottom_rounded,
  ReliabilityFactorType.incidents => Icons.warning_amber_rounded,
};

/// Fiabilitat d'una ruta en una etiqueta (US #34). El nivell es llegeix pel
/// text i la icona, no només pel color.
class ReliabilityChip extends StatelessWidget {
  const ReliabilityChip({required this.level, super.key});

  final ReliabilityLevel level;

  @override
  Widget build(BuildContext context) {
    final color = reliabilityColorOf(context, level);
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
              reliabilityLabel(level),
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

/// Fiabilitat d'una ruta amb la puntuació. En tocar-la, explica els factors i
/// quants punts resta cadascun.
class ReliabilityCard extends StatefulWidget {
  const ReliabilityCard({required this.reliability, super.key});

  final RouteReliability reliability;

  @override
  State<ReliabilityCard> createState() => _ReliabilityCardState();
}

class _ReliabilityCardState extends State<ReliabilityCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final reliability = widget.reliability;
    final score = reliability.score;
    final rows = [
      for (final factor in reliability.factors)
        if (reliabilityFactorText(factor) case final text?)
          _FactorRow(factor: factor, text: text),
    ];

    return Material(
      color: AppTheme.backgroundOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: AppTheme.borderOf(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _expanded,
            child: InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: ReliabilityChip(level: reliability.level),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$score/100',
                      semanticsLabel: tr('{0} punts de 100', [score]),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimaryOf(context),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      color: AppTheme.textSecondaryOf(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...rows,
                  const SizedBox(height: 8),
                  Text(
                    tr(
                      'És una estimació de si la ruta anirà com està '
                      'prevista.',
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textMutedOf(context),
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

class _FactorRow extends StatelessWidget {
  const _FactorRow({required this.factor, required this.text});

  final ReliabilityFactor factor;
  final String text;

  @override
  Widget build(BuildContext context) {
    final penalty = factor.penalty;
    final percentage = factor.type == ReliabilityFactorType.punctuality
        ? factor.value
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            _factorIcon(factor.type),
            size: 18,
            color: AppTheme.textSecondaryOf(context),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.textPrimaryOf(context),
                  ),
                ),
                if (percentage != null) ...[
                  const SizedBox(height: 5),
                  // El text ja diu el percentatge als lectors de pantalla.
                  ExcludeSemantics(
                    child: LinearProgressIndicator(
                      value: percentage / 100,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(3),
                      color: AppTheme.primaryOf(context),
                      backgroundColor: AppTheme.borderOf(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (penalty > 0) ...[
            const SizedBox(width: 8),
            Text(
              '−$penalty',
              semanticsLabel: tr('resta {0} punts', [penalty]),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.textSecondaryOf(context),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
