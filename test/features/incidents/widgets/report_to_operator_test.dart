import 'package:app_mobilicat/features/incidents/model/transport_operator.dart';
import 'package:app_mobilicat/features/incidents/widgets/report_to_operator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<Uri> opened;
  late bool canOpen;

  setUp(() {
    opened = [];
    canOpen = true;
  });

  Future<bool> fakeOpener(Uri uri) async {
    opened.add(uri);
    return canOpen;
  }

  Future<void> pumpButton(
    WidgetTester tester,
    TransportOperator transportOperator,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ReportToOperatorButton(
              transportOperator: transportOperator,
              openLink: fakeOpener,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(ReportToOperatorButton.buttonKey));
    await tester.pumpAndSettle();
  }

  group('Informar l’operador', () {
    testWidgets('el botó obre la fitxa amb els canals oficials', (
      tester,
    ) async {
      await pumpButton(tester, TransportOperator.tmb);

      expect(find.text('Informar TMB'), findsOneWidget);
      expect(find.textContaining('Sortiràs de Mobilicat'), findsOneWidget);
      expect(find.text('Queixes i reclamacions'), findsOneWidget);
      expect(find.text('Atenció al client'), findsOneWidget);
      expect(find.text('Trucar al 900 701 149'), findsOneWidget);
      // Encara no ha sortit de l'app.
      expect(opened, isEmpty);
    });

    testWidgets('queixes: obre la web oficial i tanca la fitxa', (
      tester,
    ) async {
      await pumpButton(tester, TransportOperator.fgc);

      await tester.tap(find.byKey(ReportToOperatorSheet.complaintsKey));
      await tester.pumpAndSettle();

      expect(opened, [TransportOperator.fgc.complaintsUri]);
      expect(find.text('Informar FGC'), findsNothing);
    });

    testWidgets('atenció al client i telèfon', (tester) async {
      await pumpButton(tester, TransportOperator.rodalies);
      await tester.tap(find.byKey(ReportToOperatorSheet.customerServiceKey));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(ReportToOperatorButton.buttonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ReportToOperatorSheet.phoneKey));
      await tester.pumpAndSettle();

      expect(opened, [
        TransportOperator.rodalies.customerServiceUri,
        Uri.parse('tel:900410041'),
      ]);
    });

    testWidgets('sense telèfon públic no surt l’opció de trucar', (
      tester,
    ) async {
      await pumpButton(tester, TransportOperator.amb);

      expect(find.byKey(ReportToOperatorSheet.phoneKey), findsNothing);
    });

    testWidgets('si no es pot obrir, ho diu i no tanca', (tester) async {
      canOpen = false;
      await pumpButton(tester, TransportOperator.tmb);

      await tester.tap(find.byKey(ReportToOperatorSheet.complaintsKey));
      await tester.pumpAndSettle();

      expect(find.text('No s’ha pogut obrir l’enllaç.'), findsOneWidget);
      expect(find.text('Informar TMB'), findsOneWidget);
    });
  });
}
