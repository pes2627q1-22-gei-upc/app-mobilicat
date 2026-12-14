import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/incidents/model/incident_vote.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('IncidentVotes', () {
    test('llegeix els vots dins de votes o al mateix nivell', () {
      expect(
        IncidentVotes.fromJson(const {
          'votes': {'useful': 4, 'not_useful': 1},
          'my_vote': 'USEFUL',
        }),
        const IncidentVotes(
          useful: 4,
          notUseful: 1,
          myVote: IncidentVote.useful,
        ),
      );
      expect(
        IncidentVotes.fromJson(const {
          'useful': 2,
          'notUseful': 3,
          'myVote': 'not_useful',
        }),
        const IncidentVotes(
          useful: 2,
          notUseful: 3,
          myVote: IncidentVote.notUseful,
        ),
      );
    });

    test('sense vots: zero i cap vot propi', () {
      expect(IncidentVotes.fromJson(const {}), const IncidentVotes());
      expect(
        IncidentVotes.fromJson(const {'useful': -2, 'my_vote': 'MAYBE'}),
        const IncidentVotes(),
      );
    });

    test('votar, canviar el vot i treure’l', () {
      const start = IncidentVotes(useful: 2, notUseful: 1);

      final useful = start.withMyVote(IncidentVote.useful);
      expect(
        useful,
        const IncidentVotes(
          useful: 3,
          notUseful: 1,
          myVote: IncidentVote.useful,
        ),
      );

      final changed = useful.withMyVote(IncidentVote.notUseful);
      expect(
        changed,
        const IncidentVotes(
          useful: 2,
          notUseful: 2,
          myVote: IncidentVote.notUseful,
        ),
      );

      expect(changed.withMyVote(null), start);
    });
  });

  group('IncidentReport', () {
    test('llegeix els vots de GET /incidents', () {
      final incident = IncidentReport.fromJson(const {
        'incidentId': 'inc-1',
        'type': 'DELAY',
        'source': 'COMMUNITY',
        'votes': {'useful': 5, 'not_useful': 0},
        'my_vote': 'USEFUL',
      });

      expect(incident.votes.useful, 5);
      expect(incident.votes.myVote, IncidentVote.useful);
      expect(incident.canBeRated, isTrue);
    });

    test('copyWithVotes només canvia els vots', () {
      final incident = IncidentReport.fromJson(const {
        'incidentId': 'inc-1',
        'type': 'DETOUR',
        'isMine': true,
      });

      final voted = incident.copyWithVotes(const IncidentVotes(useful: 1));

      expect(voted.id, 'inc-1');
      expect(voted.isMine, isTrue);
      expect(voted.type, IncidentType.detour);
      expect(voted.votes.useful, 1);
    });
  });
}
