import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/material.dart';

/// Iconografia de les rutes multimodals, bici + transport públic (US #21,
/// #109). Els colors i les icones de cada mitjà són a [LegMode].

/// Marcador d'on s'agafa ([dropOff] fals) o es deixa la bici, al mapa i al
/// detall: cercle del color del mitjà amb la bici, o blanc amb la «P»
/// d'aparcament en deixar una bici compartida.
class BikeStopMarker extends StatelessWidget {
  const BikeStopMarker({required this.mode, this.dropOff = false, super.key});

  final LegMode mode;
  final bool dropOff;

  @override
  Widget build(BuildContext context) {
    final color = mode.color;
    return Semantics(
      label: dropOff ? tr('Deixa la bici') : tr('Agafa la bici'),
      child: Container(
        decoration: BoxDecoration(
          color: dropOff ? Colors.white : color,
          shape: BoxShape.circle,
          border: Border.all(color: dropOff ? color : Colors.white, width: 2.5),
          boxShadow: AppTheme.softShadow,
        ),
        alignment: Alignment.center,
        child: Icon(
          dropOff ? Icons.local_parking_rounded : mode.icon,
          size: 16,
          color: dropOff ? color : Colors.white,
        ),
      ),
    );
  }
}

/// Icona d'un mitjà en una càpsula del seu color, p. ex. als resums
/// d'itinerari (com `LineBadge`, però per als trams sense línia).
class LegModeChip extends StatelessWidget {
  const LegModeChip({required this.mode, super.key});

  final LegMode mode;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: mode.label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: mode.color,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(mode.icon, size: 15, color: Colors.white),
      ),
    );
  }
}

/// Indicador de canvi de mitjà (#118): «bici → metro».
class ModeChangeIndicator extends StatelessWidget {
  const ModeChangeIndicator({required this.from, required this.to, super.key});

  final ItineraryLeg from;
  final ItineraryLeg to;

  static const Key indicatorKey = Key('mode-change-indicator');

  @override
  Widget build(BuildContext context) {
    final secondary = AppTheme.textSecondaryOf(context);
    return Semantics(
      key: indicatorKey,
      label: tr('Canvi de {0} a {1}', [
        from.mode.label.toLowerCase(),
        to.mode.label.toLowerCase(),
      ]),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(from.mode.icon, size: 16, color: from.color),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Icon(
              Icons.arrow_forward_rounded,
              size: 14,
              color: secondary,
            ),
          ),
          Icon(to.mode.icon, size: 16, color: to.color),
        ],
      ),
    );
  }
}
