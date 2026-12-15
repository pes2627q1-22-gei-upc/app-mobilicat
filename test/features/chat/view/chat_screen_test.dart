import 'dart:convert';

import 'package:app_mobilicat/features/chat/model/chat_message.dart';
import 'package:app_mobilicat/features/chat/services/chat_api_service.dart';
import 'package:app_mobilicat/features/chat/services/chat_exception.dart';
import 'package:app_mobilicat/features/chat/services/chat_realtime.dart';
import 'package:app_mobilicat/features/chat/view/chat_screen.dart';
import 'package:app_mobilicat/features/chat/viewmodel/chat_viewmodel.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:app_mobilicat/features/moderation/widgets/blocked_notice.dart';
import 'package:app_mobilicat/features/moderation/widgets/report_content_sheet.dart';
import 'package:app_mobilicat/features/moderation/widgets/reported_content_placeholder.dart';
import 'package:app_mobilicat/features/profile/view/public_profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../moderation/fixtures/moderation_fixture.dart';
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

  testWidgets('tocant el nom d’un altre s’obre el seu perfil', (tester) async {
    await pumpChat(tester, history: [chatMessage('m1', at: now)]);

    await tester.tap(find.text('Anna'));
    await tester.pumpAndSettle();

    final screen = tester.widget<PublicProfileScreen>(
      find.byType(PublicProfileScreen),
    );
    expect(screen.userId, 'u2');
    expect(screen.name, 'Anna');
  });

  testWidgets('el nom d’un usuari eliminat no obre res', (tester) async {
    await pumpChat(
      tester,
      history: [chatMessage('m1', at: now, name: '')],
    );

    await tester.tap(find.text('Usuari eliminat'));
    await tester.pumpAndSettle();

    expect(find.byType(PublicProfileScreen), findsNothing);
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

  group('historial en fer scroll cap amunt (#267)', () {
    Future<FakeChatHistory> pumpHistory(
      WidgetTester tester,
      int count, {
      int pageSize = 30,
    }) async {
      realtime = FakeChatRealtime();
      final history = FakeChatHistory(
        chatHistory(count, newest: now),
        pageSize: pageSize,
      );
      final session = (await tester.runAsync(testSession))!;
      final viewModel = ChatViewModel(
        routeId: 'r1',
        api: ChatApiService(client: history.client, session: session),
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
      return history;
    }

    testWidgets('en pujar fins dalt es carreguen els anteriors', (
      tester,
    ) async {
      final history = await pumpHistory(tester, 70);
      expect(find.text('Missatge 70'), findsOneWidget);
      expect(history.olderRequests, 0);

      await tester.dragUntilVisible(
        find.text('Missatge 1'),
        find.byType(ListView),
        const Offset(0, 300),
      );
      await tester.pumpAndSettle();

      expect(history.olderRequests, 2);
      expect(find.text('Missatge 1'), findsOneWidget);
      expect(find.text('Inici del xat'), findsOneWidget);
    });

    testWidgets('si la primera pàgina no omple la pantalla, en demana més', (
      tester,
    ) async {
      final history = await pumpHistory(tester, 6, pageSize: 3);

      expect(history.olderRequests, 1);
      // A dalt de tot, el xat ja no té més missatges.
      await tester.drag(find.byType(ListView), const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(find.text('Missatge 1'), findsOneWidget);
      expect(find.text('Inici del xat'), findsOneWidget);
      expect(history.olderRequests, 1);
    });
  });

  testWidgets('si es perd la connexió, la capçalera ho diu', (tester) async {
    await pumpChat(tester);
    realtime.connection = ChatConnectionStatus.disconnected;
    await tester.pumpAndSettle();
    expect(find.text('Sense connexió'), findsOneWidget);
  });

  group('denunciar i compte bloquejat (US #276)', () {
    late ModerationStore previous;
    late ModerationStore moderation;
    late List<http.Request> reports;

    setUp(() {
      previous = ModerationStore.instance;
      SharedPreferences.setMockInitialValues({});
    });
    tearDown(() => ModerationStore.instance = previous);

    Future<void> useModeration(WidgetTester tester) async {
      reports = [];
      moderation = (await tester.runAsync(
        () => testModerationStore(
          requests: reports,
          respond: (request) => request.url.path == '/reports'
              ? jsonResponse({}, 201)
              : jsonResponse({'message': 'Cannot GET /me/moderation'}, 404),
        ),
      ))!;
      ModerationStore.instance = moderation;
    }

    final others = [
      chatMessage('m2', at: now, content: 'Ets un inútil', name: 'Marc'),
    ];

    testWidgets('mantenir premut un missatge d’un altre el denuncia', (
      tester,
    ) async {
      await useModeration(tester);
      await pumpChat(tester, history: others);

      await tester.longPress(find.text('Ets un inútil'));
      await tester.pumpAndSettle();
      expect(find.text('Denunciar missatge'), findsOneWidget);
      expect(find.text('Vols esborrar aquest missatge?'), findsNothing);

      await tester.tap(
        find.byKey(ReportContentSheet.reasonKey(ReportReason.offensive)),
      );
      await tester.pump();
      await tester.tap(find.byKey(ReportContentSheet.sendKey));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      expect(
        reports.where((r) => r.url.path == '/reports').single.body,
        contains('"targetId":"m2"'),
      );
      // Ja no es veu, però es pot tornar a mostrar.
      expect(find.text('Ets un inútil'), findsNothing);
      expect(find.byType(ReportedContentPlaceholder), findsOneWidget);
      await tester.tap(find.byKey(ReportedContentPlaceholder.showKey));
      await tester.pump();
      expect(find.text('Ets un inútil'), findsOneWidget);
    });

    testWidgets('mantenir premut un missatge propi encara l’esborra', (
      tester,
    ) async {
      await useModeration(tester);
      await pumpChat(
        tester,
        history: [chatMessage('m1', at: now, content: 'Meu', userId: 'u1')],
      );

      await tester.longPress(find.text('Meu'));
      await tester.pumpAndSettle();
      expect(find.text('Vols esborrar aquest missatge?'), findsOneWidget);
      expect(find.text('Denunciar missatge'), findsNothing);
    });

    testWidgets('amb el compte bloquejat no es pot escriure', (tester) async {
      await useModeration(tester);
      moderation.markBlocked(const AccountRestriction(reason: 'Spam'));
      await pumpChat(tester, history: others);

      expect(find.byKey(const Key('chat-input')), findsNothing);
      expect(find.byType(BlockedNotice), findsOneWidget);
      expect(find.text('Motiu: Spam'), findsOneWidget);
      // Els missatges es continuen llegint.
      expect(find.text('Ets un inútil'), findsOneWidget);
    });

    testWidgets('si el servidor diu que està bloquejat, surt l’avís', (
      tester,
    ) async {
      await useModeration(tester);
      await pumpChat(tester);
      realtime.sendError = ChatException.fromAckError({
        'statusCode': 403,
        'errorCode': 'account_blocked',
        'restriction': {'reason': 'Insults'},
      });

      await tester.enterText(find.byKey(const Key('chat-input')), 'Hola');
      await tester.pump();
      await tester.tap(find.byTooltip('Envia'));
      await tester.pumpAndSettle();

      expect(find.byType(BlockedNotice), findsOneWidget);
      expect(find.text('Motiu: Insults'), findsOneWidget);
      expect(moderation.isBlocked, isTrue);
    });
  });
}
