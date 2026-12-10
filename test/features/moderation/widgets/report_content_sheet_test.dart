import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:app_mobilicat/features/moderation/widgets/report_content_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/moderation_fixture.dart';

Future<void> _open(WidgetTester tester, ModerationStore store) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => unawaited(
              startContentReport(
                context,
                type: ReportTargetType.chatMessage,
                targetId: 'm1',
                preview: 'Missatge molest',
                store: store,
              ),
            ),
            child: const Text('obre'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('obre'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('sense motiu no es pot enviar; amb motiu, envia i avisa', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final store = await tester.runAsync(
      () => testModerationStore(requests: requests),
    );
    await _open(tester, store!);

    expect(find.text('Denunciar missatge'), findsOneWidget);
    expect(find.text('Missatge molest'), findsOneWidget);
    final send = find.byKey(ReportContentSheet.sendKey);
    expect(tester.widget<FilledButton>(send).onPressed, isNull);

    await tester.tap(
      find.byKey(ReportContentSheet.reasonKey(ReportReason.offensive)),
    );
    await tester.pump();
    await tester.enterText(
      find.byKey(ReportContentSheet.commentKey),
      'Insults',
    );
    await tester.tap(send);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(jsonDecode(requests.single.body), {
      'targetType': 'CHAT_MESSAGE',
      'targetId': 'm1',
      'reason': 'OFFENSIVE',
      'comment': 'Insults',
    });
    expect(find.text('Gràcies per la denúncia. La revisarem.'), findsOneWidget);
    expect(find.text('Denunciar missatge'), findsNothing);
    expect(store.isHidden(ReportTargetType.chatMessage, 'm1'), isTrue);
  });

  testWidgets('si ja l’havia denunciat, ho diu', (tester) async {
    final store = await tester.runAsync(
      () => testModerationStore(respond: (_) => jsonResponse({}, 409)),
    );
    await _open(tester, store!);
    await tester.tap(
      find.byKey(ReportContentSheet.reasonKey(ReportReason.spam)),
    );
    await tester.pump();
    await tester.tap(find.byKey(ReportContentSheet.sendKey));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(find.text('Ja havies denunciat aquest contingut.'), findsOneWidget);
  });

  testWidgets('si el backend no ho té, l’error surt a la fitxa', (
    tester,
  ) async {
    final store = await tester.runAsync(
      () => testModerationStore(
        respond: (_) => jsonResponse({'message': 'Cannot POST /reports'}, 404),
      ),
    );
    await _open(tester, store!);
    await tester.tap(
      find.byKey(ReportContentSheet.reasonKey(ReportReason.other)),
    );
    await tester.pump();
    await tester.tap(find.byKey(ReportContentSheet.sendKey));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(
      find.text('Aquesta funció encara no està disponible.'),
      findsOneWidget,
    );
    expect(find.text('Denunciar missatge'), findsOneWidget);
    expect(store.isHidden(ReportTargetType.chatMessage, 'm1'), isFalse);
  });

  testWidgets('amb el compte bloquejat, surt l’avís en lloc de la fitxa', (
    tester,
  ) async {
    final store = await tester.runAsync(testModerationStore);
    store!.markBlocked(const AccountRestriction(reason: 'Spam'));
    await _open(tester, store);

    expect(find.text('Denunciar missatge'), findsNothing);
    expect(find.text('El teu compte està bloquejat'), findsOneWidget);
    expect(find.text('Motiu: Spam'), findsOneWidget);
  });

  testWidgets('sense sessió, demana iniciar-la', (tester) async {
    final store = await tester.runAsync(
      () => testModerationStore(signedIn: false),
    );
    await _open(tester, store!);

    expect(find.text('Inicia sessió per denunciar contingut'), findsOneWidget);
    expect(find.text('Denunciar missatge'), findsNothing);
  });
}
