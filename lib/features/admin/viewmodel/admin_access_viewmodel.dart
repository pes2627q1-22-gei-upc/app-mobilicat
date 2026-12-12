import 'dart:async';

import 'package:app_mobilicat/features/admin/services/admin_api_service.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:flutter/foundation.dart';

enum AdminAccess {
  checking,

  /// Cal iniciar sessió.
  signedOut,

  /// Hi ha sessió, però el compte no és d'administrador.
  denied,
  granted,

  /// No s'ha pogut comprovar.
  failed,
}

/// Decideix si es pot obrir el panell (#287).
///
/// El rol es demana al backend cada vegada que s'hi entra i cada vegada que
/// canvia el compte de la sessió: no se'n desa cap còpia al dispositiu.
class AdminAccessViewModel extends ChangeNotifier {
  AdminAccessViewModel({required this.api, SessionService? session})
    : _session = session ?? SessionService.instance {
    _session.addListener(_onSessionChanged);
    _userId = _session.userId;
    unawaited(check());
  }

  final AdminApiService api;
  final SessionService _session;

  AdminAccess _access = AdminAccess.checking;
  String? _errorMessage;
  String _userName = '';
  String? _userId;
  bool _disposed = false;

  // Una comprovació d'un compte anterior no compta.
  int _version = 0;

  AdminAccess get access => _access;

  /// Per què no s'ha pogut comprovar.
  String? get errorMessage => _errorMessage;

  /// Nom de l'administrador.
  String get userName => _userName;

  Future<void> check() async {
    final version = ++_version;
    if (!_session.isSignedIn) {
      _set(AdminAccess.signedOut);
      return;
    }
    _set(AdminAccess.checking);
    try {
      final me = await api.fetchMe();
      if (version != _version) return;
      _userName = me.name;
      _set(me.isAdmin ? AdminAccess.granted : AdminAccess.denied);
    } on AdminException catch (error) {
      if (version != _version) return;
      _errorMessage = error.message;
      _set(
        error.kind == AdminErrorKind.sessionExpired
            ? AdminAccess.signedOut
            : AdminAccess.failed,
      );
    }
  }

  void _onSessionChanged() {
    final userId = _session.userId;
    if (userId == _userId && _session.isSignedIn) return;
    _userId = userId;
    unawaited(check());
  }

  void _set(AdminAccess access) {
    if (_disposed) return;
    _access = access;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _version++;
    _session.removeListener(_onSessionChanged);
    super.dispose();
  }
}
