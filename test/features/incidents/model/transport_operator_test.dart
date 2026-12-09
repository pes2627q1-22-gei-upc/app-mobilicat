import 'package:app_mobilicat/features/incidents/model/transport_operator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TransportOperator', () {
    test('es dedueix del sourceId de GET /providers', () {
      expect(TransportOperator.fromSourceId('tmb:tmb'), TransportOperator.tmb);
      expect(TransportOperator.fromSourceId('fgc:fgc'), TransportOperator.fgc);
      expect(
        TransportOperator.fromSourceId('renfe:1071VC'),
        TransportOperator.rodalies,
      );
      expect(TransportOperator.fromSourceId('AMB:44'), TransportOperator.amb);
      expect(
        TransportOperator.fromSourceId('generalitat:bus'),
        TransportOperator.generalitat,
      );
    });

    test('operador desconegut o sense dades: null', () {
      expect(TransportOperator.fromSourceId('bicing:1'), isNull);
      expect(TransportOperator.fromSourceId(''), isNull);
      expect(TransportOperator.fromSourceId(null), isNull);
    });

    test('tots els enllaços són webs https oficials', () {
      for (final operator in TransportOperator.values) {
        for (final uri in [
          operator.complaintsUri,
          operator.customerServiceUri,
        ]) {
          expect(uri.scheme, 'https', reason: '${operator.name}: $uri');
          expect(uri.host, isNotEmpty, reason: '${operator.name}: $uri');
        }
      }
    });

    test('el telèfon es marca sense espais', () {
      expect(TransportOperator.tmb.phoneUri, Uri.parse('tel:900701149'));
      expect(TransportOperator.amb.phoneUri, isNull);
    });
  });
}
