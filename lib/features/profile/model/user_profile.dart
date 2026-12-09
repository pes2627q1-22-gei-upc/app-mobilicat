import 'package:app_mobilicat/features/profile/model/user_reputation.dart';
import 'package:flutter/foundation.dart';

/// Perfil de l'usuari identificat.
///
/// Les dades del compte (nickname, correu, nom) venen de `GET /auth/me`.
/// La bio, la data de naixement i la foto encara no existeixen al backend:
/// es desen al dispositiu (vegeu ProfileLocalStorage) fins que hi hagi un
/// endpoint per actualitzar el perfil.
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
  });

  /// Construeix el perfil a partir de la resposta de `GET /auth/me`.
  factory UserProfile.fromAccount(Map<String, dynamic> json) {
    final nickname = json['nickname']?.toString() ?? '';
    final preferredName = json['preferredName']?.toString().trim() ?? '';

    return UserProfile(
      userId: json['userId']?.toString() ?? '',
      nickname: nickname,
      email: json['email']?.toString() ?? '',
      name: preferredName.isEmpty ? nickname : preferredName,
      reputation: UserReputation.tryParse(json['reputation']),
    );
  }

  final String userId;

  /// Nom d'usuari per iniciar sessió; no es pot editar.
  final String nickname;
  final String email;

  /// Nom que es mostra (preferredName al backend).
  final String name;
  final String? bio;
  final DateTime? birthday;

  /// Imatge de perfil (JPEG), si l'usuari n'ha triat una.
  final Uint8List? picture;

  /// Reputació per les valoracions de les seves incidències; null mentre el
  /// backend no la retorni.
  final UserReputation? reputation;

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
      nickname: nickname,
      email: email,
      name: name ?? this.name,
      bio: clearBio ? null : (bio ?? this.bio),
      birthday: clearBirthday ? null : (birthday ?? this.birthday),
      picture: clearPicture ? null : (picture ?? this.picture),
      reputation: reputation,
    );
  }
}
