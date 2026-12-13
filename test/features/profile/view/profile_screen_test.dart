import 'dart:convert';
import 'dart:typed_data';

import 'package:app_mobilicat/features/admin/admin_route.dart';
import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/auth/view/change_password_screen.dart';
import 'package:app_mobilicat/features/profile/model/user_profile.dart';
import 'package:app_mobilicat/features/profile/view/edit_profile_screen.dart';
import 'package:app_mobilicat/features/profile/view/profile_screen.dart';
import 'package:app_mobilicat/features/profile/viewmodel/profile_viewmodel.dart';
import 'package:app_mobilicat/features/profile/widgets/profile_avatar.dart';
import 'package:app_mobilicat/features/settings/view/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

ProfileViewModel _viewModel({
  String role = 'USER',
  Map<String, Object?>? Function()? reputation,
}) {
  final account = <String, Object?>{
    'userId': 'u1',
    'nickname': 'anna',
    'email': 'anna@example.com',
    'preferredName': 'Anna Puig',
    'bio': null,
    'birthDate': null,
    'role': role,
  };
  final client = MockClient((request) async {
    if (request.url.path == '/me') {
      if (request.method == 'PATCH') {
        account.addAll(jsonDecode(request.body) as Map<String, dynamic>);
      }
      if (reputation != null) account['reputation'] = reputation();
      return http.Response.bytes(
        utf8.encode(jsonEncode(account)),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    if (request.url.path == '/users/u1/avatar') {
      return http.Response('', 404);
    }
    return http.Response('', 204);
  });
  // Una sessió nova per test: la global es compartiria entre tests.
  final session = SessionService(client: client);
  return ProfileViewModel(
    authApiService: AuthApiService(client: client, session: session),
    session: session,
  );
}

const _anna = UserProfile(
  userId: 'u1',
  nickname: 'anna',
  email: 'anna@example.com',
  name: 'Anna',
);

/// Obre l'editor sobre una pantalla buida. Retorna una funció que dona el
/// que ha retornat amb `Navigator.pop` (null si encara és oberta).
Future<bool? Function()> _openEditor(
  WidgetTester tester, {
  required SaveProfile onSave,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);

  bool? result;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    EditProfileScreen(profile: _anna, onSave: onSave),
              ),
            );
          },
          child: const Text('obrir'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('obrir'));
  await tester.pumpAndSettle();
  return () => result;
}

