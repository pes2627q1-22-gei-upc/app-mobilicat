import 'package:app_mobilicat/core/widgets/system_buttons_area.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<double> bottomOfContent(
    WidgetTester tester, {
    required double systemBar,
    double keyboard = 0,
  }) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = FakeViewPadding(bottom: systemBar);
    tester.view.padding = FakeViewPadding(
      bottom: keyboard > systemBar ? 0 : systemBar,
    );
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => SystemButtonsArea(child: child!),
        home: const Scaffold(body: SizedBox.expand(key: Key('content'))),
      ),
    );
    return tester.getRect(find.byKey(const Key('content'))).bottom;
  }

  testWidgets('el contingut acaba on comencen els botons d’Android', (
    tester,
  ) async {
    expect(await bottomOfContent(tester, systemBar: 48), 752);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('amb gestos l’app ocupa tota la pantalla', (tester) async {
    expect(await bottomOfContent(tester, systemBar: 24), 800);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('amb el teclat obert no es deixa la franja dos cops', (
    tester,
  ) async {
    expect(await bottomOfContent(tester, systemBar: 48, keyboard: 300), 500);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('a l’iPhone no canvia res', (tester) async {
    expect(await bottomOfContent(tester, systemBar: 34), 800);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
