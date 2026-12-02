import 'package:app_mobilicat/features/home/widgets/mobilicat_watermark_widget.dart';
import 'package:app_mobilicat/features/home/widgets/search_bar_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Home / Map Widgets', () {
    testWidgets('SearchBarWidget displays hint and correct icons', (
      tester,
    ) async {
      String? query;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SearchBarWidget(onChanged: (val) => query = val),
          ),
        ),
      );

      expect(find.text('On vols anar?'), findsOneWidget);
      expect(find.byIcon(Icons.location_on), findsOneWidget);
      // L'avatar ja no és a la barra de cerca: el perfil és a la barra
      // inferior.
      expect(find.byIcon(Icons.person), findsNothing);

      await tester.enterText(find.byType(TextField), 'Diagonal');
      expect(query, 'Diagonal');
    });

    testWidgets('MobilicatWatermarkWidget renders logo image asset', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: MobilicatWatermarkWidget())),
      );

      expect(find.byType(Image), findsOneWidget);
    });
  });
}
