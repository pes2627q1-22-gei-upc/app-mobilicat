import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/vehicle_model.dart';
import 'package:app_mobilicat/features/occupancy/model/occupancy.dart';
import 'package:app_mobilicat/features/occupancy/widgets/occupancy_chip.dart';
import 'package:flutter/material.dart';

/// Targeta inferior amb la informació del vehicle seleccionat.
///
/// No és un diàleg: el mapa continua actiu i la targeta s'actualitza amb cada
/// posició nova, de manera que es pot seguir el vehicle.
class VehicleDetailsCard extends StatefulWidget {
  const VehicleDetailsCard({
    required this.vehicle,
    required this.isFollowing,
    required this.isStale,
    required this.onClose,
    required this.onToggleFollow,
    super.key,
    this.line,
    this.stopName,
    this.agencyName,
    this.occupancy,
    this.onReportOccupancy,
  });

  final Vehicle vehicle;
  final VehicleLine? line;
  final String? stopName;
  final String? agencyName;
  final bool isFollowing;
  final bool isStale;
  final VoidCallback onClose;
  final VoidCallback onToggleFollow;

  /// Ocupació estimada del vehicle (US #41), si se sap.
  final OccupancyEstimate? occupancy;

  /// Obre el flux per informar de l'ocupació. Sense, no es mostra el botó
  /// (p. ex. si el vehicle no té línia).
  final VoidCallback? onReportOccupancy;

  static const Key reportOccupancyKey = Key('vehicle_report_occupancy');

  /// Etiqueta del vehicle per al subtítol. Els trens porten «R16-18134»
  /// (línia i número) i la línia ja surt a la xapa: queda «Tren 18134».
  @visibleForTesting
  static String? displayLabel(Vehicle vehicle, VehicleLine? line) {
    final label = vehicle.label;
    if (label == null) return null;

    final shortName = line?.shortName;
    if (shortName == null || line?.mode != VehicleMode.rail) return label;

    final prefix = '$shortName-'.toLowerCase();
    if (!label.toLowerCase().startsWith(prefix)) return label;

    final number = label.substring(prefix.length).trim();
    return number.isEmpty ? label : tr('Tren {0}', [number]);
  }

  @override
  State<VehicleDetailsCard> createState() => _VehicleDetailsCardState();
}

