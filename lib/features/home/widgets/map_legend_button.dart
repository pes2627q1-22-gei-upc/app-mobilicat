import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/stop_kind.dart';
import 'package:app_mobilicat/features/home/widgets/bike_station_sheet.dart';
import 'package:app_mobilicat/features/home/widgets/geolocation_button.dart';
import 'package:app_mobilicat/features/home/widgets/map_sheet_inset.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:flutter/material.dart';

/// Botó rodó que desplega la llegenda dels colors dels marcadors del mapa.
///
/// Va a baix a l'esquerra, just a sobre del [GeolocationButton], i el quadre de
/// la llegenda es desplega cap amunt, sense tapar els controls de la dreta ni
/// la barra de navegació. Segueix la fitxa arrossegable com el botó de
/// geolocalització. Si la fitxa és tan alta que el botó no hi cap, s'amaga; si
/// hi cap però no queda lloc per al quadre, el quadre es tanca.
///
/// Cal posar-lo directament dins de l'`Stack` del mapa: ocupa tot l'`Stack`,
/// però només el botó i el quadre rep els tocs; la resta deixa passar els
/// gestos al mapa.
class MapLegendButton extends StatefulWidget {
  const MapLegendButton({
    required this.sheetInset,
    required this.topReserved,
    super.key,
  });

  /// Clau del quadre desplegat.
  static const panelKey = ValueKey<String>('map-legend-panel');

  /// Amplada màxima del quadre: cap a una pantalla de 360 px amb marges.
  static const double panelWidth = 264;

  /// Espai entre el botó i el quadre, i entre el botó de geolocalització i
  /// aquest.
  static const double gap = 8;

  /// Alçada mínima lliure per mostrar el quadre; si no hi és, es tanca.
  static const double minPanelHeight = 120;

  /// Mida de la caixa dels botons de la dreta (zoom, vehicles).
  static const double _rightControlsSize = 48;

  /// Marge dels controls de la dreta a la vora del mapa.
  static const double _rightControlsMargin = 16;

  /// Alçada de la fitxa visible (0 si no n'hi ha).
  final MapSheetInset sheetInset;

  /// Espai de dalt del mapa ocupat per la cerca i els filtres (inclou la
  /// barra d'estat).
  final double topReserved;

  @override
  State<MapLegendButton> createState() => _MapLegendButtonState();
}

class _MapLegendButtonState extends State<MapLegendButton> {
  /// Tots dos (botó i quadre) formen un grup: tocar fora de tots dos el tanca.
  final Object _tapGroup = Object();
  bool _open = false;
  bool _closeScheduled = false;

  /// El quadre no es pot mostrar: es tanca perquè no torni a aparèixer sol.
  /// Mai es crida `setState` durant la construcció; es fa en acabar-la.
  void _closeAfterFrame() {
    if (_closeScheduled) return;
    _closeScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _closeScheduled = false;
      if (mounted && _open) setState(() => _open = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final padding = MediaQuery.paddingOf(context);
    const size = GeolocationButton.size;
    const gap = MapLegendButton.gap;
    final left = GeolocationButton.leftMargin + padding.left;

    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          return ValueListenableBuilder<double>(
            valueListenable: widget.sheetInset.height,
            builder: (context, sheetHeight, _) {
              // El botó de geolocalització és a baix; aquest, a sobre seu.
              final geolocationBottom = sheetHeight > 0
                  ? sheetHeight + GeolocationButton.sheetGap
                  : GeolocationButton.bottomMargin + padding.bottom;
              final bottom = geolocationBottom + size + gap;
              final top = widget.topReserved + GeolocationButton.topGap;
              final fits = constraints.maxHeight - bottom - size >= top;

              final panelBottom = bottom + size + gap;
              final panelMaxHeight = constraints.maxHeight - panelBottom - top;
              final canShowPanel =
                  fits && panelMaxHeight >= MapLegendButton.minPanelHeight;

              if (_open && !canShowPanel) _closeAfterFrame();

              final available =
                  constraints.maxWidth -
                  MapLegendButton._rightControlsMargin -
                  MapLegendButton._rightControlsSize -
                  gap -
                  left;
              final panelWidth = available.clamp(
                0.0,
                MapLegendButton.panelWidth,
              );

              return Stack(
                children: [
                  if (fits)
                    Positioned(
                      left: left,
                      bottom: bottom,
                      child: TapRegion(
                        groupId: _tapGroup,
                        onTapOutside: (_) {
                          if (_open) setState(() => _open = false);
                        },
                        child: Tooltip(
                          message: tr('Llegenda del mapa'),
                          child: FloatingActionButton(
                            heroTag: 'map_legend_btn',
                            mini: true,
                            elevation: 4,
                            backgroundColor: AppTheme.surfaceOf(context),
                            onPressed: () => setState(() => _open = !_open),
                            child: Icon(
                              Icons.info_outline_rounded,
                              color: dark
                                  ? AppTheme.darkAccent
                                  : AppTheme.primaryDark,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_open && canShowPanel)
                    Positioned(
                      left: left,
                      bottom: panelBottom,
                      width: panelWidth,
                      child: TapRegion(
                        groupId: _tapGroup,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: panelMaxHeight,
                          ),
                          child: Material(
                            key: MapLegendButton.panelKey,
                            color: AppTheme.surfaceOf(context),
                            surfaceTintColor: Colors.transparent,
                            elevation: 6,
                            clipBehavior: Clip.antiAlias,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: AppTheme.borderOf(context),
                              ),
                            ),
                            child: const SingleChildScrollView(
                              child: _LegendContent(),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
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
