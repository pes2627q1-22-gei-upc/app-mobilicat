import 'dart:typed_data';

import 'package:app_mobilicat/features/profile/model/user_profile.dart';
import 'package:flutter_test/flutter_test.dart';

const Map<String, Object?> _account = {
  'userId': 'u1',
  'nickname': 'anna',
  'email': 'anna@example.com',
  'preferredName': 'Anna Puig',
  'bio': 'M’agrada el tren.',
  'birthDate': '2003-03-12',
  'isPremium': false,
  'walkingSpeed': 1.4,
  'bikingSpeed': 4.5,
};

Map<String, Object?> _accountWith(Map<String, Object?> changes) => {
  ..._account,
  ...changes,
};

void main() {
  group('fromAccount', () {
    test('llegeix el compte de GET /me', () {
      final profile = UserProfile.fromAccount(_account);

      expect(profile.userId, 'u1');
      expect(profile.nickname, 'anna');
      expect(profile.email, 'anna@example.com');
      expect(profile.name, 'Anna Puig');
      expect(profile.bio, 'M’agrada el tren.');
      expect(profile.birthday, DateTime(2003, 3, 12));
      expect(profile.picture, isNull);
    });

    test('una bio buida o nul·la i una data nul·la són null', () {
      final profile = UserProfile.fromAccount(
        _accountWith({'bio': '  ', 'birthDate': null}),
      );

      expect(profile.bio, isNull);
      expect(profile.birthday, isNull);
      expect(UserProfile.fromAccount(_accountWith({'bio': null})).bio, isNull);
    });
  });

  group('changesSince', () {
    final original = UserProfile.fromAccount(_account);

    test('sense canvis és buit', () {
      expect(original.changesSince(original), isEmpty);
      expect(original.copyWith().changesSince(original), isEmpty);
    });

    test('només inclou els camps canviats, amb els noms del backend', () {
      final updated = original.copyWith(
        name: 'Anna P.',
        nickname: 'anna.p',
        email: 'anna.p@example.com',
        bio: 'Bus i bici',
        birthday: DateTime(2003, 4, 5),
      );

      expect(updated.changesSince(original), {
        'nickname': 'anna.p',
        'email': 'anna.p@example.com',
        'preferredName': 'Anna P.',
        'bio': 'Bus i bici',
        'birthDate': '2003-04-05',
      });
    });

    test('una bio buida o una data esborrada van a null', () {
      final updated = original.copyWith(bio: '   ', clearBirthday: true);

      expect(updated.changesSince(original), {'bio': null, 'birthDate': null});
    });

    test('la mateixa data amb hora no és un canvi', () {
      final updated = original.copyWith(birthday: DateTime(2003, 3, 12, 15));

      expect(updated.changesSince(original), isEmpty);
    });

    test('la foto no va a PATCH /me', () {
      final updated = original.copyWith(
        picture: Uint8List.fromList([0xFF, 0xD8, 0xFF]),
      );

      expect(updated.changesSince(original), isEmpty);
    });
  });
}
