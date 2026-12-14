import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/incidents/services/incidents_service.dart';
import 'package:app_mobilicat/features/moderation/services/moderation_api_service.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Configuració comuna de tots els tests (la carrega `flutter test`).
///
/// Les fitxes de parada i de línia demanen les incidències al backend. En un
/// test de widgets una petició HTTP real no acaba mai i en deixa el temps
/// d'espera pendent, així que per defecte el backend d'incidències és un de
/// fals que respon a l'instant sense cap incidència. Els tests que en
/// necessiten d'altres en passen un de propi. El mateix per a la moderació
/// (US #276), que el xat i les incidències consulten.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final client = MockClient((_) async => http.Response('[]', 200));
  // Sessió ja restaurada (sense usuari): així no espera l'emmagatzematge
  // segur, que en un test de widgets no respon.
  FlutterSecureStorage.setMockInitialValues({});
  final session = SessionService(client: client);
  await session.restore();
  IncidentsService.instance = IncidentsService(
    client: client,
    session: session,
  );
  SharedPreferences.setMockInitialValues({});
  ModerationStore.instance = ModerationStore(
    service: ModerationApiService(client: client, session: session),
    session: session,
  );
  await testMain();
}
