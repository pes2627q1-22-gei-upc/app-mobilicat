import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/home/widgets/route_preferences_sheet.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:app_mobilicat/features/routes/widgets/arrival_estimate_indicator.dart';
import 'package:flutter/material.dart';

/// Targeta inferior amb les maneres d'arribar al destí.
class RouteOptionsSheet extends StatelessWidget {
  const RouteOptionsSheet({
    required this.options,
    required this.isLoading,
    super.key,
    this.error,
    this.onOptionTap,
    this.preferences = RoutePreferences.defaults,
    this.onEditPreferences,
    this.onPreferencesChanged,
    this.targetArrival,
    this.onEditTargetArrival,
    this.onClearTargetArrival,
    this.onClose,
  });

  final List<RouteOption> options;
  final bool isLoading;
  final String? error;

  /// Es crida en tocar una opció amb itineraris (transport públic).
  final ValueChanged<RouteOption>? onOptionTap;

  /// Preferències de ruta aplicades. Si no són les per defecte, se'n mostra
  /// un resum sota el títol.
  final RoutePreferences preferences;

  /// Es crida en tocar el resum de les preferències.
  final VoidCallback? onEditPreferences;

  /// Es crida en canviar el selector de bicicleta (US #21). Sense, el
  /// selector no surt.
  final ValueChanged<RoutePreferences>? onPreferencesChanged;

  /// Hora a què l'usuari vol arribar (US #29), si n'ha dit alguna.
  final DateTime? targetArrival;

  /// Es crida per triar o canviar l'hora. Sense, el camp no surt.
  final VoidCallback? onEditTargetArrival;

  /// Es crida en treure l'hora.
  final VoidCallback? onClearTargetArrival;

  /// Tanca la targeta. Sense, el botó de tancar no surt.
  final VoidCallback? onClose;

  static const Key preferencesSummaryKey = Key('route_options_preferences');
  static const Key targetArrivalKey = Key('route_options_target_arrival');
  static const Key ownBikeChipKey = Key('route_options_own_bike');
  static const Key bikeShareChipKey = Key('route_options_bike_share');

  static String formatDuration(Duration duration) {
    final minutes = (duration.inSeconds / 60).ceil();
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60;
    final rest = (minutes % 60).toString().padLeft(2, '0');
    return '$hours h $rest min';
  }

  /// Interval d'hores, p. ex. `08:15 — 08:42` (24 h, hora local).
  static String formatTimeRange(DateTime departure, DateTime arrival) {
    return '${formatDepartureTime(departure)} — '
        '${formatDepartureTime(arrival)}';
  }

  static String formatDistance(double meters) {
    if (meters < 1000) return '${meters.round()} m';
    // Format català: coma decimal.
    final km = (meters / 1000).toStringAsFixed(1).replaceAll('.', ',');
    return '$km km';
  }

  static String modeLabel(TravelMode mode) {
    return switch (mode) {
      TravelMode.transit => tr('Transport públic'),
      TravelMode.bikeShare => tr('Bici compartida'),
      TravelMode.walk => tr('A peu'),
      TravelMode.bike => tr('Bicicleta'),
    };
  }

  static IconData modeIcon(TravelMode mode) {
    return switch (mode) {
      TravelMode.transit => Icons.directions_transit,
      TravelMode.bikeShare => Icons.pedal_bike_rounded,
      TravelMode.walk => Icons.directions_walk,
      TravelMode.bike => Icons.directions_bike,
    };
  }

