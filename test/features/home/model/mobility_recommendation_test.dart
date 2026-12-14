import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:app_mobilicat/features/home/model/mobility_recommendation.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../widgets/recommendation_samples.dart';

/// Recomanacions proactives (US #30, #334).
void main() {
  tearDown(() => AppLanguage.setForTesting('ca'));

  Map<String, dynamic> validJson() => {
    'id': 'rec_42',
    'origin': {'name': 'Casa', 'lat': 41.387, 'lon': 2.17},
    'destination': {'name': 'Feina', 'type': 'work', 'lat': 41.4, 'lon': 2.19},
    'pattern': {
      'weekdays': ['wednesday', 'monday', 'tuesday'],
      'time': '08:30',
      'timeMode': 'ARRIVE_BY',
      'timesSeen': 12,
      'confidence': 0.85,
    },
    'suggestion': {
      'leaveAt': '2026-12-14T07:20:00Z',
      'vehicleDeparture': '2026-12-14T07:28:00Z',
      'line': {'shortName': 'L3', 'color': '#33A02C', 'textColor': '#FFFFFF'},
      'stopName': 'Plaça Catalunya',
    },
    'reason': 'Hi vas els feiners',
  };

  group('JSON', () {
    test('es llegeix de l’API', () {
      final r = MobilityRecommendation.tryFromJson(validJson())!;
      expect(r.id, 'rec_42');
      expect(r.origin.label, 'Casa');
      expect(r.origin.point!.latitude, 41.387);
      expect(r.destination.label, 'Feina');
      expect(r.destinationKind, FrequentPlaceType.work);
      expect(r.weekdays, [Weekday.monday, Weekday.tuesday, Weekday.wednesday]);
      expect(r.usualMinuteOfDay, 510);
      expect(r.usualTimeLabel, '08:30');
      expect(r.timePreference, TimePreference.arriveBy);
      expect(r.timesSeen, 12);
      expect(r.confidence, 0.85);
      expect(r.reason, 'Hi vas els feiners');
      final s = r.suggestion!;
      expect(s.leaveAt, DateTime.utc(2026, 12, 14, 7, 20));
      expect(s.vehicleDeparture, DateTime.utc(2026, 12, 14, 7, 28));
      expect(s.lineName, 'L3');
      expect(s.lineColor, const Color(0xFF33A02C));
      expect(s.stopName, 'Plaça Catalunya');
    });

    test('toJson i tryFromJson són inversos', () {
      final r = MobilityRecommendation.tryFromJson(validJson())!;
      final again = MobilityRecommendation.tryFromJson(r.toJson())!;
      expect(again.toJson(), r.toJson());
      expect(r.toJson()['pattern'], containsPair('time', '08:30'));
      expect(r.toJson()['destination'], containsPair('type', 'work'));

      final sample = sampleRecommendation();
      expect(
        MobilityRecommendation.tryFromJson(sample.toJson())!.toJson(),
        sample.toJson(),
      );
    });

    test('sense sortida ni punts, la resta es manté', () {
      final json = validJson()
        ..remove('suggestion')
        ..remove('reason')
        ..['origin'] = {'name': 'Casa'};
      final r = MobilityRecommendation.tryFromJson(json)!;
      expect(r.suggestion, isNull);
      expect(r.origin.point, isNull);
      expect(r.reason, isNull);
      expect(r.toJson().containsKey('suggestion'), isFalse);
    });

    test('valors opcionals dolents es descarten sense fallar', () {
      final json = validJson();
      (json['destination'] as Map)['type'] = 'marte';
      (json['pattern'] as Map)
        ..['timeMode'] = 'quan sigui'
        ..['timesSeen'] = 'molts'
        ..['confidence'] = 7;
      json['suggestion'] = {'leaveAt': 'ara mateix'};
      final r = MobilityRecommendation.tryFromJson(json)!;
      expect(r.destinationKind, FrequentPlaceType.custom);
      expect(r.timePreference, TimePreference.departAt);
      expect(r.timesSeen, 0);
      expect(r.confidence, 1);
      expect(r.suggestion, isNull);
    });

    test('una sortida sense línia ni parada és vàlida', () {
      final json = validJson()
        ..['suggestion'] = {'leaveAt': '2026-12-14T07:20:00Z'};
      final s = MobilityRecommendation.tryFromJson(json)!.suggestion!;
      expect(s.lineName, isNull);
      expect(s.stopName, isNull);
      expect(s.vehicleDeparture, isNull);
    });

    test('si falta alguna cosa essencial, no hi ha recomanació', () {
      for (final bad in <Object?>[
        null,
        'x',
        <String, Object>{},
        validJson()..remove('id'),
        validJson()..['id'] = '  ',
        validJson()..remove('origin'),
        validJson()..['destination'] = {'name': ''},
        validJson()..remove('pattern'),
        validJson()..['pattern'] = {'weekdays': <String>[], 'time': '08:30'},
        validJson()
          ..['pattern'] = {
            'weekdays': ['xx'],
            'time': '08:30',
          },
        validJson()
          ..['pattern'] = {
            'weekdays': ['monday'],
            'time': '25:00',
          },
        validJson()
          ..['pattern'] = {
            'weekdays': ['monday'],
            'time': '8h',
          },
        validJson()
          ..['pattern'] = {
            'weekdays': ['monday'],
          },
      ]) {
        expect(MobilityRecommendation.tryFromJson(bad), isNull, reason: '$bad');
      }
    });

    test('listFromJson accepta l’objecte o la llista i salta les dolentes', () {
      final list = [
        validJson(),
        {'id': 'trencada'},
        validJson()..['id'] = 'b',
      ];
      expect(
        MobilityRecommendation.listFromJson({'recommendations': list}),
        hasLength(2),
      );
      expect(MobilityRecommendation.listFromJson(list), hasLength(2));
      expect(MobilityRecommendation.listFromJson(null), isEmpty);
      expect(
        MobilityRecommendation.listFromJson({'recommendations': 3}),
        isEmpty,
      );
    });
  });

  group('textos', () {
    test('el títol depèn del tipus de destí', () {
      expect(sampleRecommendation().title, 'Cap a la feina?');
      expect(
        sampleRecommendation(kind: FrequentPlaceType.home).title,
        'Cap a casa?',
      );
      expect(
        sampleRecommendation(kind: FrequentPlaceType.university).title,
        'Cap a la universitat?',
      );
      expect(
        sampleRecommendation(
          kind: FrequentPlaceType.custom,
          destination: 'Gimnàs',
        ).title,
        'Cap a Gimnàs?',
      );
    });

    test('la frase del patró', () {
      expect(sampleRecommendation().patternText, 'Feiners cap a les 08:30');
      expect(
        sampleRecommendation(weekdays: Weekday.values).patternText,
        'Cada dia cap a les 08:30',
      );
      expect(
        sampleRecommendation(weekdays: [Weekday.wednesday, Weekday.monday])
            .patternText,
        'Dl Dc cap a les 08:30',
      );
      expect(
        sampleRecommendation(timePreference: TimePreference.arriveBy)
            .patternText,
        'Feiners arribant a les 08:30',
      );
      expect(
        sampleRecommendation().explanation,
        'Ho fas habitualment: Feiners cap a les 08:30',
      );
      expect(
        sampleRecommendation().compactText,
        'Hi acostumes a anar: Feiners cap a les 08:30',
      );
      expect(
        sampleRecommendation(
          kind: FrequentPlaceType.custom,
          destination: 'Gimnàs',
        ).compactText,
        'Hi acostumes a anar: Feiners cap a les 08:30',
      );
    });

    test('l’hora habitual té zeros', () {
      final r = MobilityRecommendation.tryFromJson(
        validJson()
          ..['pattern'] = {
            'weekdays': ['monday'],
            'time': '7:05',
          },
      )!;
      expect(r.usualTimeLabel, '07:05');
    });

    test('es tradueix', () {
      AppLanguage.setForTesting('es');
      expect(sampleRecommendation().title, '¿Hacia el trabajo?');
      AppLanguage.setForTesting('en');
      expect(sampleRecommendation().title, 'Heading to work?');
    });
  });

  group('sortida', () {
    RecommendationSuggestion at(Duration d) =>
        RecommendationSuggestion(leaveAt: sampleNow.add(d));

    test('«Surt en X min», arrodonit amunt', () {
      expect(
        at(const Duration(minutes: 10)).headline(sampleNow),
        'Surt en 10 min',
      );
      expect(
        at(const Duration(minutes: 4, seconds: 10)).headline(sampleNow),
        'Surt en 5 min',
      );
      expect(
        at(const Duration(seconds: 1)).headline(sampleNow),
        'Surt en 1 min',
      );
    });

    test('«Surt ara» amb 0 min o menys', () {
      expect(at(Duration.zero).headline(sampleNow), 'Surt ara');
      expect(at(const Duration(minutes: -3)).headline(sampleNow), 'Surt ara');
      expect(at(const Duration(minutes: -3)).minutesUntilLeave(sampleNow), 0);
    });

    test('a partir d’una hora, en hores i minuts', () {
      expect(
        at(const Duration(minutes: 65)).headline(sampleNow),
        'Surt en 1 h 5 min',
      );
    });

    test('caduca quan fa massa que ha passat', () {
      expect(at(const Duration(minutes: -4)).isStale(sampleNow), isFalse);
      expect(at(const Duration(minutes: -6)).isStale(sampleNow), isTrue);
    });
  });
}
