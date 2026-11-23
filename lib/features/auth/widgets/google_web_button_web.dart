import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as gis;

/// El botó de Google Identity Services: a la web, l'únic inici de sessió amb
/// Google que dona un ID token. El compte arriba per `GoogleAuth.webAccounts`.
class GoogleWebButton extends StatefulWidget {
  const GoogleWebButton({super.key});

  @override
  State<GoogleWebButton> createState() => _GoogleWebButtonState();
}

class _GoogleWebButtonState extends State<GoogleWebButton> {
  // Google només accepta amples d'entre 200 i 400 px
  static const double _minWidth = 200;
  static const double _maxWidth = 400;

  double? _width;
  Widget? _button;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.clamp(_minWidth, _maxWidth);
        // Cada configuració nova torna a pintar el botó: només quan canvia
        // l'ample, no a cada build de la pantalla.
        if (width != _width) {
          _width = width;
          _button = gis.renderButton(
            configuration: gis.GSIButtonConfiguration(
              theme: gis.GSIButtonTheme.outline,
              size: gis.GSIButtonSize.large,
              text: gis.GSIButtonText.continueWith,
              shape: gis.GSIButtonShape.pill,
              minimumWidth: width,
              locale: 'ca',
            ),
          );
        }
        // La mateixa alçada que el botó del mòbil
        return SizedBox(height: 52, child: Center(child: _button));
      },
    );
  }
}
