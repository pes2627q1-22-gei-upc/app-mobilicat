import 'dart:convert';

import 'package:app_mobilicat/features/admin/view/admin_panel.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/fake_admin_backend.dart';

/// El resum i les incidències del panell (#287).
void main() {
  late FakeAdminBackend backend;

  Future<void> pumpPanel(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    backend = FakeAdminBackend()
      ..responses['GET /admin/summary'] = {
        'pendingReports': 0,
        'pendingAppeals': 0,
        'blockedUsers': 0,
        'activeIncidents': 7,
      }
      ..responses['GET /admin/incidents'] = {
        'total': 1,
        'items': [incidentJson()],
      };
    final api = (await tester.runAsync(backend.api))!;
    await tester.pumpWidget(
      MaterialApp(
        home: AdminPanel(api: api, userName: 'Marta', onExit: () {}),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openIncidents(WidgetTester tester) async {
    await tester.tap(find.text('Incidències actives'));
    await tester.pumpAndSettle();
  }

  testWidgets('el resum obre la secció de cada xifra', (tester) async {
    await pumpPanel(tester);
    expect(find.text('7'), findsOneWidget);
    await openIncidents(tester);
    expect(find.text('El V15 va amb retard'), findsOneWidget);
    expect(find.text('Línia V15'), findsOneWidget);
    expect(find.text('Plaça Catalunya'), findsOneWidget);
    expect(find.textContaining('@jordi'), findsOneWidget);
  });

  testWidgets('tancar una incidència actualitza la llista', (tester) async {
    await pumpPanel(tester);
    await openIncidents(tester);
    backend.responses['GET /admin/incidents'] = {
      'total': 0,
      'items': <Object>[],
    };
    await tester.tap(find.text('Tanca-la'));
    await tester.pumpAndSettle();

    expect(backend.actions.single.url.path, '/admin/incidents/i1/close');
    expect(find.text('Incidència tancada.'), findsOneWidget);
    expect(find.text('El V15 va amb retard'), findsNothing);
  });

  void respondWith(Map<String, Object?> incident) {
    backend.responses['GET /admin/incidents'] = {
      'total': 1,
      'items': [incident],
    };
  }

  for (final (button, validation, chip, notice) in [
    ('Confirma-la', 'CONFIRMED', 'Confirmada', 'Incidència confirmada.'),
    (
      'Marca-la com a falsa',
      'DISMISSED',
      'Falsa',
      'Marcada com a falsa: ja no surt a l’app.',
    ),
  ]) {
    testWidgets('$button: la deixa com a $validation', (tester) async {
      await pumpPanel(tester);
      await openIncidents(tester);
      respondWith(incidentJson(validation: validation));
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();

      final action = backend.actions.single;
      expect(action.url.path, '/admin/incidents/i1/validation');
      expect(jsonDecode(action.body), {'validation': validation});
      expect(find.text(notice), findsOneWidget);
      expect(find.text(chip), findsOneWidget);
      // Es pot canviar d'opinió, però no repetir el mateix.
      expect(find.text(button), findsNothing);
      expect(
        find.text('Confirma-la').evaluate().length +
            find.text('Marca-la com a falsa').evaluate().length,
        1,
      );
    });
  }

  testWidgets('les oficials no es revisen', (tester) async {
    await pumpPanel(tester);
    respondWith(incidentJson(source: 'OFFICIAL'));
    await openIncidents(tester);
    expect(find.text('Confirma-la'), findsNothing);
    expect(find.text('Marca-la com a falsa'), findsNothing);
    expect(find.text('Tanca-la'), findsOneWidget);
  });

  testWidgets('filtra les que falten per revisar', (tester) async {
    await pumpPanel(tester);
    await openIncidents(tester);
    Map<String, String> query() =>
        backend.lastRead('/admin/incidents').queryParameters;
    expect(query(), isNot(contains('validation')));
    await tester.tap(find.text('Sense revisar'));
    await tester.pumpAndSettle();
    expect(query(), containsPair('validation', 'UNCONFIRMED'));
  });

  testWidgets('esborrar-la demana confirmació', (tester) async {
    await pumpPanel(tester);
    await openIncidents(tester);

    await tester.tap(find.text('Esborra'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel·la'));
    await tester.pumpAndSettle();
    expect(backend.actions, isEmpty);

    await tester.tap(find.text('Esborra'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Esborra'));
    await tester.pumpAndSettle();
    expect(backend.actions.single.method, 'DELETE');
    expect(backend.actions.single.url.path, '/admin/incidents/i1');
  });

  testWidgets('si un altre administrador s’ha avançat, es refresca', (
    tester,
  ) async {
    await pumpPanel(tester);
    await openIncidents(tester);
    backend.responses['POST /admin/incidents/i1/close'] = 409;
    final before = backend.requests.length;
    await tester.tap(find.text('Tanca-la'));
    await tester.pumpAndSettle();
    expect(find.textContaining('un altre administrador'), findsOneWidget);
    // L'acció, el resum i la llista.
    expect(backend.requests.length, before + 3);
  });

  testWidgets('filtra per estat i cerca quan es deixa d’escriure', (
    tester,
  ) async {
    await pumpPanel(tester);
    await openIncidents(tester);
    await tester.tap(find.text('Acabades'));
    await tester.pumpAndSettle();
    expect(
      backend.lastRead('/admin/incidents').queryParameters['status'],
      'EXPIRED',
    );

    final before = backend.requests.length;
    await tester.enterText(find.byType(TextField), 'ret');
    await tester.enterText(find.byType(TextField), 'retard');
    expect(backend.requests.length, before);
    await tester.pump(AdminSearchField.delay);
    await tester.pumpAndSettle();
    expect(backend.requests.length, before + 1);
    expect(
      backend.lastRead('/admin/incidents').queryParameters,
      containsPair('search', 'retard'),
    );
  });
}
