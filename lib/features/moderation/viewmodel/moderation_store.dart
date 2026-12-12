import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:app_mobilicat/features/moderation/services/moderation_api_service.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Estat de moderació de l'app (US #276), compartit pel xat, les
/// incidències i l'avís de compte bloquejat.
///
/// - Denunciar: el contingut denunciat s'amaga per a qui l'ha denunciat
///   (es desa al dispositiu, per compte); es pot tornar a mostrar.
/// - Bloqueig: se sap per `GET /me/moderation` o perquè una acció social ha
///   rebut el 403 `account_blocked`.
class ModerationStore extends ChangeNotifier {
  ModerationStore({ModerationApiService? service, SessionService? session})
    : _service = service ?? ModerationApiService(session: session),
      _session = session ?? SessionService.instance {
    _session.addListener(_onSessionChanged);
    _userId = _session.userId;
    unawaited(_loadHidden());
  }

  /// Instància de l'app; els tests la poden substituir.
  static ModerationStore instance = ModerationStore();

  static const String _hiddenKeyPrefix = 'moderation.hidden.v1.';

  final ModerationApiService _service;
  final SessionService _session;

  String? _userId;
  Set<String> _hidden = {};
  final Set<String> _revealed = {};
  AccountRestriction? _restriction;
  BlockAppeal? _blockAppeal;
  bool _disposed = false;

  bool get isSignedIn => _session.isSignedIn;

  /// Null si el compte no està bloquejat (o encara no se sap). Un bloqueig
  /// amb data de fi s'acaba sol, com al backend.
  AccountRestriction? get restriction {
    final until = _restriction?.blockedUntil;
    final ended = until != null && !until.isAfter(DateTime.now());
    return ended ? null : _restriction;
  }

  bool get isBlocked => restriction != null;

  /// La darrera sol·licitud per treure el bloqueig.
  BlockAppeal? get blockAppeal => _blockAppeal;

  /// Si [targetId] s'ha denunciat i no s'ha tornat a mostrar.
  bool isHidden(ReportTargetType type, String targetId) {
    final key = _key(type, targetId);
    return _hidden.contains(key) && !_revealed.contains(key);
  }

  /// Torna a mostrar un contingut denunciat (fins que es tanqui l'app).
  void reveal(ReportTargetType type, String targetId) {
    if (_revealed.add(_key(type, targetId))) _notify();
  }

  /// Demana l'estat de moderació al backend. Si falla, es queda com estava.
  Future<void> refresh() async {
    if (!_session.isSignedIn) return;
    final userId = _userId;
    try {
      final status = await _service.fetchStatus();
      // Mentrestant s'ha canviat de compte: no és el seu estat.
      if (_userId != userId) return;
      _restriction = status.restriction;
      _blockAppeal = status.blockAppeal;
      _notify();
    } on ModerationException catch (error) {
      if (error.kind == ModerationErrorKind.accountBlocked) {
        markBlocked(error.restriction);
      }
    }
  }

  /// Una acció social ha rebut el 403 `account_blocked`.
  void markBlocked([AccountRestriction? restriction]) {
    final next = restriction ?? _restriction ?? const AccountRestriction();
    if (next == _restriction) return;
    _restriction = next;
    _notify();
  }

  /// Envia la denúncia. Si va bé (o ja s'havia denunciat), el contingut
  /// s'amaga per a aquest usuari. Llança [ModerationException] si falla.
  Future<void> report(ContentReport report) async {
    try {
      await _service.report(report);
    } on ModerationException catch (error) {
      if (error.kind == ModerationErrorKind.alreadyReported) {
        await _hide(report.targetType, report.targetId);
      } else if (error.kind == ModerationErrorKind.accountBlocked) {
        markBlocked(error.restriction);
      }
      rethrow;
    }
    await _hide(report.targetType, report.targetId);
  }

  /// Demana que treguin el bloqueig. Llança [ModerationException] si falla.
  Future<void> appealBlock(String message) async {
    try {
      _blockAppeal = await _service.appealBlock(message);
      _notify();
    } on ModerationException catch (error) {
      if (error.kind == ModerationErrorKind.alreadyAppealed &&
          _blockAppeal?.status != AppealStatus.pending) {
        _blockAppeal = const BlockAppeal(status: AppealStatus.pending);
        _notify();
      } else if (error.kind == ModerationErrorKind.notBlocked) {
        _restriction = null;
        _blockAppeal = null;
        _notify();
      }
      rethrow;
    }
  }

  Future<void> _hide(ReportTargetType type, String targetId) async {
    final key = _key(type, targetId);
    _revealed.remove(key);
    if (!_hidden.add(key)) {
      _notify();
      return;
    }
    _notify();
    final userId = _userId;
    if (userId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('$_hiddenKeyPrefix$userId', _hidden.toList());
    } on Object catch (error) {
      debugPrint('No s’han pogut desar els continguts amagats: $error');
    }
  }

  Future<void> _loadHidden() async {
    final userId = _userId;
    if (userId == null) {
      _hidden = {};
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_userId != userId) return;
      _hidden = {
        ..._hidden,
        ...?prefs.getStringList('$_hiddenKeyPrefix$userId'),
      };
      _notify();
    } on Object catch (error) {
      debugPrint('No s’han pogut llegir els continguts amagats: $error');
    }
  }

  void _onSessionChanged() {
    final userId = _session.userId;
    if (userId == _userId) return;
    // Un altre compte (o cap): res del compte anterior.
    _userId = userId;
    _hidden = {};
    _revealed.clear();
    _restriction = null;
    _blockAppeal = null;
    _notify();
    unawaited(_loadHidden());
    unawaited(refresh());
  }

  static String _key(ReportTargetType type, String id) =>
      '${type.apiValue}:$id';

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _session.removeListener(_onSessionChanged);
    super.dispose();
  }
}
