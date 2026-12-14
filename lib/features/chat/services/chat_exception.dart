import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:app_mobilicat/features/moderation/services/moderation_api_service.dart';

/// Error del xat, amb el missatge per a l'usuari.
///
/// El backend respon els errors del socket com
/// `{ ok: false, error: { statusCode, errorCode, message } }`; els de REST,
/// amb el codi HTTP.
class ChatException implements Exception {
  const ChatException(
    this.message, {
    this.statusCode,
    this.errorCode,
    this.retryAfter,
    this.restriction,
  });

  /// Error d'un ack del socket.
  factory ChatException.fromAckError(Object? error) {
    final map = error is Map ? error : const <String, Object?>{};
    final statusCode = (map['statusCode'] as num?)?.toInt();
    final errorCode = map['errorCode']?.toString();
    final retryMs = (map['retryAfterMs'] as num?)?.toInt();
    final retryAfter = retryMs == null ? null : Duration(milliseconds: retryMs);
    return ChatException(
      _messageFor(statusCode, errorCode, retryAfter),
      statusCode: statusCode,
      errorCode: errorCode,
      retryAfter: retryAfter,
      restriction: errorCode == accountBlockedErrorCode
          ? AccountRestriction.tryParse(map['restriction']) ??
                const AccountRestriction()
          : null,
    );
  }

  /// No hi ha connexió amb el xat o el servidor no ha respost a temps.
  factory ChatException.offline() => ChatException(
    tr('Sense connexió amb el xat. Torna-ho a provar.'),
    errorCode: 'offline',
  );

  /// Missatge per a l'usuari.
  final String message;
  final int? statusCode;

  /// `errorCode` del backend (`duplicate_message`, `rate_limited`...).
  final String? errorCode;

  /// Quan es pot tornar a escriure, si s'ha passat del límit.
  final Duration? retryAfter;

  /// Detall del bloqueig, si el compte està bloquejat (US #276).
  final AccountRestriction? restriction;

  /// El compte està bloquejat i no pot escriure al xat.
  bool get accountBlocked => errorCode == accountBlockedErrorCode;

  /// Cal iniciar sessió (o la sessió ha caducat).
  bool get needsSignIn => statusCode == 401;

  static String _messageFor(
    int? statusCode,
    String? errorCode,
    Duration? retryAfter,
  ) {
    switch (errorCode) {
      case 'duplicate_message':
        return tr('Ja has enviat aquest missatge fa un moment.');
      case 'rate_limited':
        final seconds = retryAfter == null
            ? null
            : (retryAfter.inMilliseconds / 1000).ceil();
        return seconds == null
            ? tr('Massa missatges seguits. Espera una mica.')
            : tr('Massa missatges seguits. Espera {0} s.', [seconds]);
      case 'chat_not_found':
        return tr('Aquesta línia no té xat.');
      case 'too_many_rooms':
        return tr('Tens massa xats oberts. Tanca’n algun.');
      case 'invalid_payload':
        return tr('El missatge no és vàlid.');
      case accountBlockedErrorCode:
        return tr('El teu compte està bloquejat.');
    }
    if (statusCode == 401) return tr('Inicia sessió per escriure al xat.');
    return tr('No s’ha pogut enviar el missatge.');
  }

  @override
  String toString() => message;
}
