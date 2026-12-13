import 'package:app_mobilicat/core/l10n/l10n.dart';

/// El mateix format de nickname que accepta el backend.
final RegExp nicknamePattern = RegExp(r'^[A-Za-z0-9_.]{3,30}$');

/// Valida un nickname per a un camp de formulari: null si és vàlid.
String? validateNickname(String? value) {
  if (value == null || value.trim().isEmpty) {
    return tr('Introdueix un nickname');
  }
  if (!nicknamePattern.hasMatch(value)) {
    return tr('Format invàlid (3-30 caràcters permesos)');
  }
  return null;
}

/// Valida una contrasenya nova per a un camp de formulari: null si és vàlida.
String? validateNewPassword(String? value) {
  if (value == null || value.length < 8) {
    return tr('La contrasenya ha de tenir mínim 8 caràcters');
  }
  return null;
}

/// Valida un correu per a un camp de formulari: null si és vàlid. El
/// backend fa la comprovació completa.
String? validateEmail(String? value) {
  if (value == null || value.trim().isEmpty) {
    return tr('Introdueix el teu correu');
  }
  if (!value.contains('@') || !value.contains('.')) {
    return tr('Introdueix un correu vàlid');
  }
  return null;
}
