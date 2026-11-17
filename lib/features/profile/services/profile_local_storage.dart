import 'dart:convert';

import 'package:app_mobilicat/features/profile/model/user_profile.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Desa al dispositiu les dades del perfil que el backend encara no guarda
/// (nom editat, bio, data de naixement i foto).
///
/// Les dades es guarden per usuari, de manera que un altre compte al mateix
/// dispositiu no les veu. Quan el backend tingui un endpoint per actualitzar
/// el perfil, aquest és l'únic lloc que caldrà canviar.
class ProfileLocalStorage {
  ProfileLocalStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  String _key(String userId, String field) => 'profile.$userId.$field';

  /// Aplica a [profile] les dades desades al dispositiu.
  Future<UserProfile> applyTo(UserProfile profile) async {
    final id = profile.userId;
    final name = await _storage.read(key: _key(id, 'name'));
    final bio = await _storage.read(key: _key(id, 'bio'));
    final birthday = await _storage.read(key: _key(id, 'birthday'));
    final picture = await _storage.read(key: _key(id, 'picture'));

    return profile.copyWith(
      name: name == null || name.isEmpty ? null : name,
      bio: bio,
      birthday: birthday == null ? null : DateTime.tryParse(birthday),
      picture: picture == null ? null : base64Decode(picture),
    );
  }

  /// Desa els camps editables de [profile].
  Future<void> save(UserProfile profile) async {
    final id = profile.userId;
    await _write(_key(id, 'name'), profile.name);
    await _write(_key(id, 'bio'), profile.bio);

    final birthday = profile.birthday;
    await _write(
      _key(id, 'birthday'),
      birthday == null
          ? null
          : DateTime(
              birthday.year,
              birthday.month,
              birthday.day,
            ).toIso8601String(),
    );

    final picture = profile.picture;
    await _write(
      _key(id, 'picture'),
      picture == null ? null : base64Encode(picture),
    );
  }

  Future<void> _write(String key, String? value) {
    if (value == null || value.isEmpty) return _storage.delete(key: key);
    return _storage.write(key: key, value: value);
  }
}
