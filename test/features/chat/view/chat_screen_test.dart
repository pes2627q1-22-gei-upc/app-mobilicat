import 'dart:convert';

import 'package:app_mobilicat/features/chat/model/chat_message.dart';
import 'package:app_mobilicat/features/chat/services/chat_api_service.dart';
import 'package:app_mobilicat/features/chat/services/chat_realtime.dart';
import 'package:app_mobilicat/features/chat/view/chat_screen.dart';
import 'package:app_mobilicat/features/chat/viewmodel/chat_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../routes/fixtures/session_fixture.dart';
import '../fixtures/fake_chat_realtime.dart';

Map<String, Object?> _json(ChatMessage message) => {
  'messageId': message.messageId,
  'routeId': message.routeId,
  'content': message.content,
  'createdAt': message.createdAt.toUtc().toIso8601String(),
  'author': {
    'userId': message.author!.userId,
    'preferredName': message.author!.name,
  },
};

void main() {
  late FakeChatRealtime realtime;

  Future<ChatViewModel> pumpChat(
    WidgetTester tester, {
    List<ChatMessage> history = const [],
    bool signedIn = true,
  }) async {
    realtime = FakeChatRealtime();
    final session = (await tester.runAsync(
      () => testSession(signedIn: signedIn),
    ))!;
    final viewModel = ChatViewModel(
      routeId: 'r1',
      api: ChatApiService(
        client: MockClient(
          (_) async => http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'messages': [for (final m in history) _json(m)],
                'nextCursor': null,
              }),
            ),
            200,
          ),
        ),
        session: session,
      ),
      realtime: realtime,
      session: session,
    );
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          routeId: 'r1',
          lineName: 'V15',
          lineColor: Colors.blue,
          viewModel: viewModel,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return viewModel;
  }

  final now = DateTime.now();

  testWidgets('mostra la línia, l’estat i els missatges amb l’autor', (
    tester,
  ) async {
    await pumpChat(
      tester,
      history: [
        chatMessage('m2', at: now, content: 'Ara va bé', name: 'Marc'),
        chatMessage(
          'm1',
          at: now.subtract(const Duration(minutes: 3)),
          content: 'El V15 ve amb retard',
        ),
      ],
    );

    expect(find.text('V15'), findsOneWidget);
    expect(find.text('Xat de la línia'), findsOneWidget);
    expect(find.text('En directe'), findsOneWidget);
    expect(find.text('El V15 ve amb retard'), findsOneWidget);
    expect(find.text('Ara va bé'), findsOneWidget);
    expect(find.text('Anna'), findsOneWidget);
    expect(find.text('Marc'), findsOneWidget);
    expect(find.text('Avui'), findsOneWidget);
    expect(find.textContaining('Xat públic'), findsOneWidget);
  });

  testWidgets('sense missatges convida a escriure', (tester) async {
    await pumpChat(tester);
    expect(find.textContaining('Encara no hi ha missatges'), findsOneWidget);
  });

  testWidgets('escriure i enviar posa el missatge al xat', (tester) async {
    await pumpChat(tester);

    await tester.enterText(find.byKey(const Key('chat-input')), 'Va ple');
    await tester.pump();
    await tester.tap(find.byTooltip('Envia'));
    await tester.pumpAndSettle();

    expect(realtime.sent, ['Va ple']);
    expect(find.text('Va ple'), findsOneWidget);
    // El camp es buida.
    final field = tester.widget<TextField>(find.byKey(const Key('chat-input')));
    expect(field.controller!.text, isEmpty);
  });

  testWidgets('un missatge que arriba en directe apareix', (tester) async {
    await pumpChat(tester);

    realtime.receive(chatMessage('m9', at: now, content: 'Tall a Sants'));
    await tester.pumpAndSettle();

    expect(find.text('Tall a Sants'), findsOneWidget);
  });

  testWidgets('sense sessió es llegeix però no s’hi pot escriure', (
    tester,
  ) async {
    await pumpChat(
      tester,
      signedIn: false,
      history: [chatMessage('m1', at: now)],
    );

    expect(find.text('Hola'), findsOneWidget);
    expect(find.byKey(const Key('chat-input')), findsNothing);
    expect(find.text('Inicia sessió per escriure al xat.'), findsOneWidget);
  });

  testWidgets('si es perd la connexió, la capçalera ho diu', (tester) async {
    await pumpChat(tester);
    realtime.connection = ChatConnectionStatus.disconnected;
    await tester.pumpAndSettle();
    expect(find.text('Sense connexió'), findsOneWidget);
  });
}
