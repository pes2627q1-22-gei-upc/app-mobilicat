/// Fora de la web no hi ha finestra de Google Identity Services.
Future<String?> requestWebAuthCode({
  required String clientId,
  required List<String> scopes,
}) {
  throw UnsupportedError('requestWebAuthCode only exists on the web.');
}
