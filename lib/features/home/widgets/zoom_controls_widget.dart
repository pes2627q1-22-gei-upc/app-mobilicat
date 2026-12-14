import 'dart:math' as math;

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Floating map navigation controls:
/// - Compass button to reset orientation to North
///   (appears when the map is rotated).
/// - Zoom in/out buttons (+ / −).
class ZoomControlsWidget extends StatelessWidget {
  const ZoomControlsWidget({
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onResetRotation,
    super.key,
    this.rotation = 0,
  });

  /// Callback to zoom in.
  final VoidCallback onZoomIn;

  /// Callback to zoom out.
  final VoidCallback onZoomOut;

  /// Callback to reset rotation to North (0°).
  final VoidCallback onResetRotation;

  /// Current map rotation in degrees.
  final double rotation;

  /// Alçada extra que ocupa el botó de la brúixola (botó + espai) quan es veu.
  static const double compassExtent = 52;

  /// Si el mapa està prou girat perquè aparegui la brúixola.
  static bool isRotatedBeyondThreshold(double rotation) => rotation.abs() > 0.5;

  @override
  Widget build(BuildContext context) {
    final isRotated = isRotatedBeyondThreshold(rotation);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Compass button (North orientation indicator)
        AnimatedOpacity(
          opacity: isRotated ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 200),
          child: IgnorePointer(
            ignoring: !isRotated,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _FloatingButton(
                isDarkMode: isDarkMode,
                tooltip: tr('Restablir orientació al Nord'),
                onPressed: onResetRotation,
                child: Transform.rotate(
                  angle: -rotation * (math.pi / 180),
                  child: const Icon(
                    Icons.navigation,
                    color: Colors.redAccent,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
        ),

        // Zoom in button (+)
        _FloatingButton(
          isDarkMode: isDarkMode,
          tooltip: tr('Apropar'),
          onPressed: onZoomIn,
          child: Icon(
            Icons.add,
            color: isDarkMode ? Colors.white : AppTheme.primaryDark,
            size: 24,
          ),
        ),
        const SizedBox(height: 8),

        // Zoom out button (−)
        _FloatingButton(
          isDarkMode: isDarkMode,
          tooltip: tr('Allunyar'),
          onPressed: onZoomOut,
          child: Icon(
            Icons.remove,
            color: isDarkMode ? Colors.white : AppTheme.primaryDark,
            size: 24,
          ),
        ),
      ],
    );
  }
}

class _FloatingButton extends StatelessWidget {
  const _FloatingButton({
    required this.child,
    required this.onPressed,
    required this.isDarkMode,
    this.tooltip,
  });

  final Widget child;
  final VoidCallback onPressed;
  final bool isDarkMode;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: isDarkMode ? const Color(0xFF1E1E1E) : AppTheme.surface,
        shape: BoxShape.circle,
        border: Border.all(
          color: isDarkMode ? Colors.white24 : AppTheme.borderLight,
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDarkMode ? 80 : 25),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: Tooltip(
            message: tooltip ?? '',
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}
