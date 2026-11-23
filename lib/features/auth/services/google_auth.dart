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

  // La web no admet serverClientId, i sense clientId el plugin falla.
  static final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email', 'profile'],
    clientId: kIsWeb ? webClientId : null,
    serverClientId: kIsWeb ? null : webClientId,
  );

  /// Mòbil: l'ID token del compte que triï l'usuari, o null si cancel·la.
  static Future<String?> signIn() async {
    // Sense la sessió de Google anterior, l'usuari pot triar un altre compte.
    await _googleSignIn.signOut();
    final account = await _googleSignIn.signIn();
    return account == null ? null : await idTokenOf(account);
  }

  /// Web: cada compte que inicia sessió amb el botó de Google.
  static Stream<GoogleSignInAccount> get webAccounts => _googleSignIn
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
