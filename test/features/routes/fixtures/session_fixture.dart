import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Token d'accés de prova: un JWT sense signatura real amb `sub` = [userId].
String fakeJwt(String userId) {
  String part(Map<String, Object?> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'sub': userId})}.firma';
}

/// Sessió de prova, amb o sense usuari connectat.
Future<SessionService> testSession({
  bool signedIn = true,
  String userId = 'u1',
}) async {
  FlutterSecureStorage.setMockInitialValues({});
  final session = SessionService(
    client: MockClient((_) async => http.Response('', 200)),
  );
  if (signedIn) {
    await session.signIn(accessToken: fakeJwt(userId), refreshToken: 'ref');
  } else {
    await session.restore();
  }
  return session;
}
