import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/services/api_geocoder_service.dart';
import 'package:app_mobilicat/features/home/services/fallback_geocoder_service.dart';
import 'package:app_mobilicat/features/home/services/geocoder_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

class _FakeGeocoder implements GeocoderService {
  _FakeGeocoder(String source)
    : result = PlaceSearchResult(const [], attribution: source);

  final PlaceSearchResult result;
  final calls = <(String, LatLng?)>[];
  Object? error;
  bool disposed = false;

  @override
  Future<PlaceSearchResult> autocomplete(String text, {LatLng? near}) async {
    calls.add((text, near));
    // Els errors de xarxa no són tots Exception.
    // ignore: only_throw_errors
    if (error case final error?) throw error;
    return result;
  }

  @override
  void dispose() => disposed = true;
}

void main() {
  const here = LatLng(41.3870, 2.1700);

  late _FakeGeocoder api;
  late _FakeGeocoder icgc;
  late SessionService session;
  late DateTime now;
  late FallbackGeocoderService service;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    api = _FakeGeocoder('api');
    icgc = _FakeGeocoder('icgc');
    now = DateTime(2026, 12, 13, 10);
    session = SessionService(
      client: MockClient((_) async => http.Response('', 204)),
    );
    await session.signIn(accessToken: 'tok', refreshToken: 'ref');
    service = FallbackGeocoderService(
      api: api,
      icgc: icgc,
      session: session,
      now: () => now,
    );
  });

  Future<String?> search(String text) async =>
      (await service.autocomplete(text, near: here)).attribution;

  test('amb sessió fa servir l’API, amb el punt de referència', () async {
    expect(await search('sants'), 'api');

    expect(api.calls, [('sants', here)]);
    expect(icgc.calls, isEmpty);
  });

  test('sense resultats a l’API no torna a cercar a l’ICGC', () async {
    expect((await service.autocomplete('xyzxyz')).places, isEmpty);
    expect(icgc.calls, isEmpty);
  });

  test('un convidat fa servir l’ICGC', () async {
    await session.signOut();

    expect(await search('sants'), 'icgc');
    expect(api.calls, isEmpty);

    // En iniciar sessió, l'API s'utilitza de seguida.
    await session.signIn(accessToken: 'tok', refreshToken: 'ref');
    expect(await search('sants'), 'api');
  });

  for (final (name, error) in <(String, Object)>[
    ('401', const ApiGeocoderException(401)),
    ('404', const ApiGeocoderException(404)),
    ('429', const ApiGeocoderException(429)),
    ('503', const ApiGeocoderException(503)),
    ('temps esgotat', TimeoutException('massa lent')),
    ('sense connexió', http.ClientException('sense xarxa')),
    ('resposta no vàlida', const FormatException('html')),
  ]) {
    test('si l’API falla ($name), respon l’ICGC i l’API descansa', () async {
      api.error = error;

      expect(await search('sants'), 'icgc');
      expect(await search('sants estació'), 'icgc');
      // El segon text no torna a esperar l'API.
      expect(api.calls, hasLength(1));

      api.error = null;
      now = now.add(FallbackGeocoderService.apiRetryDelay);
      expect(await search('sants'), 'api');
    });
  }

  test('un 400 només afecta aquell text', () async {
    api.error = const ApiGeocoderException(400);
    expect(await search('sants'), 'icgc');

    api.error = null;
    expect(await search('sants estació'), 'api');
  });

  test('els textos que l’API no accepta van directament a l’ICGC', () async {
    expect(await search('Ur'), 'icgc');
    expect(await search('a' * 101), 'icgc');
    expect(api.calls, isEmpty);
  });

  test('si també falla l’ICGC, es llança l’error', () async {
    api.error = const ApiGeocoderException(503);
    icgc.error = http.ClientException('sense xarxa');

    await expectLater(search('sants'), throwsA(isA<http.ClientException>()));
  });

  test('dispose tanca els dos serveis', () {
    service.dispose();
    expect(api.disposed, isTrue);
    expect(icgc.disposed, isTrue);
  });
}
