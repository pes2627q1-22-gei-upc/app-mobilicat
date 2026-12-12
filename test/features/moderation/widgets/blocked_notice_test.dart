import 'dart:convert';

import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:app_mobilicat/features/moderation/widgets/block_appeal_sheet.dart';
import 'package:app_mobilicat/features/moderation/widgets/blocked_notice.dart';
import 'package:app_mobilicat/features/moderation/widgets/reported_content_placeholder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/moderation_fixture.dart';

Future<void> _pumpNotice(WidgetTester tester, ModerationStore store) =>
    tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: BlockedNotice(store: store)),
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('explica el bloqueig, el motiu i fins quan', (tester) async {
    final store = await tester.runAsync(testModerationStore);
    store!.markBlocked(
      AccountRestriction(
        reason: 'Insults al xat',
        blockedUntil: DateTime(2099, 12, 24, 9, 5),
      ),
    );
    await _pumpNotice(tester, store);

    expect(find.text('El teu compte està bloquejat'), findsOneWidget);
    expect(find.text('Motiu: Insults al xat'), findsOneWidget);
    expect(find.text('Fins al 24/12/2099 09:05.'), findsOneWidget);
    expect(find.byKey(BlockedNotice.appealKey), findsOneWidget);
  });

  testWidgets('sense data de fi, fins que el revisi un administrador', (
    tester,
  ) async {
    final store = await tester.runAsync(testModerationStore);
    store!.markBlocked();
    await _pumpNotice(tester, store);

    expect(find.text('Fins que un administrador el revisi.'), findsOneWidget);
    expect(find.textContaining('Motiu'), findsNothing);
  });

  testWidgets('recórrer: envia el missatge i mostra la sol·licitud pendent', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final store = await tester.runAsync(
      () => testModerationStore(
        requests: requests,
        respond: (_) =>
            jsonResponse({'appealId': 'a1', 'status': 'PENDING'}, 201),
      ),
    );
    store!.markBlocked();
    await _pumpNotice(tester, store);

    await tester.tap(find.byKey(BlockedNotice.appealKey));
    await tester.pumpAndSettle();
    expect(find.byType(BlockAppealSheet), findsOneWidget);

    final send = find.byKey(BlockAppealSheet.sendKey);
    await tester.enterText(find.byKey(BlockAppealSheet.messageKey), 'Curt');
    await tester.pump();
    expect(tester.widget<FilledButton>(send).onPressed, isNull);

    await tester.enterText(
      find.byKey(BlockAppealSheet.messageKey),
      'Era una broma entre amics',
    );
    await tester.pump();
    await tester.tap(send);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(requests.single.url.path, '/me/block-appeal');
    expect(jsonDecode(requests.single.body), {
      'message': 'Era una broma entre amics',
    });
    expect(
      find.text('Sol·licitud enviada. Un administrador la revisarà.'),
      findsOneWidget,
    );
    expect(find.byKey(BlockedNotice.appealKey), findsNothing);
    expect(
      find.text('Sol·licitud de revisió: Pendent de resposta'),
      findsOneWidget,
    );
  });

  testWidgets('si la rebutgen, es veu la resposta i es pot tornar a fer', (
    tester,
  ) async {
    final store = await tester.runAsync(
      () => testModerationStore(
        respond: (_) => jsonResponse({
          'restriction': {'reason': 'Spam'},
          'blockAppeal': {'status': 'REJECTED', 'resolution': 'Reincident'},
        }, 200),
      ),
    );
    await tester.runAsync(store!.refresh);
    await _pumpNotice(tester, store);

    expect(find.text('Sol·licitud de revisió: Rebutjada'), findsOneWidget);
    expect(find.text('Reincident'), findsOneWidget);
    expect(find.byKey(BlockedNotice.appealKey), findsOneWidget);
  });

  testWidgets('el diàleg s’actualitza si ja l’han desbloquejat', (
    tester,
  ) async {
    final store = await tester.runAsync(
      () => testModerationStore(
        respond: (_) =>
            jsonResponse({'restriction': null, 'blockAppeal': null}, 200),
      ),
    );
    store!.markBlocked();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showBlockedDialog(context, store: store),
            child: const Text('obrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('obrir'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(find.text('El teu compte ja no està bloquejat'), findsOneWidget);
    expect(find.byKey(BlockedNotice.appealKey), findsNothing);
    expect(store.isBlocked, isFalse);
  });

  testWidgets('la targeta del perfil no surt si no hi ha bloqueig', (
    tester,
  ) async {
    final store = await tester.runAsync(testModerationStore);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: BlockedCard(store: store)),
      ),
    );
    expect(find.text('El teu compte està bloquejat'), findsNothing);

    store!.markBlocked();
    await tester.pump();
    expect(find.text('El teu compte està bloquejat'), findsOneWidget);
  });

  testWidgets('el contingut denunciat es pot tornar a mostrar', (tester) async {
    var shown = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportedContentPlaceholder(onShow: () => shown = true),
        ),
      ),
    );
    expect(find.text('Has denunciat aquest contingut'), findsOneWidget);
    await tester.tap(find.byKey(ReportedContentPlaceholder.showKey));
    expect(shown, isTrue);
  });
}
