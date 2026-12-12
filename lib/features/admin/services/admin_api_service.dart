import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/admin/model/admin_models.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:http/http.dart' as http;

enum AdminErrorKind {
  /// No hi ha sessió, o ha caducat (401).
  sessionExpired,

  /// El compte no té el rol d'administrador (403).
  forbidden,

  /// Ja no existeix o un altre administrador ja ho ha resolt (404 o 409).
  alreadyDone,

  /// Dades no vàlides (400).
  invalidRequest,

  /// Un altre error del servidor.
  server,

  /// Sense connexió o el servidor no respon a temps.
  connection,
}

class AdminException implements Exception {
  const AdminException(this.kind);

  final AdminErrorKind kind;

  /// Missatge per a l'administrador.
  String get message => switch (kind) {
    AdminErrorKind.sessionExpired => tr(
      'La sessió ha caducat. Torna a iniciar sessió.',
    ),
    AdminErrorKind.forbidden => tr('No tens permís per fer això.'),
    AdminErrorKind.alreadyDone => tr(
      'Ja no hi és o un altre administrador ja ho ha resolt.',
    ),
    AdminErrorKind.invalidRequest => tr(
      'No s’ha pogut enviar. Revisa el que has escrit.',
    ),
    AdminErrorKind.server => tr(
      'El servidor no respon ara mateix. Torna-ho a provar.',
    ),
    AdminErrorKind.connection => tr('No s’ha pogut connectar amb el servidor.'),
  };

  @override
  String toString() => message;
}

/// API d'administració (`/admin`, US #283).
///
/// Amagar el panell a l'app no protegeix res: qui decideix és el backend,
/// que comprova el rol a cada petició i respon 403 a qui no el té.
class AdminApiService {
  AdminApiService({http.Client? client, SessionService? session}) {
    final inner = client ?? http.Client();
    _owned = client == null ? inner : null;
    _client = AuthenticatedClient(
      session ?? SessionService.instance,
      inner: inner,
    );
  }

  /// Elements per pàgina.
  static const int pageSize = 20;

  static const Duration _timeout = Duration(seconds: 20);

  late final AuthenticatedClient _client;
  http.Client? _owned;

  /// Si el compte de la sessió és administrador (`GET /me`).
  Future<({String name, bool isAdmin})> fetchMe() async {
    final json = await _send('GET', '/me');
    return (
      name: (json['preferredName'] ?? json['nickname'] ?? '').toString(),
      isAdmin: json['role'] == 'ADMIN',
    );
  }

  Future<AdminSummary> fetchSummary() async =>
      AdminSummary.fromJson(await _send('GET', '/admin/summary'));

  /// Continguts denunciats. Cada contingut surt una vegada.
  Future<AdminPage<AdminReportedContent>> fetchReports({
    required AdminReportStatus status,
    required int page,
  }) => _fetchPage('/admin/reports', page, {
    'status': status.apiValue,
  }, AdminReportedContent.fromJson);

  /// Decideix totes les denúncies pendents d'un contingut: amb [remove]
  /// l'esborra de l'app; si no, el deixa.
  Future<void> resolveReports(
    AdminReportedContent content, {
    required bool remove,
  }) => _send(
    'POST',
    '/admin/reports/resolve',
    body: {
      'targetType': content.type.apiValue,
      'targetId': content.targetId,
      'decision': remove ? 'REMOVE' : 'KEEP',
    },
  );

  Future<AdminPage<AdminUser>> fetchUsers({
    required int page,
    String search = '',
    bool onlyBlocked = false,
  }) => _fetchPage('/admin/users', page, {
    if (search.isNotEmpty) 'search': search,
    if (onlyBlocked) 'blocked': 'true',
  }, AdminUser.fromJson);

