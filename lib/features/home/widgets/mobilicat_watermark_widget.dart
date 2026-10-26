import 'package:flutter/material.dart';

/// Mobilicat logo watermark appearing at the bottom right of the map,
/// using the official asset image `mobilicat_logo01.png`.
class MobilicatWatermarkWidget extends StatelessWidget {
  const MobilicatWatermarkWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Image.asset(
        'assets/images/mobilicat_logo01.png',
        height: 38,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) {
          // Graceful fallback for test runners
          // where assets are not bundled.
          return const SizedBox(height: 38, width: 120);
        },
      ),
    );
  }
}