Future<void> _pumpProfile(WidgetTester tester, ProfileViewModel viewModel) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);

  return tester.pumpWidget(
    MaterialApp(home: ProfileScreen(viewModel: viewModel)),
  );
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'access_token': 'access',
      'refresh_token': 'refresh',
    });
  });

  testWidgets('amb sessió mostra el perfil, preferències i tancar sessió', (
    tester,
  ) async {
    final viewModel = _viewModel();
    addTearDown(viewModel.dispose);

    await _pumpProfile(tester, viewModel);
    await tester.pumpAndSettle();

    expect(find.text('Anna Puig'), findsOneWidget);
    expect(find.text('@anna'), findsOneWidget);
    expect(find.text('anna@example.com'), findsOneWidget);
    expect(find.text('Encara no has escrit res sobre tu.'), findsOneWidget);
    expect(find.text('Editar perfil'), findsOneWidget);
    expect(find.text('Preferències'), findsOneWidget);
    expect(find.text('AP'), findsOneWidget);

    final logout = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Tancar sessió'),
        matching: find.byWidgetPredicate((widget) => widget is FilledButton),
      ),
    );
    expect(logout.style?.backgroundColor?.resolve({}), Colors.red.shade700);
  });

  testWidgets('la reputació s’actualitza en tornar a la pestanya i en '
      'estirar la pantalla', (tester) async {
    var points = 8;
    final viewModel = _viewModel(reputation: () => {'points': points});
    addTearDown(viewModel.dispose);
    Future<void> show({required bool visible}) => tester.pumpWidget(
      MaterialApp(
        home: ProfileScreen(viewModel: viewModel, visible: visible),
      ),
    );

    await show(visible: true);
    await tester.pumpAndSettle();
    expect(find.text('8 punts'), findsOneWidget);

    await show(visible: false);
    points = 10;
    await show(visible: true);
    await tester.pumpAndSettle();
    expect(find.text('10 punts'), findsOneWidget);
    expect(find.text('Col·laborador'), findsOneWidget);

    points = 12;
    await tester.fling(find.text('Anna Puig'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.text('12 punts'), findsOneWidget);
  });

  testWidgets('sense reputació a la resposta, no surt la targeta', (
    tester,
  ) async {
    final viewModel = _viewModel();
    addTearDown(viewModel.dispose);
    await _pumpProfile(tester, viewModel);
    await tester.pumpAndSettle();

    expect(find.text('Anna Puig'), findsOneWidget);
    expect(find.text('Reputació'), findsNothing);
  });

  testWidgets('el panell d’administració només surt als administradors', (
    tester,
  ) async {
    debugAdminPanelAvailable = true;
    addTearDown(() => debugAdminPanelAvailable = null);
    final entry = find.text('Panell d’administració');

    for (final (role, found) in [
      ('USER', findsNothing),
      ('ADMIN', findsOneWidget),
    ]) {
      final viewModel = _viewModel(role: role);
      addTearDown(viewModel.dispose);
      await _pumpProfile(tester, viewModel);
      await tester.pumpAndSettle();
      expect(entry, found);
      await tester.pumpWidget(const SizedBox());
    }

    // A l'app del mòbil no hi ha panell.
    debugAdminPanelAvailable = false;
    final viewModel = _viewModel(role: 'ADMIN');
    addTearDown(viewModel.dispose);
    await _pumpProfile(tester, viewModel);
    await tester.pumpAndSettle();
    expect(entry, findsNothing);
  });

  testWidgets('Preferències obre la configuració amb el mode fosc', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final viewModel = _viewModel();
    addTearDown(viewModel.dispose);

    await _pumpProfile(tester, viewModel);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Preferències'));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Mode fosc'), findsOneWidget);
  });

  testWidgets('Canviar la contrasenya porta el correu del compte', (
    tester,
  ) async {
    final viewModel = _viewModel();
    addTearDown(viewModel.dispose);

    await _pumpProfile(tester, viewModel);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Canviar la contrasenya'));
    await tester.pumpAndSettle();

    final screen = tester.widget<ChangePasswordScreen>(
      find.byType(ChangePasswordScreen),
    );
    expect(screen.email, 'anna@example.com');
  });

  testWidgets('editar el nom i la bio actualitza el perfil', (tester) async {
    final viewModel = _viewModel();
    addTearDown(viewModel.dispose);

    await _pumpProfile(tester, viewModel);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Editar perfil'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nom'),
      'Anna Pons',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Bio'),
      'Viatjo amb FGC cada dia.',
    );
    await tester.tap(find.text('Desar'));
    await tester.pumpAndSettle();

    expect(find.text('Anna Pons'), findsOneWidget);
    expect(find.text('Viatjo amb FGC cada dia.'), findsOneWidget);
    expect(viewModel.profile!.name, 'Anna Pons');
  });

  testWidgets('tancar sessió demana confirmació i torna a la vista inicial', (
    tester,
  ) async {
    final viewModel = _viewModel();
    addTearDown(viewModel.dispose);

    await _pumpProfile(tester, viewModel);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tancar sessió'));
    await tester.pumpAndSettle();
    expect(find.text('Segur que vols tancar la sessió?'), findsOneWidget);

    await tester.tap(find.text('Tancar sessió').last);
    await tester.pumpAndSettle();

    expect(viewModel.status, ProfileStatus.loggedOut);
    expect(find.text('Iniciar sessió'), findsOneWidget);
    expect(find.text('Crear un compte'), findsOneWidget);
  });

  testWidgets('el nom no pot quedar buit', (tester) async {
    final saved = <UserProfile>[];
    final result = await _openEditor(
      tester,
      onSave: (updated) async {
        saved.add(updated);
        return null;
      },
    );

    await tester.enterText(find.widgetWithText(TextFormField, 'Nom'), '  ');
    await tester.tap(find.text('Desar'));
    await tester.pumpAndSettle();

    expect(find.text('El nom no pot estar buit.'), findsOneWidget);
    expect(saved, isEmpty);
    expect(result(), isNull);
  });

  testWidgets('es poden canviar el nom d’usuari i el correu', (tester) async {
    final saved = <UserProfile>[];
    final result = await _openEditor(
      tester,
      onSave: (updated) async {
        saved.add(updated);
        return null;
      },
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nom d’usuari'),
      'anna.p',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Correu electrònic'),
      ' Anna.P@Example.com ',
    );
    await tester.tap(find.text('Desar'));
    await tester.pumpAndSettle();

    expect(saved.single.nickname, 'anna.p');
    expect(saved.single.email, 'anna.p@example.com');
    expect(result(), isTrue);
  });

  testWidgets('un nickname amb format invàlid no es desa', (tester) async {
    final saved = <UserProfile>[];
    await _openEditor(
      tester,
      onSave: (updated) async {
        saved.add(updated);
        return null;
      },
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nom d’usuari'),
      'anna puig',
    );
    await tester.tap(find.text('Desar'));
    await tester.pumpAndSettle();

    expect(
      find.text('Format invàlid (3-30 caràcters permesos)'),
      findsOneWidget,
    );
    expect(saved, isEmpty);
  });

  testWidgets('si el nickname ja és en ús, ho diu al camp i no es tanca', (
    tester,
  ) async {
    final result = await _openEditor(
      tester,
      onSave: (_) async => const ProfileUpdateException(
        'Aquest nom d’usuari ja està en ús.',
        field: ProfileField.nickname,
      ),
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nom d’usuari'),
      'pau',
    );
    await tester.tap(find.text('Desar'));
    await tester.pumpAndSettle();

    expect(find.text('Aquest nom d’usuari ja està en ús.'), findsOneWidget);
    expect(find.byType(EditProfileScreen), findsOneWidget);
    expect(result(), isNull);

    // Es treu en tornar a escriure.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nom d’usuari'),
      'pau.p',
    );
    await tester.pumpAndSettle();
    expect(find.text('Aquest nom d’usuari ja està en ús.'), findsNothing);
  });

  testWidgets('un error sense camp es mostra i deixa tornar-ho a provar', (
    tester,
  ) async {
    await _openEditor(
      tester,
      onSave: (_) async => const ProfileUpdateException('No s’ha pogut desar.'),
    );

    await tester.tap(find.text('Desar'));
    await tester.pumpAndSettle();

    expect(find.text('No s’ha pogut desar.'), findsOneWidget);
    expect(find.text('Desar'), findsOneWidget);
  });

  testWidgets('es pot triar una foto de perfil', (tester) async {
    final picture = Uint8List.fromList(
      base64Decode(
        // PNG d'1x1 píxel.
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk'
        '+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: EditProfileScreen(
          profile: _anna,
          onSave: (_) async => null,
          pickPicture: () async => picture,
        ),
      ),
    );

    await tester.tap(find.byType(ProfileAvatar));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Triar de la galeria'));
    await tester.pumpAndSettle();

    final avatar = tester.widget<ProfileAvatar>(find.byType(ProfileAvatar));
    expect(avatar.picture, picture);
  });

  test('formatBirthday fa servir "de" i "d’" en català', () {
    expect(formatBirthday(DateTime(2003, 3, 12)), '12 de març de 2003');
    expect(formatBirthday(DateTime(1999, 4, 3)), "3 d'abril de 1999");
  });
}
