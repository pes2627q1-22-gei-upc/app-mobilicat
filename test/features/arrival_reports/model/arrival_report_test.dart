import 'package:app_mobilicat/features/arrival_reports/model/arrival_report.dart';
import 'package:flutter_test/flutter_test.dart';

const Map<String, Object?> _full = {
  'reportId': 'rep-1',
  'tripSourceId': 'trip-9',
  'serviceDate': '2026-12-12',
  'stopSequence': 14,
  'headsign': 'Igualada',
  'scheduledArrival': '2026-12-12T08:05:00+01:00',
  'observedAt': '2026-12-12T08:09:12+01:00',
  'delaySeconds': 252,
  'status': 'PUBLISHED',
};

ArrivalReportResult _withDelay(int? seconds) =>
    ArrivalReportResult(delaySeconds: seconds);

void main() {
  group('ArrivalReportRequest', () {
    test('sense directionId, no l’envia', () {
      const request = ArrivalReportRequest(stopId: 's1', routeId: 'r1');
      expect(request.toJson(), {'stopId': 's1', 'routeId': 'r1'});
    });

    test('amb directionId, l’envia', () {
      const request = ArrivalReportRequest(
        stopId: 's1',
        routeId: 'r1',
        directionId: false,
      );
      expect(request.toJson(), {
        'stopId': 's1',
        'routeId': 'r1',
        'directionId': false,
      });
    });
  });

  group('ArrivalReportResult.isAmbiguous', () {
    test('es llegeix del cos', () {
      expect(
        ArrivalReportResult.tryParse({..._full, 'isAmbiguous': true})!
            .isAmbiguous,
        isTrue,
      );
      expect(
        ArrivalReportResult.tryParse({..._full, 'isAmbiguous': false})!
            .isAmbiguous,
        isFalse,
      );
    });

    test('per defecte, fals', () {
      expect(ArrivalReportResult.tryParse(_full)!.isAmbiguous, isFalse);
      expect(const ArrivalReportResult().isAmbiguous, isFalse);
    });
  });

  group('ArrivalReportResult.tryParse', () {
    test('resposta completa', () {
      final result = ArrivalReportResult.tryParse(_full)!;

      expect(result.reportId, 'rep-1');
      expect(result.tripSourceId, 'trip-9');
      expect(result.serviceDate, '2026-12-12');
      expect(result.stopSequence, 14);
      expect(result.headsign, 'Igualada');
      expect(
        result.scheduledArrival!.isAtSameMomentAs(
          DateTime.parse('2026-12-12T08:05:00+01:00'),
        ),
        isTrue,
      );
      expect(
        result.observedAt!.isAtSameMomentAs(
          DateTime.parse('2026-12-12T08:09:12+01:00'),
        ),
        isTrue,
      );
      expect(result.delaySeconds, 252);
      expect(result.delayMinutes, 4);
      expect(result.status, ArrivalReportStatus.published);
    });

    test('resposta parcial: els camps que falten són null', () {
      final result = ArrivalReportResult.tryParse({'status': 'PENDING'})!;

      expect(result.status, ArrivalReportStatus.pending);
      expect(result.headsign, isNull);
      expect(result.scheduledArrival, isNull);
      expect(result.delaySeconds, isNull);
      expect(result.delayText, isNull);
    });

    test('estat desconegut o de tipus estrany: null, sense fallar', () {
      expect(
        ArrivalReportResult.tryParse({'status': 'REJECTED'})!.status,
        isNull,
      );
      expect(ArrivalReportResult.tryParse({'status': 7})!.status, isNull);
    });

    test('valors mal formats no fan fallar', () {
      final result = ArrivalReportResult.tryParse({
        'stopSequence': 'x',
        'scheduledArrival': 'no és una data',
        'delaySeconds': double.nan,
        'headsign': '  ',
      })!;

      expect(result.stopSequence, isNull);
      expect(result.scheduledArrival, isNull);
      expect(result.delaySeconds, isNull);
      expect(result.headsign, isNull);
    });

    test('si no és un objecte, null', () {
      expect(ArrivalReportResult.tryParse(null), isNull);
      expect(ArrivalReportResult.tryParse('hola'), isNull);
      expect(ArrivalReportResult.tryParse([1]), isNull);
    });
  });

  group('delayText', () {
    test('retard', () => expect(_withDelay(252).delayText, '+4 min'));
    test('arrodoneix', () => expect(_withDelay(100).delayText, '+2 min'));
    test('puntual per sota d’un minut', () {
      expect(_withDelay(0).delayText, 'puntual');
      expect(_withDelay(59).delayText, 'puntual');
      expect(_withDelay(-59).delayText, 'puntual');
    });
    test('un minut ja és retard', () {
      expect(_withDelay(60).delayText, '+1 min');
    });
    test('avançat', () {
      expect(_withDelay(-60).delayText, '1 min avançat');
      expect(_withDelay(-240).delayText, '4 min avançat');
    });
  });

  group('summary', () {
    String time(String iso) {
      final local = DateTime.parse(iso).toLocal();
      return '${local.hour.toString().padLeft(2, '0')}:'
          '${local.minute.toString().padLeft(2, '0')}';
    }

    test('complet', () {
      final result = ArrivalReportResult.tryParse(_full)!;
      expect(
        result.summary(),
        'Reportat: ${time('2026-12-12T08:05:00+01:00')} cap a Igualada, +4 min',
      );
    });

    test('sense destí, fa servir el de la sortida triada', () {
      final result = ArrivalReportResult.tryParse({
        'scheduledArrival': '2026-12-12T08:05:00+01:00',
        'delaySeconds': 0,
      })!;
      expect(
        result.summary(fallbackDestination: 'Manresa'),
        'Reportat: ${time('2026-12-12T08:05:00+01:00')} cap a Manresa, puntual',
      );
    });

    test('sense hora ni destí, la línia', () {
      expect(
        const ArrivalReportResult().summary(fallbackLine: 'R5'),
        'Reportat: R5',
      );
    });

    test('sense res', () {
      expect(const ArrivalReportResult().summary(), 'Reportat');
    });
  });
}
