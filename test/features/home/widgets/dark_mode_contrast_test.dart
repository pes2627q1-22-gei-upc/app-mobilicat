import 'dart:math' as math;

import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/occupancy/viewmodel/occupancy_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Contrast WCAG 2.x entre dos colors opacs.
double _contrast(Color a, Color b) {
  double luminance(Color c) {
    double channel(double v) =>
        v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4) as double;
    return 0.2126 * channel(c.r) +
        0.7152 * channel(c.g) +
        0.0722 * channel(c.b);
  }

  final la = luminance(a);
  final lb = luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// El color amb transparència [fg] pintat sobre [bg] opac.
Color _blend(Color fg, Color bg) => Color.alphaBlend(fg, bg);

const _minimum = 4.5;

final DateTime _scheduled = DateTime.now().add(const Duration(minutes: 10));

LineArrival _arrival({
  Duration? delay,
  DepartureStatus status = DepartureStatus.scheduled,
}) => LineArrival(
  line: 'L12',
  destination: 'Reina Elisenda',
  scheduledTime: _scheduled,
  realtimeTime: delay == null ? null : _scheduled.add(delay),
  isRealtime: delay != null,
  status: status,
);

Future<void> _pump(WidgetTester tester, Widget child, {required bool dark}) {
  return tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      home: Scaffold(
        backgroundColor: dark ? AppTheme.darkSurface : Colors.white,
        body: Padding(padding: const EdgeInsets.all(8), child: child),
      ),
    ),
  );
}

/// Fons d'un xip de text [text] (el Container que el conté), o null.
Color? _chipBackground(WidgetTester tester, String text) {
  final container = tester.widget<Container>(
    find.ancestor(of: find.text(text), matching: find.byType(Container)).first,
  );
  return (container.decoration as BoxDecoration?)?.color;
}

Color _textColor(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!.color!;

void main() {
  group('hora de sortida', () {
    testWidgets('en mode fosc té prou contrast', (tester) async {
      final store = OccupancyStore();
      addTearDown(store.dispose);
      await _pump(
        tester,
        DepartureTimeInfo(
          arrival: _arrival(delay: Duration.zero),
          store: store,
        ),
        dark: true,
      );

      final hour = _textColor(tester, formatDepartureTime(_scheduled));
      expect(_contrast(hour, AppTheme.darkSurface), greaterThanOrEqualTo(8));
    });

    testWidgets('en mode clar no canvia', (tester) async {
      final store = OccupancyStore();
      addTearDown(store.dispose);
      await _pump(
        tester,
        DepartureTimeInfo(
          arrival: _arrival(delay: Duration.zero),
          store: store,
        ),
        dark: false,
      );
      expect(
        _textColor(tester, formatDepartureTime(_scheduled)),
        const Color(0xFF1E244B),
      );
    });
  });

  group('xips de retard, avançament i cancel·lat', () {
    Future<void> check(
      WidgetTester tester,
      LineArrival arrival,
      String chip,
    ) async {
      final store = OccupancyStore();
      addTearDown(store.dispose);
      await _pump(
        tester,
        DepartureTimeInfo(arrival: arrival, store: store),
        dark: true,
      );
      final background = _chipBackground(tester, chip);
      expect(background, isNotNull, reason: chip);
      // El fons del xip és translúcid: es barreja amb el de la pantalla.
      final blended = _blend(background!, AppTheme.darkSurface);
      expect(
        _contrast(_textColor(tester, chip), blended),
        greaterThanOrEqualTo(_minimum),
        reason: chip,
      );
    }

    testWidgets('retard', (tester) async {
      await check(
        tester,
        _arrival(delay: const Duration(minutes: 3)),
        '+3 min',
      );
    });

    testWidgets('avançat', (tester) async {
      await check(
        tester,
        _arrival(delay: const Duration(minutes: -2)),
        '2 min avançat',
      );
    });

    testWidgets('puntual', (tester) async {
      await check(tester, _arrival(delay: Duration.zero), 'Puntual');
    });

    testWidgets('cancel·lat', (tester) async {
      await check(
        tester,
        _arrival(status: DepartureStatus.cancelled),
        'Cancel·lat',
      );
    });

    testWidgets('en mode clar els colors són els de sempre', (tester) async {
      final store = OccupancyStore();
      addTearDown(store.dispose);
      await _pump(
        tester,
        DepartureTimeInfo(
          arrival: _arrival(delay: const Duration(minutes: 3)),
          store: store,
        ),
        dark: false,
      );
      expect(_textColor(tester, '+3 min'), const Color(0xFFB42318));
    });
  });

  group('llegenda de les hores', () {
    testWidgets('els textos es llegeixen en mode fosc', (tester) async {
      await _pump(tester, DepartureLegend(onDismiss: () {}), dark: true);

      final texts = tester.widgetList<Text>(
        find.descendant(
          of: find.byType(DepartureLegend),
          matching: find.byType(Text),
        ),
      );
      expect(texts, isNotEmpty);
      for (final text in texts) {
        final color = text.style?.color;
        if (color == null) continue;
        if (text.data == 'Entesos') continue;
        expect(
          _contrast(color, AppTheme.darkSurfaceVariant),
          greaterThanOrEqualTo(_minimum),
          reason: text.data,
        );
      }
    });

    testWidgets('el botó «Entesos» també', (tester) async {
      await _pump(tester, DepartureLegend(onDismiss: () {}), dark: true);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      final background = button.style!.backgroundColor!.resolve({})!;
      expect(
        _contrast(Colors.white, background),
        greaterThanOrEqualTo(_minimum),
      );
    });
  });
}
