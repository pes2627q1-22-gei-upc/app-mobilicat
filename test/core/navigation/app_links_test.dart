import 'dart:io';

import 'package:app_mobilicat/app.dart';
import 'package:app_mobilicat/core/navigation/app_links.dart';
import 'package:app_mobilicat/features/auth/view/set_password_screen.dart';
import 'package:app_mobilicat/features/share/services/shared_link_opener.dart';
import 'package:app_mobilicat/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const _link = 'https://mobili.cat/reset-password?token=abc.123.d-e_f';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<void> openApp(WidgetTester tester, String route) async {
    tester.platformDispatcher.defaultRouteNameTestValue = route;
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    await tester.pumpWidget(const MobiliCatApp());
    await tester.pumpAndSettle();
  }

  // Android dona l'enllaç sencer; la web, el camí
  for (final link in [_link, _link.replaceFirst('https://mobili.cat', '')]) {
    testWidgets('$link obre l’app a la contrasenya, amb el mapa a sota', (
      tester,
    ) async {
      await openApp(tester, link);

      expect(find.text('Tria una contrasenya nova'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(SetPasswordScreen), findsNothing);
      expect(find.byType(AppShell), findsOneWidget);
    });
  }

  testWidgets('amb l’app ja oberta, l’enllaç hi va a sobre', (tester) async {
    // Com a main(): rep abans els enllaços, i aquest no és seu
    final inbox = SharedLinkInbox();
    tester.binding.addObserver(inbox);
    addTearDown(() => tester.binding.removeObserver(inbox));
    await openApp(tester, '/');
    expect(find.byType(SetPasswordScreen), findsNothing);

    // El que envia Android quan l'app oberta rep un enllaç
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/navigation',
      const JSONMethodCodec().encodeMethodCall(
        const MethodCall('pushRouteInformation', {'location': _link}),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();

    expect(find.text('Tria una contrasenya nova'), findsOneWidget);
  });

  testWidgets('una adreça desconeguda obre la pantalla principal', (
    tester,
  ) async {
    await openApp(tester, '/no-existeix');
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.byType(SetPasswordScreen), findsNothing);
  });

  test('AndroidManifest.xml obre el mateix camí', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:path="$resetPasswordPath"'));
  });
}
