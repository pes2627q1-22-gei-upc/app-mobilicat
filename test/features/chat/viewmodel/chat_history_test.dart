import 'package:app_mobilicat/features/chat/services/chat_api_service.dart';
import 'package:app_mobilicat/features/chat/viewmodel/chat_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../routes/fixtures/session_fixture.dart';
import '../fixtures/fake_chat_realtime.dart';

/// Historial en pàgines en fer scroll cap amunt (#267).
void main() {
  final newest = DateTime(2026, 12, 9, 20);

  Future<(ChatViewModel, FakeChatHistory)> make(int count) async {
    final history = FakeChatHistory(chatHistory(count, newest: newest));
    final session = await testSession();
    final viewModel = ChatViewModel(
      routeId: 'r1',
      api: ChatApiService(client: history.client, session: session),
      realtime: FakeChatRealtime(),
      session: session,
    );
    addTearDown(viewModel.dispose);
    await viewModel.start();
    return (viewModel, history);
  }

  test('la primera pàgina són els 30 més nous i n’hi ha d’anteriors', () async {
    final (viewModel, _) = await make(70);

    expect(viewModel.messages, hasLength(30));
    expect(viewModel.messages.first.messageId, 'm70');
    expect(viewModel.messages.last.messageId, 'm41');
    expect(viewModel.hasOlder, isTrue);
  });

  test('carrega les pàgines anteriors en ordre fins a l’inici', () async {
    final (viewModel, history) = await make(70);

    await viewModel.loadOlder();
    expect(viewModel.messages, hasLength(60));
    expect(viewModel.messages.last.messageId, 'm11');
    expect(history.requests.last.queryParameters['before'], 'm41');

    await viewModel.loadOlder();
    expect(viewModel.messages, hasLength(70));
    expect(viewModel.messages.last.messageId, 'm1');
    expect(viewModel.hasOlder, isFalse);

    // Ja no hi ha res més: no es demana.
    await viewModel.loadOlder();
    expect(history.olderRequests, 2);
  });

  test('no demana la mateixa pàgina dues vegades alhora', () async {
    final (viewModel, history) = await make(70);

    await Future.wait([viewModel.loadOlder(), viewModel.loadOlder()]);

    expect(history.olderRequests, 1);
    expect(viewModel.messages, hasLength(60));
  });

  test(
    'si falla, es mantenen els missatges i es pot tornar a provar',
    () async {
      final (viewModel, history) = await make(70);
      history.failing = true;

      await viewModel.loadOlder();
      expect(viewModel.olderError, 'No s’han pogut carregar els missatges.');
      expect(viewModel.messages, hasLength(30));
      expect(viewModel.hasOlder, isTrue);

      history.failing = false;
      await viewModel.loadOlder();
      expect(viewModel.olderError, isNull);
      expect(viewModel.messages, hasLength(60));
    },
  );

  test('un xat curt no té pàgines anteriors', () async {
    final (viewModel, history) = await make(5);
    expect(viewModel.messages, hasLength(5));
    expect(viewModel.hasOlder, isFalse);
    await viewModel.loadOlder();
    expect(history.olderRequests, 0);
  });
}