class _VehicleDetailsCardState extends State<VehicleDetailsCard> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // Refresca el text "fa X s" encara que no arribin dades noves.
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  static String formatAge(Duration age) {
    if (age.inSeconds < 10) return tr('ara mateix');
    if (age.inSeconds < 60) return tr('fa {0} s', [age.inSeconds]);
    if (age.inMinutes < 60) return tr('fa {0} min', [age.inMinutes]);
    return tr('fa {0} h', [age.inHours]);
  }

  @override
  Widget build(BuildContext context) {
    final vehicle = widget.vehicle;
    final line = widget.line;
    final mode = line?.mode ?? VehicleMode.rail;
    final color = line?.color ?? mode.fallbackColor;
    final textColor = line?.textColor ?? Colors.white;

    final title =
        line?.longName ??
        (line?.shortName != null
            ? tr('Línia {0}', [line!.shortName])
            : tr('Vehicle en circulació'));

    final subtitleParts = [
      ?widget.agencyName,
      ?VehicleDetailsCard.displayLabel(vehicle, line),
    ];

    final status = vehicle.currentStatus;
    final stopName = widget.stopName;
    final String statusText;
    if (status != null && stopName != null) {
      statusText = '${status.label} $stopName';
    } else if (status != null) {
      // El nom de la parada encara s'està carregant.
      statusText = status.shortLabel;
    } else if (stopName != null) {
      statusText = tr('Prop de {0}', [stopName]);
    } else {
      statusText = tr('Posició en temps real');
    }

    final age = DateTime.now().difference(vehicle.updatedAt);
    final speed = vehicle.speedKmh;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 10, 12, 18),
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
          const SizedBox(height: 12),

          // Capçalera: línia, nom i botó de tancar.
          Row(
            children: [
              _LineBadge(
                mode: mode,
                text: line?.shortName,
                color: color,
                textColor: textColor,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimaryOf(context),
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (subtitleParts.isNotEmpty)
                      Text(
                        subtitleParts.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppTheme.textSecondaryOf(context),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: tr('Tancar'),
                onPressed: widget.onClose,
                icon: const Icon(Icons.close_rounded),
                color: AppTheme.textSecondaryOf(context),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Estat respecte de la parada.
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                Icon(
                  status == VehicleStopStatus.stoppedAt
                      ? Icons.pause_circle_filled_rounded
                      : Icons.near_me_rounded,
                  color: color,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    statusText,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimaryOf(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Ocupació i botó per informar-ne.
          _OccupancyRow(
            occupancy: widget.occupancy,
            onReport: widget.onReportOccupancy,
          ),
          const SizedBox(height: 10),

          // Dades en directe i botó de seguir.
          Row(
            children: [
              // Una posició calculada no es pot presentar com a senyal en
              // directe del vehicle.
              if (vehicle.isEstimated)
                _InfoChip(
                  icon: Icons.schedule_rounded,
                  text: tr('Posició estimada'),
                )
              else
                _InfoChip(
                  icon: Icons.circle,
                  iconColor: widget.isStale
                      ? AppTheme.textMutedOf(context)
                      : const Color(0xFF22A35A),
                  iconSize: 9,
                  text: widget.isStale
                      ? tr('Sense senyal {0}', [formatAge(age)])
                      : tr('En directe · {0}', [formatAge(age)]),
                ),
              if (speed != null) ...[
                const SizedBox(width: 8),
                _InfoChip(
                  icon: Icons.speed_rounded,
                  text: '${speed.round()} km/h',
                ),
              ],
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: widget.isFollowing
                    ? FilledButton.icon(
                        onPressed: widget.onToggleFollow,
                        icon: const Icon(Icons.gps_fixed_rounded, size: 18),
                        label: Text(tr('Seguint')),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.primaryDark,
                          foregroundColor: Colors.white,
                        ),
                      )
                    : OutlinedButton.icon(
                        onPressed: widget.onToggleFollow,
                        icon: const Icon(Icons.gps_not_fixed_rounded, size: 18),
                        label: Text(tr('Seguir')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.primaryOf(context),
                        ),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OccupancyRow extends StatelessWidget {
  const _OccupancyRow({required this.occupancy, required this.onReport});

  final OccupancyEstimate? occupancy;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final estimate = occupancy;
    return Row(
      children: [
        if (estimate == null) ...[
          Icon(
            Icons.people_outline_rounded,
            size: 20,
            color: AppTheme.textMutedOf(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              tr('Sense dades d’ocupació'),
              style: TextStyle(
                fontSize: 14,
                color: AppTheme.textSecondaryOf(context),
              ),
            ),
          ),
        ] else ...[
          OccupancyChip(estimate: estimate),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              estimate.describe(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondaryOf(context),
              ),
            ),
          ),
        ],
        if (onReport != null)
          TextButton.icon(
            key: VehicleDetailsCard.reportOccupancyKey,
            onPressed: onReport,
            icon: const Icon(Icons.campaign_outlined, size: 18),
            label: Text(tr('Informar')),
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.primaryOf(context),
            ),
          ),
      ],
    );
  }
}

class _LineBadge extends StatelessWidget {
  const _LineBadge({
    required this.mode,
    required this.color,
    required this.textColor,
    this.text,
  });

  final VehicleMode mode;
  final String? text;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final label = text;
    return Container(
      constraints: const BoxConstraints(
        minWidth: 48,
        minHeight: 48,
        maxWidth: 96,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(mode.icon, color: textColor, size: label == null ? 28 : 18),
          if (label != null)
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor,
                fontSize: 13,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({
    required this.icon,
    required this.text,
    this.iconColor,
    this.iconSize = 16,
  });

  final IconData icon;
  final String text;

  /// Per defecte, el color de text secundari del mode (clar o fosc).
  final Color? iconColor;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.backgroundOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.borderOf(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: iconSize,
            color: iconColor ?? AppTheme.textSecondaryOf(context),
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondaryOf(context),
            ),
          ),
        ],
      ),
    );
  }
}
