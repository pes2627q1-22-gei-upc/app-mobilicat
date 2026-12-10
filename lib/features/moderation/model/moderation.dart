import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:flutter/material.dart';

/// Què es denuncia (US #276).
enum ReportTargetType {
  chatMessage('CHAT_MESSAGE'),
  incident('INCIDENT');

  ReportTargetType(this.apiValue);

  final String apiValue;

  /// Nom per a l'usuari.
  String get label => switch (this) {
    ReportTargetType.chatMessage => tr('Missatge del xat'),
    ReportTargetType.incident => tr('Incidència'),
  };

  static ReportTargetType? fromApi(Object? raw) {
    final value = raw?.toString().trim().toUpperCase();
    for (final type in values) {
      if (type.apiValue == value) return type;
    }
    return null;
  }
}

/// Per què es denuncia un contingut.
enum ReportReason {
  spam('SPAM', 'Spam', Icons.campaign_outlined),
  offensive(
    'OFFENSIVE',
    'Contingut ofensiu o assetjament',
    Icons.sentiment_very_dissatisfied_outlined,
  ),
  misinformation('MISINFORMATION', 'Informació falsa', Icons.report_outlined),
  other('OTHER', 'Altres', Icons.more_horiz_rounded);

  ReportReason(this.apiValue, this.labelCa, this.icon);

  final String apiValue;
  final String labelCa;
  final IconData icon;

  String get label => tr(labelCa);

  static ReportReason fromApi(Object? raw) {
    final value = raw?.toString().trim().toUpperCase();
    return values.firstWhere(
      (reason) => reason.apiValue == value,
      orElse: () => ReportReason.other,
    );
  }
}

/// Una denúncia nova (`POST /reports`).
@immutable
class ContentReport {
  const ContentReport({
    required this.targetType,
    required this.targetId,
    required this.reason,
    this.comment,
  });

  final ReportTargetType targetType;
  final String targetId;
  final ReportReason reason;

  /// Opcional; com a molt [maxCommentLength] caràcters.
  final String? comment;

  static const int maxCommentLength = 500;

  Map<String, dynamic> toJson() {
    final text = comment?.trim() ?? '';
    return {
      'targetType': targetType.apiValue,
      'targetId': targetId,
      'reason': reason.apiValue,
      if (text.isNotEmpty) 'comment': text,
    };
  }
}

/// Bloqueig del compte per a la part social: xat, incidències, vots i
/// denúncies (#280, #282). La resta de l'app es pot fer servir igual.
@immutable
class AccountRestriction {
  const AccountRestriction({this.reason, this.blockedAt, this.blockedUntil});

  /// Llegeix `restriction` de `GET /me/moderation` o el cos d'un 403
  /// `account_blocked`. Null si no és un bloqueig.
  static AccountRestriction? tryParse(Object? raw) {
    if (raw is! Map) return null;
    if (raw['blocked'] == false) return null;
    return AccountRestriction(
      reason: _text(raw['reason']),
      blockedAt: _date(raw['blockedAt']),
      blockedUntil: _date(raw['blockedUntil']),
    );
  }

  /// Motiu que ha escrit l'administrador, si n'hi ha.
  final String? reason;
  final DateTime? blockedAt;

  /// Null: fins que un administrador el desbloquegi.
  final DateTime? blockedUntil;

  @override
  bool operator ==(Object other) =>
      other is AccountRestriction &&
      other.reason == reason &&
      other.blockedAt == blockedAt &&
      other.blockedUntil == blockedUntil;

  @override
  int get hashCode => Object.hash(reason, blockedAt, blockedUntil);
}

enum AppealStatus {
  pending('PENDING', 'Pendent de resposta'),
  accepted('ACCEPTED', 'Acceptada'),
  rejected('REJECTED', 'Rebutjada');

  AppealStatus(this.apiValue, this.labelCa);

  final String apiValue;
  final String labelCa;

  String get label => tr(labelCa);

  static AppealStatus fromApi(Object? raw) {
    final value = raw?.toString().trim().toUpperCase();
    return values.firstWhere(
      (status) => status.apiValue == value,
      orElse: () => AppealStatus.pending,
    );
  }
}

/// Sol·licitud de l'usuari perquè li treguin el bloqueig (la «refutació»).
/// La decideix un administrador des del panell d'administració (US #283).
@immutable
class BlockAppeal {
  const BlockAppeal({
    required this.status,
    this.appealId,
    this.message,
    this.createdAt,
    this.resolution,
  });

  static BlockAppeal? tryParse(Object? raw) {
    if (raw is! Map) return null;
    return BlockAppeal(
      appealId: _text(raw['appealId']),
      status: AppealStatus.fromApi(raw['status']),
      message: _text(raw['message']),
      createdAt: _date(raw['createdAt']),
      resolution: _text(raw['resolution']),
    );
  }

  final String? appealId;
  final AppealStatus status;

  /// El que ha escrit l'usuari.
  final String? message;
  final DateTime? createdAt;

  /// Resposta de l'administrador, si n'ha escrit.
  final String? resolution;

  static const int minMessageLength = 10;
  static const int maxMessageLength = 1000;
}

/// Estat de moderació de l'usuari (`GET /me/moderation`).
@immutable
class ModerationStatus {
  const ModerationStatus({this.restriction, this.blockAppeal});

  factory ModerationStatus.fromJson(Map<String, dynamic> json) {
    return ModerationStatus(
      restriction: AccountRestriction.tryParse(json['restriction']),
      blockAppeal: BlockAppeal.tryParse(json['blockAppeal']),
    );
  }

  /// Null si el compte no està bloquejat.
  final AccountRestriction? restriction;

  /// La darrera sol·licitud per treure el bloqueig, si n'hi ha.
  final BlockAppeal? blockAppeal;

  bool get isBlocked => restriction != null;
}

String? _text(Object? raw) {
  final value = raw?.toString().trim();
  return value == null || value.isEmpty ? null : value;
}

DateTime? _date(Object? raw) =>
    raw == null ? null : DateTime.tryParse(raw.toString())?.toLocal();
