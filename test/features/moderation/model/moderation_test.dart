import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ContentReport.toJson', () {
    test('envia el tipus, l’id i el motiu en format del backend', () {
      const report = ContentReport(
        targetType: ReportTargetType.chatMessage,
        targetId: 'm1',
        reason: ReportReason.offensive,
        comment: '  insults  ',
      );
      expect(report.toJson(), {
        'targetType': 'CHAT_MESSAGE',
        'targetId': 'm1',
        'reason': 'OFFENSIVE',
        'comment': 'insults',
      });
    });

    test('no envia un comentari buit', () {
      const report = ContentReport(
        targetType: ReportTargetType.incident,
        targetId: 'i1',
        reason: ReportReason.spam,
        comment: '   ',
      );
      expect(report.toJson().containsKey('comment'), isFalse);
    });
  });

  group('AccountRestriction.tryParse', () {
    test('llegeix el motiu i les dates', () {
      final restriction = AccountRestriction.tryParse({
        'reason': 'Spam',
        'blockedAt': '2026-12-01T10:00:00Z',
        'blockedUntil': '2026-12-08T10:00:00Z',
      });
      expect(restriction?.reason, 'Spam');
      expect(restriction?.blockedAt, DateTime.utc(2026, 12, 1, 10).toLocal());
      expect(restriction?.blockedUntil, isNotNull);
    });

    test('null si no és un mapa o diu que no està bloquejat', () {
      expect(AccountRestriction.tryParse(null), isNull);
      expect(AccountRestriction.tryParse('x'), isNull);
      expect(AccountRestriction.tryParse({'blocked': false}), isNull);
    });
  });

  group('ModerationStatus.fromJson', () {
    test('compte bloquejat amb una sol·licitud pendent', () {
      final status = ModerationStatus.fromJson(const {
        'restriction': {'reason': 'Insults'},
        'blockAppeal': {'appealId': 'a1', 'status': 'PENDING'},
      });
      expect(status.isBlocked, isTrue);
      expect(status.restriction?.reason, 'Insults');
      expect(status.blockAppeal?.appealId, 'a1');
      expect(status.blockAppeal?.status, AppealStatus.pending);
    });

    test('compte sense bloqueig', () {
      final status = ModerationStatus.fromJson(const {
        'restriction': null,
        'blockAppeal': null,
      });
      expect(status.isBlocked, isFalse);
      expect(status.blockAppeal, isNull);
    });
  });

  test('els valors desconeguts del backend tenen un valor per defecte', () {
    expect(ReportReason.fromApi('???'), ReportReason.other);
    expect(AppealStatus.fromApi('rejected'), AppealStatus.rejected);
    expect(AppealStatus.fromApi(null), AppealStatus.pending);
    expect(ReportTargetType.fromApi('INCIDENT'), ReportTargetType.incident);
    expect(ReportTargetType.fromApi('X'), isNull);
  });
}
