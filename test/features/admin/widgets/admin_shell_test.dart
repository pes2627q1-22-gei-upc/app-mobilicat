import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_shell.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Marc i peces del panell d'administració (#286).
void main() {
  var exits = 0;

  Future<void> pumpShell(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    exits = 0;
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => AdminShell(
            userName: 'Marta Vila',
            selectedIndex: selected,
            onSelected: (index) => setState(() => selected = index),
            onExit: () => exits++,
            destinations: const [
              AdminDestination(
                label: 'Resum',
                icon: Icons.dashboard_outlined,
                page: Text('Pàgina resum'),
              ),
              AdminDestination(
                label: 'Denúncies',
                icon: Icons.flag_outlined,
                pending: 3,
                page: Text('Pàgina denúncies'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  for (final (name, size) in [
    ('ampla', const Size(1280, 800)),
    ('estreta', const Size(400, 800)),
  ]) {
    testWidgets('pantalla $name: canvia de secció, compta i surt', (
      tester,
    ) async {
      await pumpShell(tester, size);
      expect(find.text('Pàgina resum'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);

      await tester.tap(find.text('Denúncies'));
      await tester.pumpAndSettle();
      expect(find.text('Pàgina denúncies'), findsOneWidget);
      expect(find.text('Pàgina resum'), findsNothing);

      await tester.tap(
        size.width >= AdminShell.wideBreakpoint
            ? find.text('Torna a l’app')
            : find.byTooltip('Torna a l’app'),
      );
      expect(exits, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('el menú lateral només hi és si hi ha espai', (tester) async {
    await pumpShell(tester, const Size(1280, 800));
    expect(find.text('Marta Vila'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await pumpShell(tester, const Size(400, 800));
    expect(find.text('Marta Vila'), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('la paginació només surt si hi ha més d’una pàgina', (
    tester,
  ) async {
    final pages = <int>[];
    Widget pager(int page, int count) => MaterialApp(
      home: Scaffold(
        body: AdminPager(page: page, pageCount: count, onChanged: pages.add),
      ),
    );
    await tester.pumpWidget(pager(1, 1));
    expect(find.byType(IconButton), findsNothing);

    await tester.pumpWidget(pager(1, 3));
    expect(find.text('Pàgina 1 de 3'), findsOneWidget);
    // A la primera no es pot tirar enrere.
    await tester.tap(find.byTooltip('Pàgina anterior'));
    await tester.tap(find.byTooltip('Pàgina següent'));
    expect(pages, [2]);
  });

  for (final (mode, theme, card) in [
    ('clar', AppTheme.light, AppTheme.surface),
    ('fosc', AppTheme.dark, AppTheme.darkSurface),
  ]) {
    testWidgets('mode $mode: les etiquetes tenen prou contrast', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Builder(
            builder: (context) {
              for (final tone in AdminTone.values) {
                final color = tone.of(context);
                final background = Color.alphaBlend(
                  color.withValues(alpha: 0.12),
                  card,
                );
                final (a, b) = (
                  color.computeLuminance(),
                  background.computeLuminance(),
                );
                final contrast = a > b
                    ? (a + 0.05) / (b + 0.05)
                    : (b + 0.05) / (a + 0.05);
                expect(contrast, greaterThanOrEqualTo(4.5), reason: tone.name);
              }
              return const SizedBox();
            },
          ),
        ),
      );
    });
  }

  test('les dates surten sempre amb dues xifres', () {
    expect(formatAdminDate(DateTime(2026, 2, 3, 4, 5)), '03/02/2026 04:05');
  });
}
