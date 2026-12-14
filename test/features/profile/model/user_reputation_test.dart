import 'package:app_mobilicat/features/profile/model/user_profile.dart';
import 'package:app_mobilicat/features/profile/model/user_reputation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ReputationLevel', () {
    test('el nivell depèn dels punts', () {
      expect(ReputationLevel.forPoints(0), ReputationLevel.newcomer);
      expect(ReputationLevel.forPoints(9), ReputationLevel.newcomer);
      expect(ReputationLevel.forPoints(10), ReputationLevel.contributor);
      expect(ReputationLevel.forPoints(50), ReputationLevel.trusted);
      expect(ReputationLevel.forPoints(1000), ReputationLevel.referent);
    });

    test('té noms en català', () {
      expect(ReputationLevel.values.map((level) => level.label), [
        'Nou',
        'Col·laborador',
        'Fiable',
        'Referent',
      ]);
    });
  });

  group('UserReputation', () {
    test('progrés fins al nivell següent', () {
      const reputation = UserReputation(points: 30);

      expect(reputation.level, ReputationLevel.contributor);
      expect(reputation.pointsToNextLevel, 20);
      expect(reputation.progressToNextLevel, 0.5);
    });

    test('al nivell màxim no falta res', () {
      const reputation = UserReputation(points: 400);

      expect(reputation.pointsToNextLevel, isNull);
      expect(reputation.progressToNextLevel, 1);
    });

    test('llegeix el camp reputation de GET /me', () {
      final profile = UserProfile.fromAccount(const {
        'userId': 'u1',
        'nickname': 'anna',
        'email': 'anna@example.com',
        'reputation': {
          'points': 12,
          'incidentsPublished': 5,
          'usefulVotesReceived': 14,
          'notUsefulVotesReceived': 2,
          'arrivalReportsValidated': 3,
        },
      });

      expect(
        profile.reputation,
        const UserReputation(
          points: 12,
          incidentsPublished: 5,
          usefulVotesReceived: 14,
          notUsefulVotesReceived: 2,
          arrivalReportsValidated: 3,
        ),
      );
      // Editar el perfil la conserva.
      expect(profile.copyWith(name: 'Anna').reputation?.points, 12);
    });

    test('sense camp reputation, null', () {
      final profile = UserProfile.fromAccount(const {'userId': 'u1'});

      expect(profile.reputation, isNull);
      expect(UserReputation.tryParse({'level': 'x'}), isNull);
    });
  });
}
