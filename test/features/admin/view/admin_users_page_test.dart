import 'dart:convert';

import 'package:app_mobilicat/features/admin/view/admin_panel.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/fake_admin_backend.dart';

/// Pantalla de gestió d'usuaris i sol·licituds de desbloqueig (#289).
void main() {
  late FakeAdminBackend backend;

  Future<void> pumpPanel(
    WidgetTester tester, {
    required String open,
    Size size = const Size(1280, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    backend = FakeAdminBackend()
      ..responses['GET /admin/summary'] = {
        'pendingReports': 1,
        'pendingAppeals': 1,
        'blockedUsers': 1,
      }
      ..responses['GET /admin/reports'] = {
        'total': 1,
        'items': [reportedContentJson()],
      }
      ..responses['GET /admin/users'] = {
        'total': 1,
        'items': [userJson()],
      }
      ..responses['GET /admin/appeals'] = {
        'total': 1,
        'items': [appealJson],
      };
    final api = (await tester.runAsync(backend.api))!;
    await tester.pumpWidget(
      MaterialApp(
        home: AdminPanel(api: api, userName: 'Marta', onExit: () {}),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(open).first);
    await tester.pumpAndSettle();
  }

  void respondWithUser(Map<String, Object?> user) {
    backend.responses['GET /admin/users'] = {
      'total': 1,
      'items': [user],
    };
  }

  Map<String, dynamic> sentBody() =>
      jsonDecode(backend.actions.single.body) as Map<String, dynamic>;

  final blockButton = find.widgetWithText(OutlinedButton, 'Bloqueja');

  group('comptes', () {
    testWidgets('bloqueja amb motiu i durada', (tester) async {
      await pumpPanel(tester, open: 'Usuaris');
      expect(find.text('@jordi · jordi@example.com'), findsOneWidget);

      await tester.tap(blockButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('30 dies'));
      await tester.enterText(find.byType(TextField).last, ' Spam al xat ');
      final before = DateTime.now();
      respondWithUser(userJson(blocked: true));
      await tester.tap(find.widgetWithText(FilledButton, 'Bloqueja'));
      await tester.pumpAndSettle();

      expect(backend.actions.single.url.path, '/admin/users/u2/block');
      expect(sentBody()['reason'], 'Spam al xat');
      final until = DateTime.parse(sentBody()['blockedUntil'] as String);
      expect(until.difference(before).inHours, 30 * 24);
      expect(find.text('Compte bloquejat.'), findsOneWidget);
      expect(find.text('Desbloqueja'), findsOneWidget);
    });

    testWidgets('sense data de fi ni motiu, no els envia', (tester) async {
      await pumpPanel(tester, open: 'Usuaris');
      await tester.tap(blockButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sense data de fi'));
      await tester.tap(find.widgetWithText(FilledButton, 'Bloqueja'));
      await tester.pumpAndSettle();
      expect(sentBody(), isEmpty);
    });

    testWidgets('cancel·lar no bloqueja', (tester) async {
      await pumpPanel(tester, open: 'Usuaris');
      await tester.tap(blockButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel·la'));
      await tester.pumpAndSettle();
      expect(backend.actions, isEmpty);
    });

    testWidgets('el resum obre només els bloquejats, i es desbloquegen', (
      tester,
    ) async {
      await pumpPanel(tester, open: 'Usuaris');
      await tester.tap(find.text('Resum'));
      await tester.pumpAndSettle();
      respondWithUser(userJson(blocked: true));
      await tester.tap(find.text('Comptes bloquejats'));
      await tester.pumpAndSettle();
      expect(
        backend.lastRead('/admin/users').queryParameters['blocked'],
        'true',
      );
      expect(
        find.textContaining('Bloquejat sense data de fi · Motiu: Spam'),
        findsOneWidget,
      );

      await tester.tap(find.text('Desbloqueja'));
      await tester.pumpAndSettle();
      expect(backend.actions.single.method, 'DELETE');
      expect(find.text('Compte desbloquejat.'), findsOneWidget);
    });

    testWidgets('cerca i filtra bloquejats', (tester) async {
      await pumpPanel(tester, open: 'Usuaris');
      await tester.enterText(find.byType(TextField), 'jor');
      await tester.pump(AdminSearchField.delay);
      await tester.tap(find.text('Només bloquejats'));
      await tester.pumpAndSettle();
      expect(
        backend.lastRead('/admin/users').queryParameters,
        allOf(containsPair('search', 'jor'), containsPair('blocked', 'true')),
      );
    });

    testWidgets('un administrador no es pot bloquejar', (tester) async {
      await pumpPanel(tester, open: 'Usuaris');
      respondWithUser({...userJson(), 'role': 'ADMIN'});
      await tester.tap(find.byTooltip('Actualitza'));
      await tester.pumpAndSettle();
      expect(find.text('Administrador'), findsOneWidget);
      expect(blockButton, findsNothing);
    });
  });

  group('sol·licituds', () {
    testWidgets('acceptar-ne una envia la resposta', (tester) async {
      await pumpPanel(tester, open: 'Sol·licituds pendents');
      expect(find.text('Ha estat un malentès'), findsOneWidget);
      await tester.tap(find.text('Accepta'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Entesos');
      await tester.tap(find.text('Accepta i desbloqueja'));
      await tester.pumpAndSettle();
      expect(backend.actions.single.url.path, '/admin/appeals/a1/resolve');
      expect(sentBody(), {'accept': true, 'resolution': 'Entesos'});
    });

    testWidgets('rebutjar-la deixa el bloqueig', (tester) async {
      await pumpPanel(tester, open: 'Sol·licituds pendents');
      await tester.tap(find.text('Rebutja'));
      await tester.pumpAndSettle();
      expect(find.text('El compte continuarà bloquejat.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Rebutja'));
      await tester.pumpAndSettle();
      expect(sentBody(), {'accept': false});
      expect(find.text('Sol·licitud rebutjada.'), findsOneWidget);
    });
  });

  testWidgets('des d’una denúncia es pot bloquejar l’autor', (tester) async {
    await pumpPanel(tester, open: 'Denúncies pendents');
    await tester.tap(find.text('Bloqueja l’autor'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Bloqueja'));
    await tester.pumpAndSettle();
    expect(backend.actions.single.url.path, '/admin/users/u2/block');

    for (final author in [
      {...jordiRef, 'blocked': true},
      {...jordiRef, 'role': 'ADMIN'},
    ]) {
      backend.responses['GET /admin/reports'] = {
        'total': 1,
        'items': [reportedContentJson(author: author)],
      };
      await tester.tap(find.byTooltip('Actualitza'));
      await tester.pumpAndSettle();
      expect(find.text('Bloqueja l’autor'), findsNothing);
    }
  });

  for (final section in ['Usuaris', 'Sol·licituds', 'Denúncies']) {
    testWidgets('$section hi cap en un mòbil', (tester) async {
      await pumpPanel(tester, open: section, size: const Size(360, 700));
      expect(find.textContaining('@jordi'), findsWidgets);
    });
  }
}
