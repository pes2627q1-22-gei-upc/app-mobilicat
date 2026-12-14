import 'dart:convert';

import 'package:app_mobilicat/features/chat/model/chat_message.dart';
import 'package:app_mobilicat/features/chat/services/chat_api_service.dart';
import 'package:app_mobilicat/features/chat/services/chat_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../routes/fixtures/session_fixture.dart';

Map<String, Object?> _json(String id, {String? userId = 'u2'}) => {
  'messageId': id,
  'routeId': 'r1',
  'content': 'Missatge $id',
  'createdAt': '2026-12-09T08:00:00.000Z',
  'author': userId == null ? null : {'userId': userId, 'preferredName': 'Anna'},
};

void main() {
  group('missatge', () {
    test('llegeix el missatge de l’API', () {
      final message = ChatMessage.fromJson(_json('m1'))!;
      expect(message.messageId, 'm1');
      expect(message.content, 'Missatge m1');
      expect(message.author!.name, 'Anna');
      expect(message.createdAt.isUtc, isFalse);
      expect(message.isFrom('u2'), isTrue);
      expect(message.isFrom('u1'), isFalse);
      expect(message.isFrom(null), isFalse);
    });

    test('un compte esborrat no té autor', () {
      final message = ChatMessage.fromJson(_json('m1', userId: null))!;
      expect(message.author, isNull);
      expect(message.isFrom('u2'), isFalse);
    });

    test('un missatge sense dades obligatòries no es llegeix', () {
      expect(ChatMessage.fromJson({'messageId': 'm1'}), isNull);
      expect(ChatMessage.fromJson('text'), isNull);
    });
  });

  group('historial', () {
    test('demana la pàgina de la línia i la llegeix', () async {
      late Uri requested;
      final api = ChatApiService(
        client: MockClient((request) async {
          requested = request.url;
          return http.Response(
            jsonEncode({
              'messages': [_json('m2'), _json('m1')],
              'nextCursor': 'm1',
            }),
            200,
          );
        }),
        session: await testSession(),
      );

      final page = await api.fetchPage('r1', before: 'm3', limit: 2);

      expect(requested.path, '/chat/messages');
      expect(requested.queryParameters, {
        'routeId': 'r1',
        'before': 'm3',
        'limit': '2',
      });
      expect(page.messages.map((m) => m.messageId), ['m2', 'm1']);
      expect(page.nextCursor, 'm1');
    });

    test('sense més missatges, nextCursor és null', () async {
      final api = ChatApiService(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'messages': <Object>[], 'nextCursor': null}),
            200,
          ),
        ),
        session: await testSession(),
      );
      final page = await api.fetchPage('r1');
      expect(page.messages, isEmpty);
      expect(page.nextCursor, isNull);
    });

    test('una línia sense xat dona un error clar', () async {
      final api = ChatApiService(
        client: MockClient((_) async => http.Response('{}', 404)),
        session: await testSession(),
      );
      expect(
        () => api.fetchPage('r1'),
        throwsA(
          isA<ChatException>().having(
            (e) => e.message,
            'message',
            'Aquesta línia no té xat.',
          ),
        ),
      );
    });
  });

  group('esborrar', () {
    test('esborra amb el token de la sessió', () async {
      late http.BaseRequest requested;
      final api = ChatApiService(
        client: MockClient((request) async {
          requested = request;
          return http.Response('', 204);
        }),
        session: await testSession(),
      );

      await api.delete('m1');

      expect(requested.method, 'DELETE');
      expect(requested.url.path, '/chat/messages/m1');
      expect(requested.headers['Authorization'], startsWith('Bearer '));
    });

    test('si no és seu, falla amb un missatge', () async {
      final api = ChatApiService(
        client: MockClient((_) async => http.Response('', 403)),
        session: await testSession(),
      );
      expect(() => api.delete('m1'), throwsA(isA<ChatException>()));
    });
  });

  group('errors del socket', () {
    test('cada errorCode té el seu missatge', () {
      expect(
        ChatException.fromAckError({
          'statusCode': 409,
          'errorCode': 'duplicate_message',
        }).message,
        'Ja has enviat aquest missatge fa un moment.',
      );
      final limited = ChatException.fromAckError({
        'statusCode': 429,
        'errorCode': 'rate_limited',
        'retryAfterMs': 4200,
      });
      expect(limited.message, 'Massa missatges seguits. Espera 5 s.');
      expect(limited.retryAfter, const Duration(milliseconds: 4200));
    });

    test('un 401 vol dir que cal iniciar sessió', () {
      final error = ChatException.fromAckError({'statusCode': 401});
      expect(error.needsSignIn, isTrue);
      expect(error.message, 'Inicia sessió per escriure al xat.');
    });
  });
}
