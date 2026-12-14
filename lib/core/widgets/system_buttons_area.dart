import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Deixa lliure la franja dels botons d'Android (enrere, inici i recents).
///
/// Les versions noves d'Android dibuixen l'app a sota d'aquesta franja i els
/// botons tapaven el final de les pantalles i de les fitxes. S'aplica a tota
/// l'app des de `MaterialApp.builder`. Amb la navegació per gestos la franja
/// és molt estreta i l'app continua ocupant tota la pantalla.
class SystemButtonsArea extends StatelessWidget {
  const SystemButtonsArea({required this.child, super.key});

  final Widget child;

  /// La franja dels botons fa uns 48 px; la dels gestos, 24 com a molt.
  static const double _minButtonsHeight = 32;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // `viewPadding` no canvia amb el teclat; `padding` és 0 si el teclat ja
    // tapa els botons.
    final hasButtons =
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        media.viewPadding.bottom >= _minButtonsHeight;

    // Sempre els mateixos widgets: si canviessin en girar el mòbil, es
    // perdrien les pantalles obertes.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        systemNavigationBarIconBrightness: AppTheme.isDark(context)
            ? Brightness.light
            : Brightness.dark,
      ),
      child: ColoredBox(
        color: AppTheme.surfaceOf(context),
        child: Padding(
          padding: EdgeInsets.only(
            bottom: hasButtons ? media.padding.bottom : 0,
          ),
          child: MediaQuery(
            data: media.removePadding(removeBottom: hasButtons),
            child: child,
          ),
        ),
      ),
    );
  }
}
