import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Botó flotant per mostrar o amagar els vehicles en temps real.
///
/// Quan està actiu mostra un punt verd ("en directe"), o vermell si l'última
/// actualització ha fallat.
class VehiclesToggleButton extends StatelessWidget {
  const VehiclesToggleButton({
    required this.enabled,
    required this.onPressed,
    super.key,
    this.hasError = false,
  });

  final bool enabled;
  final bool hasError;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final background = enabled
        ? (dark ? AppTheme.navBarBlue : AppTheme.primaryDark)
        : AppTheme.surfaceOf(context);
    final foreground = enabled
        ? Colors.white
        : (dark ? AppTheme.darkAccent : AppTheme.primaryDark);

    return Tooltip(
      message: enabled
          ? tr('Amagar vehicles en temps real')
          : tr('Mostrar vehicles en temps real'),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          FloatingActionButton(
            heroTag: 'vehicles_toggle_btn',
            mini: true,
            elevation: 4,
            backgroundColor: background,
            onPressed: onPressed,
            child: Icon(Icons.directions_bus_rounded, color: foreground),
          ),
          if (enabled)
            Positioned(
              top: 2,
              right: 2,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: hasError
                      ? const Color(0xFFD62C2C)
                      : const Color(0xFF22A35A),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
