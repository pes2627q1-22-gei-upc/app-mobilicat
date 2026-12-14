import 'dart:convert';

import 'package:app_mobilicat/features/admin/view/admin_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/fake_admin_backend.dart';

/// Pantalla de gestió de denúncies (#288).
void main() {
  late FakeAdminBackend backend;

  void respondWith(List<Map<String, Object?>> items) {
    backend.responses['GET /admin/reports'] = {
      'total': items.length,
      'items': items,
    };
  }

  Future<void> pumpReports(
    WidgetTester tester, {
    Map<String, Object?>? item,
    Size size = const Size(1280, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    backend = FakeAdminBackend()
      ..responses['GET /admin/summary'] = {'pendingReports': 3};
    respondWith([item ?? reportedContentJson()]);
    final api = (await tester.runAsync(backend.api))!;
    await tester.pumpWidget(
      MaterialApp(
        home: AdminPanel(api: api, userName: 'Marta', onExit: () {}),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Denúncies pendents'));
    await tester.pumpAndSettle();
  }

  Object? sentBody() => jsonDecode(backend.actions.single.body);

  testWidgets('mostra què es denuncia, de qui és i per què', (tester) async {
    await pumpReports(tester);
    expect(find.text('Compreu seguidors aquí'), findsOneWidget);
    expect(find.text('Missatge del xat'), findsOneWidget);
    expect(find.text('Línia V15'), findsOneWidget);
    expect(find.textContaining('Jordi Puig (@jordi)'), findsOneWidget);
    expect(find.text('Spam · 2'), findsOneWidget);
    expect(find.text('@anna: «Ho envia cada dia»'), findsOneWidget);
    expect(find.text('Bloquejat'), findsNothing);
  });

  testWidgets('hi cap en un mòbil', (tester) async {
    await pumpReports(tester, size: const Size(360, 700));
    expect(find.text('Compreu seguidors aquí'), findsOneWidget);
  });

  testWidgets('descartar-la deixa el contingut', (tester) async {
    await pumpReports(tester);
    respondWith([]);
    await tester.tap(find.text('Descarta la denúncia'));
    await tester.pumpAndSettle();
    expect(sentBody(), {
      'targetType': 'CHAT_MESSAGE',
      'targetId': 'm1',
      'decision': 'KEEP',
    });
    expect(find.text('No hi ha cap denúncia pendent.'), findsOneWidget);
  });

  testWidgets('esborrar el contingut demana confirmació', (tester) async {
    await pumpReports(tester);
    await tester.tap(find.text('Esborra el contingut'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel·la'));
    await tester.pumpAndSettle();
    expect(backend.actions, isEmpty);

    await tester.tap(find.text('Esborra el contingut'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Esborra'));
    await tester.pumpAndSettle();
    expect(sentBody(), containsPair('decision', 'REMOVE'));
    expect(find.text('Contingut esborrat.'), findsOneWidget);
  });

  testWidgets('si l’autor ja l’ha esborrat, només es decideix la denúncia', (
    tester,
  ) async {
    await pumpReports(tester, item: reportedContentJson(exists: false));
    expect(find.text('Esborra el contingut'), findsNothing);
    await tester.tap(find.text('Accepta la denúncia'));
    await tester.pumpAndSettle();
    expect(sentBody(), containsPair('decision', 'REMOVE'));
    expect(find.text('Denúncia acceptada.'), findsOneWidget);
  });

  for (final (button, validation) in [
    ('Confirma la incidència', 'CONFIRMED'),
    ('Marca-la com a falsa', 'DISMISSED'),
  ]) {
    testWidgets('una incidència denunciada: $button', (tester) async {
      await pumpReports(
        tester,
        item: {...reportedContentJson(), 'targetType': 'INCIDENT'},
      );
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      expect(backend.actions.single.url.path, '/admin/incidents/m1/validation');
      expect(sentBody(), {'validation': validation});
    });
  }

  testWidgets('un missatge no es confirma ni es marca com a fals', (
    tester,
  ) async {
    await pumpReports(tester);
    expect(find.text('Confirma la incidència'), findsNothing);
    expect(find.text('Marca-la com a falsa'), findsNothing);
  });

  testWidgets('les decidides diuen qui ho va fer i no tenen accions', (
    tester,
  ) async {
    await pumpReports(tester);
    respondWith([
      {
        ...reportedContentJson(exists: false),
        'status': 'RESOLVED',
        'resolvedAt': '2026-12-12T09:00:00.000Z',
        'resolvedBy': 'marta',
      },
    ]);
    await tester.tap(find.text('Acceptades'));
    await tester.pumpAndSettle();
    expect(
      backend.lastRead('/admin/reports').queryParameters['status'],
      'RESOLVED',
    );
    expect(find.textContaining('Decidit per @marta'), findsOneWidget);
    expect(find.text('Accepta la denúncia'), findsNothing);
    expect(find.text('Descarta la denúncia'), findsNothing);
  });
}
