import 'package:http/http.dart' as http;

/// D'on treu el client autenticat el token d'accés i com el renova.
///
/// La implementa la sessió de l'usuari (SessionService).
abstract interface class AuthTokenProvider {
  /// Token d'accés actual, o null si no hi ha sessió.
  Future<String?> get accessToken;

  /// Renova el token d'accés i retorna el nou, o null si la sessió ja no és
  /// vàlida (en aquest cas la sessió es tanca). Llança una excepció si no es
  /// pot renovar per un error de xarxa.
  Future<String?> refreshAccessToken();
}

/// Client HTTP comú per a les peticions que necessiten l'usuari identificat.
///
/// - Afegeix la capçalera `Authorization: Bearer <token>` a cada petició.
/// - Si el backend respon 401, renova el token una vegada i torna a fer la
///   petició una sola vegada. Si no es pot renovar, retorna el 401 original.
///
/// Les peticions públiques (parades, vehicles...) continuen amb un
/// `http.Client` normal: no cal enviar-hi el token.
class AuthenticatedClient extends http.BaseClient {
  AuthenticatedClient(this._tokens, {http.Client? inner})
    : _inner = inner ?? http.Client(),
      _ownsInner = inner == null;

  final AuthTokenProvider _tokens;
  final http.Client _inner;
  final bool _ownsInner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    // Una http.Request es pot copiar per tornar-la a enviar. Les altres
    // (p. ex. multipart) no es poden repetir, i un 401 es retorna tal qual.
    final retry = request is http.Request ? _copy(request) : null;

    _authorize(request, await _tokens.accessToken);
    final response = await _inner.send(request);
    if (response.statusCode != 401 || retry == null) return response;

    // Es llegeix el cos del 401 per poder-lo retornar si no es renova.
    final body = await response.stream.toBytes();

    final newToken = await _tokens.refreshAccessToken();
    if (newToken == null) {
      return http.StreamedResponse(
        Stream.value(body),
        response.statusCode,
        contentLength: body.length,
        request: response.request,
        headers: response.headers,
        reasonPhrase: response.reasonPhrase,
      );
    }

    _authorize(retry, newToken);
    return await _inner.send(retry);
  }

  void _authorize(http.BaseRequest request, String? token) {
    if (token == null || token.isEmpty) {
      request.headers.remove('Authorization');
    } else {
      request.headers['Authorization'] = 'Bearer $token';
    }
  }

  http.Request _copy(http.Request request) {
    return http.Request(request.method, request.url)
      ..headers.addAll(request.headers)
      ..followRedirects = request.followRedirects
      ..maxRedirects = request.maxRedirects
      ..persistentConnection = request.persistentConnection
      ..bodyBytes = request.bodyBytes;
  }

  @override
  void close() {
    if (_ownsInner) _inner.close();
  }
}
