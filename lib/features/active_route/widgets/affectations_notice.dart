import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/active_route/model/active_route.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/material.dart';

/// Colors dels avisos de la ruta activa, en mode clar i fosc.
Color affectationColorOf(BuildContext context) => AppTheme.isDark(context)
    ? const Color(0xFFF5C27A)
    : const Color(0xFF8A4B00);

Color affectationBackgroundOf(BuildContext context) => AppTheme.isDark(context)
    ? const Color(0xFF3D2E17)
    : const Color(0xFFFFF1DC);

/// Text del botó que obre l'alternativa (#308).
String alternativeLabel(Itinerary alternative) => tr(
  'Veure alternativa (arribes a les {0})',
  [formatDepartureTime(alternative.endTime)],
);

/// Tot el que afecta la ruta activa, amb el text de cada avís. Va al detall
/// de l'itinerari.
class AffectationsNotice extends StatelessWidget {
  const AffectationsNotice({
    required this.affectations,
    super.key,
    this.action,
  });

  final List<RouteAffectation> affectations;

  /// Botó de sota, p. ex. el de veure una alternativa.
  final Widget? action;

  static const int _maxLines = 4;

  @override
  Widget build(BuildContext context) {
    final color = affectationColorOf(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: affectationBackgroundOf(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          for (final affectation in affectations)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(affectation.type.icon, size: 20, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        affectation.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                      if (affectation.description case final text?)
                        Text(
                          text,
                          maxLines: _maxLines,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppTheme.textPrimaryOf(context),
                          ),
                        ),
                      if (!affectation.isConfirmed)
                        Text(
                          tr('Informat per un usuari, sense confirmar.'),
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondaryOf(context),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ?action,
        ],
      ),
    );
  }
}
