import 'package:app_mobilicat/features/home/widgets/bottom_location_card.dart';
import 'package:app_mobilicat/features/home/widgets/favourite_chips_widget.dart';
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
      expect(find.byIcon(Icons.person), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Diagonal');
      expect(query, 'Diagonal');
    });

    testWidgets(
      'FavouriteChipsWidget renders Casa, Universitat, Feina, Afegir',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: FavouriteChipsWidget())),
        );

        expect(find.text('Casa'), findsOneWidget);
        expect(find.text('Universitat'), findsOneWidget);
        expect(find.text('Feina'), findsOneWidget);
        expect(find.text('Afegir'), findsOneWidget);
      },
    );

    testWidgets('BottomLocationCard renders Barcelona by default', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: BottomLocationCard())),
      );

      expect(find.text('Barcelona'), findsOneWidget);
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
