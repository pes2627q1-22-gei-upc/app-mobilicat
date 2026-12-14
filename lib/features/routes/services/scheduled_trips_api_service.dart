import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:http/http.dart' as http;

/// Per què ha fallat una operació amb els trajectes programats.
enum ScheduledTripsErrorKind {
  /// No hi ha sessió o el backend ha respost 401: cal tornar a entrar.
  sessionExpired,

  /// El trajecte (o la ruta desada de la qual ve) ja no existeix (404).
  notFound,

  /// Dades invàlides (400).
  invalidRequest,

  /// Un altre error del servidor.
  server,

  /// Sense connexió o el servidor no respon a temps.
  connection,
}

class ScheduledTripsException implements Exception {
  const ScheduledTripsException(this.kind);

  final ScheduledTripsErrorKind kind;

  /// Missatge per a l'usuari.
  String get message => switch (kind) {
    ScheduledTripsErrorKind.sessionExpired => tr(
      'La sessió ha caducat. Torna a iniciar sessió.',
    ),
    ScheduledTripsErrorKind.notFound => tr(
      'Aquest trajecte o la seva ruta desada ja no existeix.',
    ),
    ScheduledTripsErrorKind.invalidRequest => tr(
      'No s’ha pogut desar aquest trajecte.',
    ),
    ScheduledTripsErrorKind.server => tr(
      'El servidor no respon ara mateix. Torna-ho a provar.',
    ),
    ScheduledTripsErrorKind.connection => tr(
      'No s’ha pogut connectar amb el servidor.',
    ),
  };

  @override
  String toString() => message;
}

/// Trajectes programats de l'usuari: `/me/scheduled-trips` (#271). Totes les
/// peticions necessiten la sessió.
class ScheduledTripsApiService {
  ScheduledTripsApiService({http.Client? client, SessionService? session})
    : _client = client ?? http.Client(),
      _ownsClient = client == null,
      _sessionOverride = session;

  final http.Client _client;
  final bool _ownsClient;
  final SessionService? _sessionOverride;

  // Es resol tard perquè els tests puguin substituir la sessió global.
  SessionService get _session => _sessionOverride ?? SessionService.instance;

  static const String path = '/me/scheduled-trips';

  static const Duration _timeout = Duration(seconds: 30);

  static const _jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  Uri _uri([String? id]) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    final suffix = id == null ? '' : '/${Uri.encodeComponent(id)}';
    return Uri.parse('$base$path$suffix');
  }

  /// GET /me/scheduled-trips
  Future<List<ScheduledTrip>> fetchAll() async {
    final response = await _send(
      (client) => client.get(_uri(), headers: _jsonHeaders),
    );
    final body = _decode(response);
    if (body is! List) {
      throw const ScheduledTripsException(ScheduledTripsErrorKind.server);
    }
    return ScheduledTrip.listFromJson(body);
  }

  /// POST /me/scheduled-trips. Retorna el trajecte amb l'id del backend.
  Future<ScheduledTrip> create(ScheduledTrip trip) async {
    // Les rutes desades només al dispositiu no tenen un id del backend.
    final routeId = trip.favouriteRouteId;
    final response = await _send(
      (client) => client.post(
        _uri(),
        headers: _jsonHeaders,
        body: jsonEncode({
          ..._fields(trip),
          if (routeId != null && _uuid.hasMatch(routeId))
            'favouriteRouteId': routeId,
        }),
      ),
    );
    return _trip(response);
  }

  /// PATCH /me/scheduled-trips/{id}. No envia la ruta desada: no es pot
  /// canviar, i si s'ha esborrat el backend rebutjaria el canvi.
  Future<ScheduledTrip> update(ScheduledTrip trip) async {
    final response = await _send(
      (client) => client.patch(
        _uri(trip.id),
        headers: _jsonHeaders,
        body: jsonEncode(_fields(trip)),
      ),
    );
    return _trip(response);
  }

  /// DELETE /me/scheduled-trips/{id}
  Future<void> delete(String id) async {
    await _send((client) => client.delete(_uri(id), headers: _jsonHeaders));
  }

  /// Els camps que es poden crear i editar. Els opcionals buits s'envien com
  /// a `null`: en un PATCH, un camp que no hi és no canvia.
  Map<String, dynamic> _fields(ScheduledTrip trip) => {
    'name': trip.name,
    'origin': trip.origin.toJson(),
    'destination': trip.destination.toJson(),
    'timeMode': trip.timeMode.apiValue,
    'time': trip.timeLabel,
    'startDate': ScheduledTrip.formatIsoDate(trip.startDate),
    'recurrence': trip.recurrence.apiValue,
    'weekdays': [
      if (trip.recurrence == ScheduledTripRecurrence.weekly)
        for (final day in Weekday.values)
          if (trip.weekdays.contains(day)) day.apiValue,
    ],
    'alertMinutesBefore': trip.alertMinutesBefore,
    'durationMinutes': trip.durationMinutes,
    'syncToGoogle': trip.syncToGoogle,
  };

  /// Envia la petició i converteix els errors en [ScheduledTripsException].
  Future<http.Response> _send(
    Future<http.Response> Function(http.Client client) request,
  ) async {
    final session = _session;
    if (await session.accessToken == null) {
      throw const ScheduledTripsException(
        ScheduledTripsErrorKind.sessionExpired,
      );
    }

    final http.Response response;
    try {
      response = await request(AuthenticatedClient(session, inner: _client))
          .timeout(_timeout);
    } on TimeoutException {
      throw const ScheduledTripsException(ScheduledTripsErrorKind.connection);
    } on http.ClientException {
      throw const ScheduledTripsException(ScheduledTripsErrorKind.connection);
    }

    final status = response.statusCode;
    if (status >= 200 && status < 300) return response;
    throw ScheduledTripsException(switch (status) {
      400 => ScheduledTripsErrorKind.invalidRequest,
      401 => ScheduledTripsErrorKind.sessionExpired,
      404 => ScheduledTripsErrorKind.notFound,
      _ => ScheduledTripsErrorKind.server,
    });
  }

  Object? _decode(http.Response response) {
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      return null;
    }
  }

  ScheduledTrip _trip(http.Response response) {
    final trip = ScheduledTrip.tryFromJson(_decode(response));
    if (trip == null) {
      throw const ScheduledTripsException(ScheduledTripsErrorKind.server);
    }
    return trip;
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
