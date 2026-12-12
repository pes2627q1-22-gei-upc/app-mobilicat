import 'dart:convert';
import 'dart:typed_data';

import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/services/auth_local_storage.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/profile/viewmodel/profile_viewmodel.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, //
]);

/// Backend simulat amb el compte de l'Anna: desa el que se li envia i
/// apunta les peticions.
class _FakeBackend {
  _FakeBackend({
    this.meStatus = 200,
    this.patchStatus = 200,
    this.avatarStatus = 204,
    this.avatarGetStatus,
    this.avatar,
  });

  int meStatus;
  int patchStatus;

  /// Resposta de PUT /me/avatar.
  int avatarStatus;

  /// Si no és null, GET de la foto respon amb aquest error.
  int? avatarGetStatus;
  Uint8List? avatar;

  final Map<String, Object?> account = {
    'userId': 'u1',
    'nickname': 'anna',
    'email': 'anna@example.com',
    'preferredName': 'Anna Puig',
    'bio': null,
    'birthDate': null,
  };

  final List<String> calls = [];
  final List<Object?> patchBodies = [];

  late final http.Client client = MockClient((request) async {
    calls.add('${request.method} ${request.url.path}');
    switch ('${request.method} ${request.url.path}') {
      case 'GET /me':
        return meStatus == 200 ? _json(account) : http.Response('', meStatus);
      case 'PATCH /me':
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        patchBodies.add(body);
        if (patchStatus == 409) {
          return _json({'message': 'Nickname already in use'}, 409);
        }
        if (patchStatus != 200) return http.Response('', patchStatus);
        account.addAll(body);
        return _json(account);
      case 'GET /users/u1/avatar':
        final failure = avatarGetStatus;
        if (failure != null) return http.Response('', failure);
        final picture = avatar;
        return picture == null
            ? http.Response('', 404)
            : http.Response.bytes(picture, 200);
      case 'PUT /me/avatar':
        if (avatarStatus == 204) avatar = request.bodyBytes;
        return http.Response('', avatarStatus);
      case 'DELETE /me/avatar':
        avatar = null;
        return http.Response('', 204);
      case 'POST /auth/refresh':
        return http.Response('', 401);
      case 'POST /auth/logout':
        return http.Response('', 204);
    }
    return http.Response('', 404);
  });
}

