import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/widgets/map_sheet_inset.dart';
import 'package:flutter/material.dart';

/// Botó per centrar el mapa a la ubicació de l'usuari.
///
/// Va a baix a l'esquerra del mapa, just per sobre de la barra de navegació.
/// Si hi ha una fitxa arrossegable (targeta del vehicle, fitxa de la línia),
/// es posa just a sobre i la segueix mentre s'arrossega. Si la fitxa és tan
/// alta que el botó arribaria a la cerca i als filtres de dalt, s'amaga.
///
/// Cal posar-lo directament dins de l'`Stack` del mapa: ocupa tot l'`Stack`,
/// però només el botó rep els tocs; la resta deixa passar els gestos al mapa.
class GeolocationButton extends StatelessWidget {
  const GeolocationButton({
    required this.sheetInset,
    required this.onPressed,
    required this.topReserved,
    super.key,
    this.isLoading = false,
  });

  /// Distància a la barra de navegació quan no hi ha cap fitxa.
  static const double bottomMargin = 16;

  /// Distància a la vora esquerra del mapa.
  static const double leftMargin = 16;

  /// Espai entre el botó i la fitxa que té a sota.
  static const double sheetGap = 12;

  /// Mida de la caixa del botó: el FAB mini (40) amb la seva àrea de toc (48).
  static const double size = 48;

  /// Espai mínim que cal deixar lliure sota la zona de dalt del mapa.
  static const double topGap = 8;

  /// Alçada de la fitxa visible (0 si no n'hi ha).
  final MapSheetInset sheetInset;

  /// Acció en tocar-lo (obtenir la ubicació). Es desactiva mentre [isLoading].
  final VoidCallback onPressed;

  /// Espai de dalt del mapa ocupat per la cerca i els filtres (inclou la
  /// barra d'estat): el botó no hi arriba mai a tocar.
  final double topReserved;

  /// Mentre s'obté la ubicació es mostra un indicador i no es pot tocar.
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final padding = MediaQuery.paddingOf(context);

    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Només es reconstrueix el botó quan canvia l'alçada de la fitxa.
          return ValueListenableBuilder<double>(
            valueListenable: sheetInset.height,
            builder: (context, sheetHeight, _) {
              final bottom = sheetHeight > 0
                  ? sheetHeight + sheetGap
                  : bottomMargin + padding.bottom;
              final fits =
                  constraints.maxHeight - bottom - size >= topReserved + topGap;

              return Stack(
                children: [
                  if (fits)
                    Positioned(
                      left: leftMargin + padding.left,
                      bottom: bottom,
                      child: FloatingActionButton(
                        heroTag: 'geolocation_btn',
                        mini: true,
                        tooltip: tr('Centra el mapa a la meva ubicació'),
                        backgroundColor: isDarkMode
                            ? const Color(0xFF1E1E1E)
                            : Colors.white,
                        elevation: 4,
                        onPressed: isLoading ? null : onPressed,
                        child: isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF2B3A67),
                                ),
                              )
                            : Icon(
                                Icons.my_location,
                                color: isDarkMode
                                    ? Colors.white
                                    : const Color(0xFF2B3A67),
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