  /// Bloqueja un compte per a la part social. Sense [until], fins que un
  /// administrador el desbloquegi.
  Future<void> blockUser(String userId, {String reason = '', DateTime? until}) {
    return _send(
      'POST',
      '/admin/users/${Uri.encodeComponent(userId)}/block',
      body: {
        if (reason.isNotEmpty) 'reason': reason,
        if (until != null) 'blockedUntil': until.toUtc().toIso8601String(),
      },
    );
  }

  /// Desbloqueja un compte. Si té una sol·licitud pendent, queda acceptada.
  Future<void> unblockUser(String userId) =>
      _send('DELETE', '/admin/users/${Uri.encodeComponent(userId)}/block');

  Future<AdminPage<AdminAppeal>> fetchAppeals({
    required AppealStatus status,
    required int page,
  }) => _fetchPage('/admin/appeals', page, {
    'status': status.apiValue,
  }, AdminAppeal.fromJson);

  /// Respon una sol·licitud. Acceptar-la desbloqueja el compte.
  Future<void> resolveAppeal(
    String appealId, {
    required bool accept,
    String resolution = '',
  }) => _send(
    'POST',
    '/admin/appeals/${Uri.encodeComponent(appealId)}/resolve',
    body: {
      'accept': accept,
      if (resolution.isNotEmpty) 'resolution': resolution,
    },
  );

  Future<AdminPage<AdminIncident>> fetchIncidents({
    required IncidentStatus status,
    required int page,
    IncidentValidation? validation,
    String search = '',
  }) => _fetchPage('/admin/incidents', page, {
    'status': status.apiValue,
    if (validation != null) 'validation': validation.apiValue,
    if (search.isNotEmpty) 'search': search,
  }, AdminIncident.fromJson);

  /// Acaba ara una incidència activa; queda a l'historial.
  Future<void> closeIncident(String incidentId) => _send(
    'POST',
    '/admin/incidents/${Uri.encodeComponent(incidentId)}/close',
  );

  /// Confirma o marca com a falsa una incidència d'un usuari (#250). Les
  /// falses deixen de sortir a l'app. Es pot canviar després.
  Future<void> validateIncident(String incidentId, {required bool isTrue}) =>
      _send(
        'POST',
        '/admin/incidents/${Uri.encodeComponent(incidentId)}/validation',
        body: {
          'validation':
              (isTrue
                      ? IncidentValidation.confirmed
                      : IncidentValidation.dismissed)
                  .apiValue,
        },
      );

  /// Esborra una incidència del tot.
  Future<void> deleteIncident(String incidentId) =>
      _send('DELETE', '/admin/incidents/${Uri.encodeComponent(incidentId)}');

  Future<AdminPage<T>> _fetchPage<T>(
    String path,
    int page,
    Map<String, String> filters,
    T Function(Map<String, dynamic> json) read,
  ) async {
    final json = await _send(
      'GET',
      path,
      query: {...filters, 'page': '$page', 'limit': '$pageSize'},
    );
    return AdminPage.fromJson(json, read);
  }

  /// Fa la petició i retorna el cos; buit si la resposta no en té.
  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, Object?>? body,
  }) async {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    final request = http.Request(
      method,
      Uri.parse('$base$path').replace(queryParameters: query),
    )..headers['Accept'] = 'application/json';
    if (body != null) {
      request
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(_timeout);
    } on Object {
      throw const AdminException(AdminErrorKind.connection);
    }

    final status = response.statusCode;
    if (status < 200 || status >= 300) {
      throw AdminException(switch (status) {
        401 => AdminErrorKind.sessionExpired,
        403 => AdminErrorKind.forbidden,
        404 || 409 => AdminErrorKind.alreadyDone,
        400 => AdminErrorKind.invalidRequest,
        _ => AdminErrorKind.server,
      });
    }
    if (response.bodyBytes.isEmpty) return const {};
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // No és de l'API: es tracta com un error del servidor.
    }
    throw const AdminException(AdminErrorKind.server);
  }

  void dispose() => _owned?.close();
}
