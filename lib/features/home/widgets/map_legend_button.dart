import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/stop_kind.dart';
import 'package:app_mobilicat/features/home/widgets/bike_station_sheet.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:flutter/material.dart';

/// Botó rodó que desplega la llegenda dels colors dels marcadors del mapa.
class MapLegendButton extends StatelessWidget {
  const MapLegendButton({super.key});

  /// Amplada del desplegable: cap a una pantalla de 360 px amb marges.
  static const double menuWidth = 264;

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);

    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(AppTheme.surfaceOf(context)),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStatePropertyAll(
          BorderSide(color: AppTheme.borderOf(context)),
        ),
        // S'obre cap amunt i cap a l'esquerra del botó, que és a la dreta.
        alignment: AlignmentDirectional.topEnd,
      ),
      menuChildren: [
        ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: menuWidth,
            maxWidth: menuWidth,
          ),
          child: const _LegendContent(),
        ),
      ],
      builder: (context, controller, _) => Tooltip(
        message: tr('Llegenda del mapa'),
        child: FloatingActionButton(
          heroTag: 'map_legend_btn',
          mini: true,
          elevation: 4,
          backgroundColor: AppTheme.surfaceOf(context),
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
          child: Icon(
            Icons.info_outline_rounded,
            color: dark ? AppTheme.darkAccent : AppTheme.primaryDark,
          ),
        ),
      ),
    );
  }
}

class _LegendContent extends StatelessWidget {
  const _LegendContent();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Llegenda del mapa'),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimaryOf(context),
            ),
          ),
          const SizedBox(height: 8),
          for (final kind in StopKind.values)
            _LegendRow(
              marker: StopMarkerIcon(kind: kind, size: 24),
              label: kind == StopKind.other ? tr('Altres parades') : kind.label,
            ),
          _LegendRow(
            marker: const _BikeDot(color: bikeStationColor),
            label: tr('Estació de bici compartida'),
          ),
          _LegendRow(
            marker: const _BikeDot(color: bikeStationUnavailableColor),
            label: tr('Estació sense bicis disponibles'),
          ),
          const SizedBox(height: 6),
          Text(
            tr('Els busos i les bicis només es veuen en apropar-se al mapa.'),
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondaryOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({required this.marker, required this.label});

  final Widget marker;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 28, child: Center(child: marker)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.textPrimaryOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Cercle d'estació de bici, com el del mapa però sense la xifra.
class _BikeDot extends StatelessWidget {
  const _BikeDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: const Icon(
        Icons.pedal_bike_rounded,
        color: Colors.white,
        size: 14,
      ),
    );
  }
}
