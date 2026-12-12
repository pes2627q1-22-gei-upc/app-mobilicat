import 'package:firebase_messaging/firebase_messaging.dart';

/// Text d'una notificació push que arriba amb l'app oberta.
typedef PushNotice = ({String title, String body});

/// El que l'app fa servir de Firebase Cloud Messaging. Els tests en passen
/// una de falsa, perquè Firebase no hi funciona.
abstract interface class PushMessaging {
  /// Demana permís per mostrar notificacions (Android 13 o posterior).
  Future<void> requestPermission();

  /// Identificador d'aquest dispositiu a Firebase, o null si no en té.
  Future<String?> getToken();

  /// Invalida l'identificador: deixa de rebre notificacions.
  Future<void> deleteToken();

  /// Firebase ha canviat l'identificador.
  Stream<void> get onTokenRefresh;

  /// Notificacions que arriben amb l'app oberta: Android no les mostra sol.
  Stream<PushNotice> get onForegroundNotice;
}

class FirebasePushMessaging implements PushMessaging {
  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  @override
  Future<void> requestPermission() => _messaging.requestPermission();

  @override
  Future<String?> getToken() => _messaging.getToken();

  @override
  Future<void> deleteToken() => _messaging.deleteToken();

  @override
  Stream<void> get onTokenRefresh => _messaging.onTokenRefresh;

  @override
  Stream<PushNotice> get onForegroundNotice => FirebaseMessaging.onMessage
      .where((message) => message.notification != null)
      .map(
        (message) => (
          title: message.notification?.title ?? '',
          body: message.notification?.body ?? '',
        ),
      );
}
