import 'package:app_mobilicat/features/auth/services/google_web_code.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Inici de sessió amb Google, compartit per totes les pantalles.
///
/// Al mòbil, [signIn] obre el selector de comptes. A la web, el `signIn()` de
/// `google_sign_in` no dona cap ID token: s'hi entra amb el botó de Google
/// (`GoogleSignInButton`) i els comptes arriben per [webAccounts].
abstract final class GoogleAuth {
  /// Client ID del client OAuth _Web application_ de Google Cloud.
  ///
  /// És el `clientId` a la web i el `serverClientId` al mòbil, així que és
  /// l'`aud` dels ID tokens a totes les plataformes: l'API l'ha de tenir a
  /// `GOOGLE_CLIENT_IDS`.
  static const webClientId =
      '227617884779-jskhetjqesdori4te5biikr2lpm74odl.'
      'apps.googleusercontent.com';

  /// Permís per crear, canviar i esborrar esdeveniments de Google Calendar.
  static const calendarScope =
      'https://www.googleapis.com/auth/calendar.events';

  static final GoogleSignIn _webSignIn = GoogleSignIn(
    scopes: ['email', 'profile'],
    clientId: webClientId,
  );

  // Un de nou cada cop: el plugin es queda amb els permisos de l'últim que
  // s'ha fet servir, i iniciar sessió no ha de demanar mai el calendari.
  static GoogleSignIn _mobileSignIn({bool calendar = false}) => GoogleSignIn(
    scopes: ['email', 'profile', if (calendar) calendarScope],
    serverClientId: webClientId,
    // Perquè el backend hi pugui escriure també quan l'app és tancada.
    forceCodeForRefreshToken: calendar,
  );

  /// Mòbil: l'ID token del compte que triï l'usuari, o null si cancel·la.
  static Future<String?> signIn() async {
    final account = await _pickAccount(_mobileSignIn());
    return account == null ? null : await idTokenOf(account);
  }

  /// Demana permís per escriure al Google Calendar de l'usuari. Retorna el
  /// codi que espera `PUT /me/google-calendar`, o null si cancel·la.
  static Future<String?> requestCalendarCode() async {
    if (kIsWeb) {
      return await requestWebAuthCode(
        clientId: webClientId,
        scopes: ['openid', 'email', calendarScope],
      );
    }
    final account = await _pickAccount(_mobileSignIn(calendar: true));
    if (account == null) return null;
    final code = account.serverAuthCode;
    if (code == null) {
      throw Exception('No s’ha pogut obtenir el codi de Google.');
    }
    return code;
  }

  static Future<GoogleSignInAccount?> _pickAccount(GoogleSignIn google) async {
    // Sense la sessió de Google anterior, l'usuari pot triar un altre compte.
    await google.signOut();
    return await google.signIn();
  }

  /// Web: cada compte que inicia sessió amb el botó de Google.
  static Stream<GoogleSignInAccount> get webAccounts => _webSignIn
      .onCurrentUserChanged
      .where((account) => account != null)
      .cast<GoogleSignInAccount>();

  /// L'ID token d'un compte, el que espera `POST /auth/google`.
  static Future<String> idTokenOf(GoogleSignInAccount account) async {
    final idToken = (await account.authentication).idToken;
    if (idToken == null) {
      throw Exception('No s’ha pogut obtenir el token de Google.');
    }
    return idToken;
  }
}
