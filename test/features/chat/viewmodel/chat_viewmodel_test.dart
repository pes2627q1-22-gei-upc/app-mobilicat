import 'dart:convert';

import 'package:app_mobilicat/features/chat/model/chat_message.dart';
import 'package:app_mobilicat/features/chat/services/chat_api_service.dart';
import 'package:app_mobilicat/features/chat/services/chat_exception.dart';
import 'package:app_mobilicat/features/chat/viewmodel/chat_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../routes/fixtures/session_fixture.dart';
import '../fixtures/fake_chat_realtime.dart';

final DateTime _t0 = DateTime(2026, 12, 9, 8);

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

  setUp(() => realtime = FakeChatRealtime());

  /// Un ViewModel amb un historial de [history] (del més nou al més antic).
  Future<ChatViewModel> make({
    List<ChatMessage> history = const [],
    int status = 200,
    bool signedIn = true,
  }) async {
    final session = await testSession(signedIn: signedIn);
    final viewModel = ChatViewModel(
      routeId: 'r1',
      api: ChatApiService(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'messages': [for (final m in history) _json(m)],
              'nextCursor': null,
            }),
            status,
          ),
        ),
        session: session,
      ),
      realtime: realtime,
      session: session,
    );
    addTearDown(viewModel.dispose);
    return viewModel;
  }

  test('carrega l’historial i entra a la sala de la línia', () async {
    final viewModel = await make(
      history: [
        chatMessage('m2', at: _t0.add(const Duration(minutes: 1))),
        chatMessage('m1', at: _t0),
      ],
    );
    await viewModel.start();

    expect(viewModel.status, ChatStatus.ready);
    expect(viewModel.messages.map((m) => m.messageId), ['m2', 'm1']);
    expect(realtime.joined, ['r1']);
  });

  test('si l’historial falla, ho diu i es pot tornar a provar', () async {
    final viewModel = await make(status: 500);
    await viewModel.start();

    expect(viewModel.status, ChatStatus.failed);
    expect(viewModel.errorMessage, 'No s’han pogut carregar els missatges.');
  });

  test('els missatges nous arriben al moment, sense repetir-se', () async {
    final viewModel = await make(history: [chatMessage('m1', at: _t0)]);
    await viewModel.start();

    final live = chatMessage('m2', at: _t0.add(const Duration(minutes: 5)));
    realtime
      ..receive(live)
      ..receive(live)
      // D'una altra línia: no és d'aquest xat.
      ..receive(chatMessage('x', at: _t0, routeId: 'r9'));
    await pumpEventQueue();

    expect(viewModel.messages.map((m) => m.messageId), ['m2', 'm1']);
  });

  test('un missatge esborrat desapareix', () async {
    final viewModel = await make(
      history: [
        chatMessage('m2', at: _t0.add(const Duration(minutes: 1))),
        chatMessage('m1', at: _t0),
      ],
    );
    await viewModel.start();

    realtime.delete('m2');
    await pumpEventQueue();

    expect(viewModel.messages.map((m) => m.messageId), ['m1']);
  });

  group('enviar', () {
    test('el missatge enviat apareix el primer', () async {
      final viewModel = await make(history: [chatMessage('m1', at: _t0)]);
      await viewModel.start();

      final sent = await viewModel.send('  El 33 va ple  ');

      expect(sent, isTrue);
      expect(realtime.sent, ['El 33 va ple']);
      expect(viewModel.messages.first.content, 'El 33 va ple');
      expect(viewModel.messages.first.isFrom(viewModel.myUserId), isTrue);
      expect(viewModel.sendError, isNull);
    });

    test('un text buit no s’envia', () async {
      final viewModel = await make();
      await viewModel.start();
      expect(await viewModel.send('   '), isFalse);
      expect(realtime.sent, isEmpty);
    });

    test('si falla, es mostra el motiu', () async {
      final viewModel = await make();
      await viewModel.start();
      realtime.sendError = ChatException.fromAckError({
        'statusCode': 409,
        'errorCode': 'duplicate_message',
      });

      expect(await viewModel.send('Hola'), isFalse);
      expect(
        viewModel.sendError,
        'Ja has enviat aquest missatge fa un moment.',
      );
    });
  });

  test('sense sessió es pot llegir però no escriure', () async {
    final viewModel = await make(
      signedIn: false,
      history: [chatMessage('m1', at: _t0)],
    );
    await viewModel.start();

    expect(viewModel.canWrite, isFalse);
    expect(viewModel.messages, hasLength(1));
  });

  test('en tancar, surt del socket', () async {
    final viewModel = await make();
    await viewModel.start();
    viewModel.dispose();
    expect(realtime.disposed, isTrue);
  });
}
