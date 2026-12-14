import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/home/widgets/route_options_sheet.dart';
import 'package:app_mobilicat/features/routes/model/arrival_estimate.dart';
import 'package:app_mobilicat/features/routes/model/route_reliability.dart';
import 'package:app_mobilicat/features/routes/widgets/route_reliability_indicator.dart';
import 'package:flutter/material.dart';

/// «Arribes 8 min abans», «Arribes 3 min tard», «Transbord just»...
String arrivalEstimateLabel(ArrivalEstimate estimate) {
  final margin = estimate.margin;
  if (margin.isNegative) {
    // Els minuts de retard s'arrodoneixen amunt i els que sobren, avall.
    return tr('Arribes {0} tard', [
      RouteOptionsSheet.formatDuration(margin.abs()),
    ]);
  }
  switch (estimate.transferRisk) {
    case TransferRisk.missed:
      return tr('Pots perdre un transbord');
    case TransferRisk.tight:
      return tr('Transbord just');
    case TransferRisk.none:
      return margin.inMinutes == 0
          ? tr('Arribes just a l’hora')
          : tr('Arribes {0} abans', [
              RouteOptionsSheet.formatDuration(
                Duration(minutes: margin.inMinutes),
              ),
            ]);
  }
}

IconData _iconOf(ArrivalLevel level) => switch (level) {
  ArrivalLevel.onTime => Icons.check_circle_rounded,
  ArrivalLevel.atRisk => Icons.error_rounded,
  ArrivalLevel.late => Icons.cancel_rounded,
};

/// Verd, taronja o vermell, els mateixos que els de la fiabilitat.
Color _colorOf(BuildContext context, ArrivalLevel level) =>
    reliabilityColorOf(context, switch (level) {
      ArrivalLevel.onTime => ReliabilityLevel.high,
      ArrivalLevel.atRisk => ReliabilityLevel.medium,
      ArrivalLevel.late => ReliabilityLevel.low,
    });

/// «Arribaré a temps?» en una etiqueta (US #29). Es llegeix pel text i la
/// icona, no només pel color.
class ArrivalEstimateChip extends StatelessWidget {
  const ArrivalEstimateChip({required this.estimate, super.key});

  final ArrivalEstimate estimate;

  @override
  Widget build(BuildContext context) {
    final color = _colorOf(context, estimate.level);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_iconOf(estimate.level), size: 15, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              arrivalEstimateLabel(estimate),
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

/// La mateixa etiqueta amb les hores i, si cal, el motiu. Per al detall.
class ArrivalEstimateCard extends StatelessWidget {
  const ArrivalEstimateCard({required this.estimate, super.key});

  final ArrivalEstimate estimate;

  @override
  Widget build(BuildContext context) {
    final reason = switch (estimate.transferRisk) {
      TransferRisk.none => null,
      TransferRisk.tight => tr('Tens poc marge per fer un transbord.'),
      TransferRisk.missed => tr(
        'Amb el retard habitual, podries perdre un transbord i arribar més '
        'tard.',
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.backgroundOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ArrivalEstimateChip(estimate: estimate),
          const SizedBox(height: 8),
          Text(
            tr('Arribada estimada a les {0}. Vols arribar a les {1}.', [
              formatDepartureTime(estimate.estimatedArrival),
              formatDepartureTime(estimate.target),
            ]),
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.textPrimaryOf(context),
            ),
          ),
          if (reason != null) ...[
            const SizedBox(height: 4),
            Text(
              reason,
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondaryOf(context),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