  @override
  Widget build(BuildContext context) {
    final hasEstimates = options.any((o) => o.isAvailable && o.isEstimate);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
      decoration: BoxDecoration(
        color: AppTheme.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(20),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 50,
              height: 4.5,
              decoration: BoxDecoration(
                color: const Color(0xFF8E95A5),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          // Amb la targeta plegada, el títol i el botó encara es veuen.
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Com hi vols anar?'),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimaryOf(context),
                  ),
                ),
              ),
              if (onClose != null)
                IconButton(
                  tooltip: tr('Tancar'),
                  onPressed: onClose,
                  icon: const Icon(Icons.close_rounded),
                  color: AppTheme.textSecondaryOf(context),
                ),
            ],
          ),
          if (!preferences.isDefault)
            _PreferencesSummary(
              text: RoutePreferencesSheet.summary(preferences),
              onTap: onEditPreferences,
            ),
          if (onEditTargetArrival != null)
            _TargetArrivalField(
              target: targetArrival,
              onEdit: onEditTargetArrival!,
              onClear: onClearTargetArrival,
            ),
          if (onPreferencesChanged != null)
            _BikeSelector(
              preferences: preferences,
              onChanged: onPreferencesChanged!,
            ),
          const SizedBox(height: 8),
          if (isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                error!,
                style: TextStyle(color: AppTheme.textSecondaryOf(context)),
              ),
            )
          else
            for (final option in options)
              _OptionRow(
                option: option,
                onTap: option.hasItineraries && onOptionTap != null
                    ? () => onOptionTap!(option)
                    : null,
              ),
          if (!isLoading && error == null && hasEstimates)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                tr('Temps aproximats a partir de la distància.'),
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.textMutedOf(context),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Resum de les preferències actives, p. ex. «Menys transbords · Metro».
class _PreferencesSummary extends StatelessWidget {
  const _PreferencesSummary({required this.text, this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.primaryOf(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: InkWell(
        key: RouteOptionsSheet.preferencesSummaryKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color.withAlpha(22),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.tune_rounded, size: 16, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// «Vull arribar a les…»: l'hora a què es vol arribar (US #29).
class _TargetArrivalField extends StatelessWidget {
  const _TargetArrivalField({
    required this.target,
    required this.onEdit,
    this.onClear,
  });

  final DateTime? target;
  final VoidCallback onEdit;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final target = this.target;
    final isToday =
        target != null && DateUtils.isSameDay(target, DateTime.now());
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: InputChip(
        key: RouteOptionsSheet.targetArrivalKey,
        avatar: const Icon(Icons.schedule_rounded, size: 18),
        label: Text(
          target == null
              ? tr('Vull arribar a les…')
              : isToday
              ? tr('Arribar a les {0}', [formatDepartureTime(target)])
              : tr('Arribar demà a les {0}', [formatDepartureTime(target)]),
        ),
        selected: target != null,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        onPressed: onEdit,
        onDeleted: target == null ? null : onClear,
        deleteButtonTooltipMessage: tr('Treu l’hora d’arribada'),
      ),
    );
  }
}

/// Selector «Combina amb»: bici pròpia i bici compartida (US #21, #115).
///
/// Amb bici compartida (Bicing, Ambici...) surten rutes que l'agafen i la
/// deixen en estacions, soles o per arribar a la parada. Amb bici pròpia, la
/// ruta en bicicleta és la del backend i no una estimació.
class _BikeSelector extends StatelessWidget {
  const _BikeSelector({required this.preferences, required this.onChanged});

  final RoutePreferences preferences;
  final ValueChanged<RoutePreferences> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            tr('Combina amb:'),
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondaryOf(context),
            ),
          ),
          FilterChip(
            key: RouteOptionsSheet.ownBikeChipKey,
            avatar: const Icon(Icons.directions_bike_rounded, size: 18),
            label: Text(tr('Bici pròpia')),
            selected: preferences.useOwnBike,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            onSelected: (value) =>
                onChanged(preferences.copyWith(useOwnBike: value)),
          ),
          FilterChip(
            key: RouteOptionsSheet.bikeShareChipKey,
            avatar: const Icon(Icons.pedal_bike_rounded, size: 18),
            label: Text(tr('Bicing / Ambici')),
            tooltip: tr('Bici compartida d’estació'),
            selected: preferences.useBikeShare,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            onSelected: (value) =>
                onChanged(preferences.copyWith(useBikeShare: value)),
          ),
        ],
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({required this.option, this.onTap});

  final RouteOption option;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final available = option.isAvailable;
    final color = available
        ? AppTheme.primaryOf(context)
        : AppTheme.textMutedOf(context);

    final departure = option.departureTime;
    final arrival = option.arrivalTime;
    final hasTimes = departure != null && arrival != null;

    final subtitle = available
        ? [
            if (hasTimes) RouteOptionsSheet.formatTimeRange(departure, arrival),
            if (option.distanceMeters != null)
              RouteOptionsSheet.formatDistance(option.distanceMeters!),
            // Transport públic que s'hi arriba o se'n surt en bici.
            if (option.mode == TravelMode.transit &&
                option.itineraries.any((i) => i.isMultimodal))
              tr('amb bici'),
            if (option.itineraries.length == 1) tr('1 itinerari'),
            if (option.itineraries.length > 1)
              tr('{0} itineraris', [option.itineraries.length]),
          ].join(' · ')
        : option.unavailableReason ?? tr('No disponible');

    final durationText = available
        ? RouteOptionsSheet.formatDuration(option.duration!)
        : null;

    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withAlpha(25),
              shape: BoxShape.circle,
            ),
            child: Icon(RouteOptionsSheet.modeIcon(option.mode), color: color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  RouteOptionsSheet.modeLabel(option.mode),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: available
                        ? AppTheme.textPrimaryOf(context)
                        : AppTheme.textSecondaryOf(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  // Les hores i la distància en una línia; el motiu de no
                  // disponibilitat pot ocupar-ne més.
                  maxLines: available ? 1 : null,
                  overflow: available ? TextOverflow.ellipsis : null,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppTheme.textSecondaryOf(context),
                  ),
                ),
                if (option.arrivalEstimate case final estimate?
                    when available) ...[
                  const SizedBox(height: 4),
                  ArrivalEstimateChip(estimate: estimate),
                ],
              ],
            ),
          ),
          if (durationText != null) ...[
            const SizedBox(width: 12),
            Semantics(
              label: option.isEstimate
                  ? tr('Durada aproximada: {0}', [durationText])
                  : tr('Durada: {0}', [durationText]),
              excludeSemantics: true,
              child: Text(
                option.isEstimate ? '≈ $durationText' : durationText,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textPrimaryOf(context),
                ),
              ),
            ),
          ],
          if (onTap != null)
            Icon(
              Icons.chevron_right_rounded,
              color: AppTheme.textSecondaryOf(context),
            ),
        ],
      ),
    );

    if (onTap == null) return row;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: row,
    );
  }
}