/// Resposta JSON en UTF-8, com la del backend.
http.Response _json(Object? body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

ProfileViewModel _viewModel(http.Client client) {
  // Una sessió nova per test: la global es compartiria entre tests.
  final session = SessionService(client: client);
  return ProfileViewModel(
    authApiService: AuthApiService(client: client, session: session),
    session: session,
  );
}

Future<ProfileViewModel> _loaded(_FakeBackend backend) async {
  final viewModel = _viewModel(backend.client);
  addTearDown(viewModel.dispose);
  await viewModel.load();
  backend.calls.clear();
  return viewModel;
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'access_token': 'access',
      'refresh_token': 'refresh',
    });
  });

  test('sense sessió mostra la vista per iniciar sessió', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final viewModel = _viewModel(_FakeBackend().client);
    addTearDown(viewModel.dispose);

    await viewModel.load();

    expect(viewModel.status, ProfileStatus.loggedOut);
    expect(viewModel.profile, isNull);
  });

  test('carrega el perfil de /me i la foto', () async {
    final backend = _FakeBackend(avatar: _jpeg)
      ..account['bio'] = 'M’agrada el tren.'
      ..account['birthDate'] = '2003-03-12';
    final viewModel = _viewModel(backend.client);
    addTearDown(viewModel.dispose);

    await viewModel.load();

    expect(viewModel.status, ProfileStatus.loggedIn);
    final profile = viewModel.profile!;
    expect(profile.name, 'Anna Puig');
    expect(profile.nickname, 'anna');
    expect(profile.initials, 'AP');
    expect(profile.bio, 'M’agrada el tren.');
    expect(profile.birthday, DateTime(2003, 3, 12));
    expect(profile.picture, _jpeg);
    expect(backend.calls, ['GET /me', 'GET /users/u1/avatar']);
  });

  test('sense foto, o si no es pot carregar, mostra el perfil', () async {
    for (final avatarGetStatus in [null, 500]) {
      final backend = _FakeBackend(avatarGetStatus: avatarGetStatus);
      final viewModel = _viewModel(backend.client);
      addTearDown(viewModel.dispose);

      await viewModel.load();

      expect(viewModel.status, ProfileStatus.loggedIn);
      expect(viewModel.profile!.picture, isNull);
    }
  });

  test(
    'desar envia només els camps canviats i en mostra el resultat',
    () async {
      final backend = _FakeBackend();
      final viewModel = await _loaded(backend);

      final error = await viewModel.saveProfile(
        viewModel.profile!.copyWith(
          name: 'Anna P.',
          bio: 'M’agrada el tren.',
          birthday: DateTime(2003, 3, 12),
          nickname: 'anna.p',
        ),
      );

      expect(error, isNull);
      expect(backend.patchBodies, [
        {
          'nickname': 'anna.p',
          'preferredName': 'Anna P.',
          'bio': 'M’agrada el tren.',
          'birthDate': '2003-03-12',
        },
      ]);
      final profile = viewModel.profile!;
      expect(profile.name, 'Anna P.');
      expect(profile.nickname, 'anna.p');
      expect(profile.bio, 'M’agrada el tren.');
      expect(profile.birthday, DateTime(2003, 3, 12));
      expect(viewModel.isSaving, isFalse);

      // Una altra sessió de l'app ho llegeix del backend.
      final reopened = _viewModel(backend.client);
      addTearDown(reopened.dispose);
      await reopened.load();
      expect(reopened.profile!.name, 'Anna P.');
      expect(reopened.profile!.bio, 'M’agrada el tren.');
    },
  );

  test('esborrar la bio i la data les envia a null', () async {
    final backend = _FakeBackend()
      ..account['bio'] = 'Hola'
      ..account['birthDate'] = '2003-03-12';
    final viewModel = await _loaded(backend);

    await viewModel.saveProfile(
      viewModel.profile!.copyWith(clearBio: true, clearBirthday: true),
    );

    expect(backend.patchBodies, [
      {'bio': null, 'birthDate': null},
    ]);
    expect(viewModel.profile!.bio, isNull);
    expect(viewModel.profile!.birthday, isNull);
  });

  test('sense canvis no crida el backend', () async {
    final backend = _FakeBackend(avatar: _jpeg);
    final viewModel = await _loaded(backend);

    final error = await viewModel.saveProfile(viewModel.profile!);

    expect(error, isNull);
    expect(backend.calls, isEmpty);
  });

  test('un nickname en ús retorna l’error del camp i no canvia res', () async {
    final backend = _FakeBackend(patchStatus: 409);
    final viewModel = await _loaded(backend);

    final error = await viewModel.saveProfile(
      viewModel.profile!.copyWith(nickname: 'pau'),
    );

    expect(error?.field, ProfileField.nickname);
    expect(viewModel.profile!.nickname, 'anna');
    expect(viewModel.status, ProfileStatus.loggedIn);
  });

  test('una foto nova es puja i una d’esborrada s’elimina', () async {
    final backend = _FakeBackend(avatar: _jpeg);
    final viewModel = await _loaded(backend);

    await viewModel.saveProfile(viewModel.profile!.copyWith(picture: _png));
    expect(backend.calls, ['PUT /me/avatar']);
    expect(backend.avatar, _png);
    expect(viewModel.profile!.picture, _png);

    backend.calls.clear();
    await viewModel.saveProfile(
      viewModel.profile!.copyWith(clearPicture: true),
    );
    expect(backend.calls, ['DELETE /me/avatar']);
    expect(viewModel.profile!.picture, isNull);
  });

  test('si la foto falla, les dades ja es queden desades', () async {
    final backend = _FakeBackend(avatarStatus: 413);
    final viewModel = await _loaded(backend);

    final error = await viewModel.saveProfile(
      viewModel.profile!.copyWith(name: 'Anna P.', picture: _jpeg),
    );

    expect(error?.message, 'La foto és massa gran.');
    expect(viewModel.profile!.name, 'Anna P.');
    expect(viewModel.profile!.picture, isNull);

    // En tornar-ho a provar, només es reintenta la foto.
    backend
      ..avatarStatus = 204
      ..calls.clear();
    final retry = await viewModel.saveProfile(
      viewModel.profile!.copyWith(picture: _jpeg),
    );
    expect(retry, isNull);
    expect(backend.calls, ['PUT /me/avatar']);
    expect(viewModel.profile!.picture, _jpeg);
  });

  test('si la sessió caduca en desar, la tanca i ho avisa', () async {
    final backend = _FakeBackend(patchStatus: 401);
    final viewModel = await _loaded(backend);

    final error = await viewModel.saveProfile(
      viewModel.profile!.copyWith(name: 'Anna P.'),
    );

    expect(error?.message, contains('sessió ha caducat'));
    expect(viewModel.status, ProfileStatus.loggedOut);
    expect(await AuthLocalStorage.hasSession(), isFalse);
  });

  test('si la sessió ha caducat, la tanca i ho avisa', () async {
    final viewModel = _viewModel(_FakeBackend(meStatus: 401).client);
    addTearDown(viewModel.dispose);

    await viewModel.load();

    expect(viewModel.status, ProfileStatus.loggedOut);
    expect(viewModel.takeNotice(), contains('sessió ha caducat'));
    expect(await AuthLocalStorage.hasSession(), isFalse);
  });

  test('si el servidor falla, mostra l’error sense tancar la sessió', () async {
    final viewModel = _viewModel(_FakeBackend(meStatus: 500).client);
    addTearDown(viewModel.dispose);

    await viewModel.load();

    expect(viewModel.status, ProfileStatus.error);
    expect(await AuthLocalStorage.hasSession(), isTrue);
  });

  test('refresh actualitza les dades i conserva la foto; si falla, no canvia '
      'res', () async {
    final backend = _FakeBackend(avatar: _jpeg);
    final viewModel = await _loaded(backend);

    backend.account['reputation'] = {'points': 4};
    await viewModel.refresh();
    expect(viewModel.profile!.reputation!.points, 4);
    expect(viewModel.profile!.picture, _jpeg);

    backend.meStatus = 500;
    await viewModel.refresh();
    expect(viewModel.status, ProfileStatus.loggedIn);
    expect(viewModel.profile!.reputation!.points, 4);
  });

  test('refresh no trepitja el que s’està desant', () async {
    final backend = _FakeBackend();
    final viewModel = await _loaded(backend);

    final refreshing = viewModel.refresh();
    final saving = viewModel.saveProfile(
      viewModel.profile!.copyWith(name: 'Anna P.'),
    );
    await Future.wait([refreshing, saving]);

    expect(viewModel.profile!.name, 'Anna P.');
  });

  test('logout tanca la sessió', () async {
    final viewModel = await _loaded(_FakeBackend());

    await viewModel.logout();

    expect(viewModel.status, ProfileStatus.loggedOut);
    expect(viewModel.profile, isNull);
    expect(await AuthLocalStorage.hasSession(), isFalse);
  });
}
