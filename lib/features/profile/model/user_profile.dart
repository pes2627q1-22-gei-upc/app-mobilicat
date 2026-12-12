import 'package:app_mobilicat/features/profile/model/user_reputation.dart';
import 'package:flutter/foundation.dart';

/// Perfil de l'usuari identificat.
///
/// Les dades del compte venen de `GET /me` i es canvien amb `PATCH /me`. La
/// foto va a part: `GET /users/{userId}/avatar` i `PUT /me/avatar`.
@immutable
class UserProfile {
  const UserProfile({
    required this.userId,
    required this.nickname,
    required this.email,
    required this.name,
    this.bio,
    this.birthday,
    this.picture,
    this.reputation,
    this.isAdmin = false,
  });

  /// Construeix el perfil a partir de la resposta de `GET /me` (o de
  /// `PATCH /me`). La foto no hi és: es carrega a part.
  factory UserProfile.fromAccount(Map<String, dynamic> json) {
    final nickname = json['nickname']?.toString() ?? '';
    final preferredName = json['preferredName']?.toString().trim() ?? '';
    final bio = json['bio']?.toString().trim() ?? '';
    final birthDate = json['birthDate']?.toString();

    return UserProfile(
      userId: json['userId']?.toString() ?? '',
      nickname: nickname,
      email: json['email']?.toString() ?? '',
      name: preferredName.isEmpty ? nickname : preferredName,
      bio: bio.isEmpty ? null : bio,
      birthday: birthDate == null ? null : DateTime.tryParse(birthDate),
      reputation: UserReputation.tryParse(json['reputation']),
      isAdmin: json['role'] == 'ADMIN',
    );
  }

  final String userId;

  /// Nom d'usuari per iniciar sessió.
  final String nickname;
  final String email;

  /// Nom que es mostra (preferredName al backend).
  final String name;
  final String? bio;

  /// Data de naixement, a les 00:00 del dia (birthDate al backend).
  final DateTime? birthday;

  /// Imatge de perfil (JPEG, PNG o WebP), si l'usuari n'ha triat una.
  final Uint8List? picture;

  /// Reputació per les valoracions de les seves incidències; null mentre el
  /// backend no la retorni.
  final UserReputation? reputation;

  /// Pot obrir el panell d'administració (`role` al backend).
  final bool isAdmin;

  /// Inicials per a l'avatar quan no hi ha foto.
  String get initials {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    final letters = words.take(2).map((word) => word[0].toUpperCase());
    return letters.join();
  }

  UserProfile copyWith({
    String? nickname,
    String? email,
    String? name,
    String? bio,
    DateTime? birthday,
    Uint8List? picture,
    bool clearBio = false,
    bool clearBirthday = false,
    bool clearPicture = false,
  }) {
    return UserProfile(
      userId: userId,
      nickname: nickname ?? this.nickname,
      email: email ?? this.email,
      name: name ?? this.name,
      bio: clearBio ? null : (bio ?? this.bio),
      birthday: clearBirthday ? null : (birthday ?? this.birthday),
      picture: clearPicture ? null : (picture ?? this.picture),
      reputation: reputation,
      isAdmin: isAdmin,
    );
  }

  /// El cos de `PATCH /me` per passar d'[original] a aquest perfil: només
  /// els camps que han canviat. Una bio buida o una data esborrada van a
  /// null. La foto no hi és: va amb `PUT /me/avatar`.
  Map<String, Object?> changesSince(UserProfile original) {
    final bio = _blankToNull(this.bio);
    final birthDate = _dateOrNull(birthday);
    return {
      if (nickname != original.nickname) 'nickname': nickname,
      if (email != original.email) 'email': email,
      if (name != original.name) 'preferredName': name,
      if (bio != _blankToNull(original.bio)) 'bio': bio,
      if (birthDate != _dateOrNull(original.birthday)) 'birthDate': birthDate,
    };
  }

  static String? _blankToNull(String? text) {
    final trimmed = text?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  /// La data com la vol el backend: YYYY-MM-DD.
  static String? _dateOrNull(DateTime? date) {
    if (date == null) return null;
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year.toString().padLeft(4, '0')}-'
        '${two(date.month)}-${two(date.day)}';
  }
}
