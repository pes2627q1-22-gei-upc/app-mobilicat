import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/profile/model/user_profile.dart';
import 'package:app_mobilicat/features/profile/view/edit_profile_screen.dart';
import 'package:app_mobilicat/features/profile/view/profile_screen.dart';
import 'package:app_mobilicat/features/profile/viewmodel/profile_viewmodel.dart';
import 'package:app_mobilicat/features/profile/widgets/profile_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// PNG d'1x1 píxel.
final Uint8List _png = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk'
    '+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  ),
);

const _anna = UserProfile(
  userId: 'u1',
  nickname: 'anna',
  email: 'anna@example.com',
  name: 'Anna',
);

class _Backend {
  final account = <String, Object?>{
    'userId': 'u1',
    'nickname': 'anna',
    'email': 'anna@example.com',
    'preferredName': 'Anna Puig',
    'bio': null,
    'birthDate': null,
    'role': 'USER',
  };
  final calls = <String>[];

  /// Si no és null, la pujada de la foto espera aquest completer.
  Completer<void>? holdUpload;
  int uploadStatus = 204;

  late final client = MockClient((request) async {
    final path = request.url.path;
    calls.add('${request.method} $path');
    if (path == '/me' && request.method != 'DELETE') {
      if (request.method == 'PATCH') {
        account.addAll(jsonDecode(request.body) as Map<String, dynamic>);
      }
      return http.Response.bytes(
        utf8.encode(jsonEncode(account)),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    if (path == '/me/avatar' && request.method == 'PUT') {
      await holdUpload?.future;
      return http.Response('', uploadStatus);
    }
    if (path.endsWith('/avatar') && request.method == 'GET') {
      return http.Response('', 404);
    }
    return http.Response('', 204);
  });
}

ProfileViewModel _viewModel(_Backend backend) {
  final session = SessionService(client: backend.client);
  return ProfileViewModel(
    authApiService: AuthApiService(client: backend.client, session: session),
    session: session,
  );
}

Future<void> _pump(
  WidgetTester tester,
  ProfileViewModel viewModel, {
  required Future<Uint8List?> Function() pick,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: ProfileScreen(viewModel: viewModel, pickPicture: pick),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'access_token': 'access',
      'refresh_token': 'refresh',
    });
  });

  testWidgets('tocar la foto la canvia i la desa a l’instant', (tester) async {
    final backend = _Backend();
    final viewModel = _viewModel(backend);
    addTearDown(viewModel.dispose);
    await _pump(tester, viewModel, pick: () async => _png);

    await tester.tap(find.byType(ProfileAvatar));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Triar de la galeria'));
    await tester.pumpAndSettle();

    expect(backend.calls, contains('PUT /me/avatar'));
    expect(viewModel.profile?.picture, _png);
    expect(
      tester.widget<ProfileAvatar>(find.byType(ProfileAvatar)).picture,
      _png,
    );
    expect(find.text('Foto de perfil actualitzada.'), findsOneWidget);
    expect(find.byKey(ProfileAvatar.progressKey), findsNothing);
    // Només la foto: no es toca res més del compte.
    expect(backend.calls.where((c) => c == 'PATCH /me'), isEmpty);
  });

  testWidgets('mentre es desa hi ha progrés i els tocs s’ignoren', (
    tester,
  ) async {
    final backend = _Backend()..holdUpload = Completer<void>();
    final viewModel = _viewModel(backend);
    addTearDown(viewModel.dispose);
    var picks = 0;
    await _pump(
      tester,
      viewModel,
      pick: () async {
        picks++;
        return _png;
      },
    );

    await tester.tap(find.byType(ProfileAvatar));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Triar de la galeria'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byKey(ProfileAvatar.progressKey), findsOneWidget);

    // Un altre toc a la foto no obre res.
    await tester.tap(find.byType(ProfileAvatar), warnIfMissed: false);
    await tester.pump();
    expect(find.text('Triar de la galeria'), findsNothing);
    expect(picks, 1);

    backend.holdUpload!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(ProfileAvatar.progressKey), findsNothing);
    expect(backend.calls.where((c) => c == 'PUT /me/avatar'), hasLength(1));
  });

  testWidgets('si el servidor ho rebutja, es mostra l’error', (tester) async {
    final backend = _Backend()..uploadStatus = 413;
    final viewModel = _viewModel(backend);
    addTearDown(viewModel.dispose);
    await _pump(tester, viewModel, pick: () async => _png);

    await tester.tap(find.byType(ProfileAvatar));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Triar de la galeria'));
    await tester.pumpAndSettle();

    expect(find.text('La foto és massa gran.'), findsOneWidget);
    expect(find.text('Foto de perfil actualitzada.'), findsNothing);
    expect(viewModel.profile?.picture, isNull);
    expect(find.byKey(ProfileAvatar.progressKey), findsNothing);
  });

  testWidgets('si no es tria cap foto no es desa res', (tester) async {
    final backend = _Backend();
    final viewModel = _viewModel(backend);
    addTearDown(viewModel.dispose);
    await _pump(tester, viewModel, pick: () async => null);

    await tester.tap(find.byType(ProfileAvatar));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Triar de la galeria'));
    await tester.pumpAndSettle();

    expect(
      backend.calls.where((c) => c.contains('avatar') && !c.startsWith('GET')),
      isEmpty,
    );
    expect(find.text('Foto de perfil actualitzada.'), findsNothing);
  });

  testWidgets('es pot eliminar la foto', (tester) async {
    final backend = _Backend();
    final viewModel = _viewModel(backend);
    addTearDown(viewModel.dispose);
    await _pump(tester, viewModel, pick: () async => _png);

    // Primer es posa una foto.
    await tester.tap(find.byType(ProfileAvatar));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Triar de la galeria'));
    await tester.pumpAndSettle();
    expect(viewModel.profile?.picture, _png);

    await tester.tap(find.byType(ProfileAvatar));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar la foto'));
    await tester.pumpAndSettle();

    expect(backend.calls, contains('DELETE /me/avatar'));
    expect(viewModel.profile?.picture, isNull);
  });

  testWidgets('desa sobre el perfil d’ara, no sobre el d’abans de triar', (
    tester,
  ) async {
    final backend = _Backend();
    final viewModel = _viewModel(backend);
    addTearDown(viewModel.dispose);
    final gallery = Completer<Uint8List?>();
    await _pump(tester, viewModel, pick: () => gallery.future);

    await tester.tap(find.byType(ProfileAvatar));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Triar de la galeria'));
    await tester.pump();

    // Mentrestant el perfil canvia (el nom, des d'un altre lloc).
    final current = viewModel.profile!;
    final error = await viewModel.saveProfile(current.copyWith(name: 'Maria'));
    expect(error, isNull);

    gallery.complete(_png);
    await tester.pumpAndSettle();

    // La foto no desfà el canvi de nom.
    expect(viewModel.profile?.name, 'Maria');
    expect(viewModel.profile?.picture, _png);
    expect(backend.account['preferredName'], 'Maria');
  });

  testWidgets('l’editor continua desant només amb «Desar»', (tester) async {
    var saved = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: EditProfileScreen(
          profile: _anna,
          onSave: (_) async {
            saved++;
            return null;
          },
          pickPicture: () async => _png,
        ),
      ),
    );

    await tester.tap(find.byType(ProfileAvatar));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Triar de la galeria'));
    await tester.pumpAndSettle();
    expect(saved, 0);

    await tester.tap(find.text('Desar'));
    await tester.pumpAndSettle();
    expect(saved, 1);
  });
}
