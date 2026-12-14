import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:flutter/foundation.dart';

/// Dades de l'API d'administració (`/admin`, US #283).

/// Una pàgina d'una llista, amb el total de totes les pàgines.
@immutable
class AdminPage<T> {
  const AdminPage({required this.items, required this.total});

  factory AdminPage.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic> json) read,
  ) {
    final items = json['items'];
    return AdminPage(
      items: [
        if (items is List)
          for (final item in items)
            if (item is Map<String, dynamic>) read(item),
      ],
      total: _int(json['total']),
    );
  }

  final List<T> items;
  final int total;
}

/// Què hi ha pendent (`GET /admin/summary`).
@immutable
class AdminSummary {
  const AdminSummary({
    this.pendingReports = 0,
    this.pendingAppeals = 0,
    this.blockedUsers = 0,
    this.activeIncidents = 0,
  });

  factory AdminSummary.fromJson(Map<String, dynamic> json) => AdminSummary(
    pendingReports: _int(json['pendingReports']),
    pendingAppeals: _int(json['pendingAppeals']),
    blockedUsers: _int(json['blockedUsers']),
    activeIncidents: _int(json['activeIncidents']),
  );

  /// Continguts denunciats sense decidir.
  final int pendingReports;

  /// Sol·licituds per treure un bloqueig sense resposta.
  final int pendingAppeals;
  final int blockedUsers;
  final int activeIncidents;
}

/// Un usuari anomenat en un altre element: l'autor d'un missatge, qui ha
/// informat una incidència...
@immutable
class AdminUserRef {
  const AdminUserRef({
    required this.userId,
    required this.nickname,
    required this.name,
    this.isAdmin = false,
    this.isBlocked = false,
  });

  /// Null si no n'hi ha o si el compte ja no existeix.
  static AdminUserRef? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    return AdminUserRef(
      userId: _text(json['userId']),
      nickname: _text(json['nickname']),
      name: _text(json['preferredName']),
      isAdmin: json['role'] == 'ADMIN',
      isBlocked: json['blocked'] == true,
    );
  }

  final String userId;
  final String nickname;
  final String name;

  /// Els administradors no es poden bloquejar.
  final bool isAdmin;
  final bool isBlocked;
}

/// Un compte de la llista d'usuaris.
@immutable
class AdminUser {
  const AdminUser({
    required this.userId,
    required this.nickname,
    required this.name,
    required this.email,
    this.isAdmin = false,
    this.restriction,
    this.removedContents = 0,
  });

  factory AdminUser.fromJson(Map<String, dynamic> json) => AdminUser(
    userId: _text(json['userId']),
    nickname: _text(json['nickname']),
    name: _text(json['preferredName']),
    email: _text(json['email']),
    isAdmin: json['role'] == 'ADMIN',
    restriction: AccountRestriction.tryParse(json['restriction']),
    removedContents: _int(json['removedContents']),
  );

  final String userId;
  final String nickname;
  final String name;
  final String email;
  final bool isAdmin;

  /// El bloqueig vigent, o null.
  final AccountRestriction? restriction;

  /// Continguts seus que un administrador ha esborrat per una denúncia.
  final int removedContents;

  bool get isBlocked => restriction != null;
}

/// Què s'ha decidit d'una denúncia (`TReportStatus`).
enum AdminReportStatus {
  pending('PENDING'),

  /// S'ha esborrat el contingut.
  resolved('RESOLVED'),

  /// El contingut s'ha deixat com estava.
  dismissed('DISMISSED');

  AdminReportStatus(this.apiValue);

  final String apiValue;
}

/// Una denúncia d'un contingut.
@immutable
class AdminReport {
  const AdminReport({
    required this.reason,
    required this.createdAt,
    this.comment,
    this.reporter,
  });

  factory AdminReport.fromJson(Map<String, dynamic> json) => AdminReport(
    reason: ReportReason.fromApi(json['reason']),
    createdAt: _date(json['createdAt']) ?? DateTime(1970),
    comment: _textOrNull(json['comment']),
    reporter: _textOrNull(json['reporter']),
  );

  final ReportReason reason;
  final DateTime createdAt;
  final String? comment;

  /// Nickname de qui l'ha feta; null si el compte ja no existeix.
  final String? reporter;
}

/// Un contingut denunciat, amb totes les seves denúncies: es decideixen
/// totes alhora.
@immutable
class AdminReportedContent {
  const AdminReportedContent({
    required this.type,
    required this.targetId,
    required this.content,
    required this.exists,
    required this.reports,
    this.author,
    this.line,
    this.resolvedAt,
    this.resolvedBy,
  });

