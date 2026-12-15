import 'package:app_mobilicat/features/profile/model/user_reputation.dart';
import 'package:flutter/foundation.dart';

/// El que es veu del perfil d'un altre usuari (`GET /users/{userId}`): mai
/// l'email ni la configuració.
@immutable
class PublicUserProfile {
  const PublicUserProfile({
    required this.userId,
    required this.nickname,
    required this.name,
    this.bio,
    this.birthday,
    this.reputation,
    this.picture,
  });

  /// Null si falta l'id o el nom d'usuari.
  static PublicUserProfile? tryParse(Object? json) {
    if (json is! Map) return null;
    final userId = json['userId'];
    final nickname = json['nickname'];
    if (userId is! String || nickname is! String || nickname.isEmpty) {
      return null;
    }
    final name = json['preferredName']?.toString().trim() ?? '';
    final bio = json['bio']?.toString().trim() ?? '';
    final birthDate = json['birthDate'];
    return PublicUserProfile(
      userId: userId,
      nickname: nickname,
      name: name.isEmpty ? nickname : name,
      bio: bio.isEmpty ? null : bio,
      birthday: birthDate is String ? DateTime.tryParse(birthDate) : null,
      reputation: UserReputation.tryParse(json['reputation']),
    );
  }

  final String userId;

  /// Nom d'usuari (`nickname`).
  final String nickname;

  /// Nom que es mostra (`preferredName`).
  final String name;
  final String? bio;
  final DateTime? birthday;

  /// Null si el backend no la dona.
  final UserReputation? reputation;

  /// Foto de perfil, si en té.
  final Uint8List? picture;

  /// Inicials per a l'avatar quan no hi ha foto.
  String get initials {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    if (words.isEmpty) return '?';
    return words.take(2).map((word) => word[0].toUpperCase()).join();
  }

  PublicUserProfile withPicture(Uint8List? picture) => PublicUserProfile(
    userId: userId,
    nickname: nickname,
    name: name,
    bio: bio,
    birthday: birthday,
    reputation: reputation,
    picture: picture,
  );
}
