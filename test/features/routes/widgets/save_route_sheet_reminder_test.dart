import 'package:app_mobilicat/features/routes/widgets/save_route_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/sample_itinerary.dart';

void main() {
  Future<List<SaveRouteRequest>> pumpSheet(
    WidgetTester tester, {
    bool permission = true,
    bool enabled = true,
    List<int>? permissionCalls,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final requests = <SaveRouteRequest>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SaveRouteSheet(
            itinerary: sampleItinerary(DateTime(2026, 11, 18)),
            onSave: (request) async => requests.add(request),
            requestNotificationPermission: () async {
              permissionCalls?.add(1);
              return permission;
            },
            notificationsEnabled: () => enabled,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return requests;
  }

  Future<void> chooseReminder(WidgetTester tester, String option) async {
    await tester.tap(find.byKey(const Key('reminder-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  testWidgets('per defecte no hi ha avís i es pot triar 5, 10, 15 o 30 min', (
    tester,
  ) async {
    final requests = await pumpSheet(tester);
    expect(find.text('Sense avís'), findsOneWidget);

    await tester.tap(find.byKey(const Key('reminder-dropdown')));
    await tester.pumpAndSettle();
    for (final minutes in [5, 10, 15, 30]) {
      expect(find.text('$minutes minuts abans'), findsWidgets);
    }
    await tester.tap(find.text('Sense avís').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Desa'));
    await tester.pumpAndSettle();
    expect(requests.single.reminderMinutes, isNull);
  });

  testWidgets('en triar un avís es demana permís i es desa amb la ruta', (
    tester,
  ) async {
    final calls = <int>[];
    final requests = await pumpSheet(tester, permissionCalls: calls);

    await chooseReminder(tester, '15 minuts abans');
    expect(calls, hasLength(1));
    expect(find.textContaining('Permet les notificacions'), findsNothing);

    await tester.tap(find.text('Desa'));
    await tester.pumpAndSettle();
    expect(requests.single.reminderMinutes, 15);
  });

  testWidgets('si no es dona permís, ho explica', (tester) async {
    await pumpSheet(tester, permission: false);
    await chooseReminder(tester, '10 minuts abans');
    expect(find.textContaining('Permet les notificacions'), findsOneWidget);
  });

  testWidgets('si les notificacions estan desactivades a Preferències', (
    tester,
  ) async {
    final calls = <int>[];
    await pumpSheet(tester, enabled: false, permissionCalls: calls);
    await chooseReminder(tester, '30 minuts abans');
    expect(find.textContaining('desactivades a Preferències'), findsOneWidget);
    expect(calls, isEmpty);
  });
}
