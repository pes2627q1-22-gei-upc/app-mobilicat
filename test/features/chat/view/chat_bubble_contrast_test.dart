import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/chat/view/chat_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Contrast entre dos colors segons les WCAG (de 1:1 a 21:1).
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (light, dark) = la > lb ? (la, lb) : (lb, la);
  return (light + 0.05) / (dark + 0.05);
}

/// El text blanc dels missatges propis es llegeix bé en els dos modes.
void main() {
  for (final (mode, theme) in [
    ('clar', AppTheme.light),
    ('fosc', AppTheme.dark),
  ]) {
    testWidgets('mode $mode: el text dels missatges propis té prou contrast', (
      tester,
    ) async {
      late Color bubble;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Builder(
            builder: (context) {
              bubble = ownBubbleColor(context);
              return const SizedBox();
            },
          ),
        ),
      );

      // Text del missatge: com a mínim 4,5:1 (WCAG AA per a text normal).
      expect(_contrast(Colors.white, bubble), greaterThanOrEqualTo(4.5));
      // Hora (blanc al 85 % sobre la bombolla): també 4,5:1.
      final time = Color.alphaBlend(
        Colors.white.withValues(alpha: 0.85),
        bubble,
      );
      expect(_contrast(time, bubble), greaterThanOrEqualTo(4.5));
    });
  }
}
