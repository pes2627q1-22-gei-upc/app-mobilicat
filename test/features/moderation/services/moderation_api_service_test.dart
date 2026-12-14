import 'dart:convert';

import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:app_mobilicat/features/moderation/services/moderation_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../routes/fixtures/session_fixture.dart';

const _report = ContentReport(
  targetType: ReportTargetType.chatMessage,
  targetId: 'm1',
  reason: ReportReason.spam,
);

http.Response _json(Object body, int status) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  late List<http.Request> requests;

  Future<ModerationApiService> serviceReturning(
    http.Response response, {
    bool signedIn = true,
  }) async {
    requests = [];
    return ModerationApiService(
      client: MockClient((request) async {
        requests.add(request);
        return response;
      }),
      session: await testSession(signedIn: signedIn),
    );
  }

  Future<ModerationErrorKind> kindOf(Future<Object?> future) async {
    try {
      await future;
    } on ModerationException catch (error) {
      return error.kind;
    }
    fail('No ha llançat ModerationException');
  }

  group('report', () {
    test('POST /reports amb el cos i el token', () async {
      final service = await serviceReturning(_json({'id': 'r1'}, 201));
      await service.report(_report);

      final request = requests.single;
      expect(request.method, 'POST');
      expect(request.url.path, '/reports');
      expect(request.headers['Authorization'], startsWith('Bearer '));
      expect(jsonDecode(request.body), {
        'targetType': 'CHAT_MESSAGE',
        'targetId': 'm1',
        'reason': 'SPAM',
      });
    });

    test('sense sessió no envia res', () async {
      final service = await serviceReturning(_json({}, 201), signedIn: false);
      expect(
        await kindOf(service.report(_report)),
        ModerationErrorKind.sessionExpired,
      );
      expect(requests, isEmpty);
    });

    test('tradueix els errors del backend', () async {
      final cases = {
        _json({'message': 'duplicate'}, 409):
            ModerationErrorKind.alreadyReported,
        _json({'message': 'own'}, 403): ModerationErrorKind.ownContent,
        _json({'message': 'Cannot POST /reports'}, 404):
            ModerationErrorKind.server,
        _json({'message': 'Message not found'}, 404):
            ModerationErrorKind.notFound,
        _json({'message': 'bad'}, 400): ModerationErrorKind.invalidRequest,
        _json({}, 500): ModerationErrorKind.server,
      };
      for (final entry in cases.entries) {
        final service = await serviceReturning(entry.key);
        expect(
          await kindOf(service.report(_report)),
          entry.value,
          reason: entry.key.body,
        );
      }
    });

    test('403 account_blocked porta el detall del bloqueig', () async {
      final service = await serviceReturning(
        _json({
          'statusCode': 403,
          'errorCode': 'account_blocked',
          'restriction': {'reason': 'Insults'},
        }, 403),
      );
      try {
        await service.report(_report);
        fail('Hauria de fallar');
      } on ModerationException catch (error) {
        expect(error.kind, ModerationErrorKind.accountBlocked);
        expect(error.restriction?.reason, 'Insults');
      }
    });
  });

  group('fetchStatus', () {
    test('GET /me/moderation', () async {
      final service = await serviceReturning(
        _json({
          'restriction': {'reason': 'Spam'},
          'blockAppeal': null,
        }, 200),
      );
      final status = await service.fetchStatus();
      expect(requests.single.method, 'GET');
      expect(requests.single.url.path, '/me/moderation');
      expect(status.isBlocked, isTrue);
      expect(status.restriction?.reason, 'Spam');
    });
  });

  group('appealBlock', () {
    test('POST /me/block-appeal i retorna la sol·licitud', () async {
      final service = await serviceReturning(
        _json({
          'appealId': 'a1',
          'status': 'PENDING',
          'message': 'No he fet res',
        }, 201),
      );
      final appeal = await service.appealBlock('  No he fet res  ');
      expect(requests.single.url.path, '/me/block-appeal');
      expect(jsonDecode(requests.single.body), {'message': 'No he fet res'});
      expect(appeal.appealId, 'a1');
      expect(appeal.status, AppealStatus.pending);
    });

    test('sense cos, una sol·licitud pendent', () async {
      final service = await serviceReturning(http.Response('', 201));
      final appeal = await service.appealBlock('No he fet res');
      expect(appeal.status, AppealStatus.pending);
      expect(appeal.message, 'No he fet res');
    });

    test('409: ja n’hi ha una de pendent', () async {
      final service = await serviceReturning(_json({}, 409));
      expect(
        await kindOf(service.appealBlock('No he fet res')),
        ModerationErrorKind.alreadyAppealed,
      );
    });

    test('409: el compte ja no està bloquejat', () async {
      final service = await serviceReturning(
        _json({'message': 'Your account is not blocked'}, 409),
      );
      expect(
        await kindOf(service.appealBlock('No he fet res')),
        ModerationErrorKind.notBlocked,
      );
    });
  });

  group('accountBlockedIn', () {
    test('només el 403 amb errorCode account_blocked', () {
      expect(
        accountBlockedIn(_json({'errorCode': 'account_blocked'}, 403)),
        const AccountRestriction(),
      );
      expect(accountBlockedIn(_json({'errorCode': 'x'}, 403)), isNull);
      expect(
        accountBlockedIn(_json({'errorCode': 'account_blocked'}, 400)),
        isNull,
      );
      expect(accountBlockedIn(http.Response('no json', 403)), isNull);
    });
  });
}