  factory AdminReportedContent.fromJson(Map<String, dynamic> json) {
    final reports = json['reports'];
    return AdminReportedContent(
      type:
          ReportTargetType.fromApi(json['targetType']) ??
          ReportTargetType.chatMessage,
      targetId: _text(json['targetId']),
      content: _text(json['content']),
      exists: json['exists'] == true,
      author: AdminUserRef.tryParse(json['author']),
      line: _textOrNull(json['line']),
      resolvedAt: _date(json['resolvedAt']),
      resolvedBy: _textOrNull(json['resolvedBy']),
      reports: [
        if (reports is List)
          for (final report in reports)
            if (report is Map<String, dynamic>) AdminReport.fromJson(report),
      ],
    );
  }

  final ReportTargetType type;
  final String targetId;

  /// El que deia quan es va denunciar.
  final String content;

  /// Si encara és a l'app (l'autor el pot haver esborrat).
  final bool exists;
  final AdminUserRef? author;

  /// Nom de la línia del xat o de la incidència.
  final String? line;
  final DateTime? resolvedAt;

  /// Nickname de l'administrador que ho va decidir.
  final String? resolvedBy;

  /// De la més nova a la més antiga.
  final List<AdminReport> reports;

  /// Quantes denúncies hi ha de cada motiu, del més repetit al menys.
  List<MapEntry<ReportReason, int>> get reasons {
    final counts = <ReportReason, int>{};
    for (final report in reports) {
      counts.update(report.reason, (count) => count + 1, ifAbsent: () => 1);
    }
    return counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }
}

/// Sol·licitud d'un usuari perquè li treguin el bloqueig.
@immutable
class AdminAppeal {
  const AdminAppeal({
    required this.appealId,
    required this.status,
    required this.message,
    required this.createdAt,
    required this.user,
    required this.restriction,
    this.resolution,
  });

  factory AdminAppeal.fromJson(Map<String, dynamic> json) => AdminAppeal(
    appealId: _text(json['appealId']),
    status: AppealStatus.fromApi(json['status']),
    message: _text(json['message']),
    createdAt: _date(json['createdAt']) ?? DateTime(1970),
    resolution: _textOrNull(json['resolution']),
    user:
        AdminUserRef.tryParse(json['user']) ??
        const AdminUserRef(userId: '', nickname: '', name: ''),
    restriction:
        AccountRestriction.tryParse(json['restriction']) ??
        const AccountRestriction(),
  );

  final String appealId;
  final AppealStatus status;
  final String message;
  final DateTime createdAt;
  final AdminUserRef user;

  /// El bloqueig que demana treure.
  final AccountRestriction restriction;

  /// Resposta de l'administrador.
  final String? resolution;
}

/// Una incidència amb qui l'ha informada.
@immutable
class AdminIncident {
  const AdminIncident({
    required this.incidentId,
    required this.type,
    required this.source,
    required this.status,
    required this.validation,
    required this.description,
    this.line,
    this.stop,
    this.author,
    this.startsAt,
    this.endsAt,
  });

  factory AdminIncident.fromJson(Map<String, dynamic> json) => AdminIncident(
    incidentId: _text(json['incidentId']),
    type: IncidentType.fromApiValue(json['type']),
    source: IncidentSource.fromApiValue(json['source']),
    status: IncidentStatus.fromApiValue(json['status']),
    validation: IncidentValidation.fromApiValue(json['validation']),
    description: _text(json['description']),
    line: _textOrNull(json['line']),
    stop: _textOrNull(json['stop']),
    author: AdminUserRef.tryParse(json['author']),
    startsAt: _date(json['startsAt']),
    endsAt: _date(json['endsAt']),
  );

  final String incidentId;
  final IncidentType type;
  final IncidentSource source;
  final IncidentStatus status;
  final IncidentValidation validation;
  final String description;
  final String? line;
  final String? stop;
  final AdminUserRef? author;
  final DateTime? startsAt;
  final DateTime? endsAt;

  /// Si un administrador la pot confirmar o marcar com a falsa.
  bool get canBeReviewed => source != IncidentSource.official;
}

int _int(Object? raw) => raw is num ? raw.toInt() : 0;

String _text(Object? raw) => raw?.toString() ?? '';

String? _textOrNull(Object? raw) {
  final value = _text(raw).trim();
  return value.isEmpty ? null : value;
}

DateTime? _date(Object? raw) =>
    raw == null ? null : DateTime.tryParse(raw.toString())?.toLocal();
