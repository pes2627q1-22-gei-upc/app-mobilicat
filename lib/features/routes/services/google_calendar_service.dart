import 'package:app_mobilicat/features/auth/services/google_auth.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/services/google_calendar_api_service.dart';
import 'package:flutter/foundation.dart';

/// Connexió del compte actual amb Google Calendar (#275).
///
/// L'app només demana el permís a Google: qui hi escriu els trajectes amb
/// `syncToGoogle` és el backend, quan es desen.
class GoogleCalendarService extends ChangeNotifier {
  GoogleCalendarService({
    SessionService? session,
    GoogleCalendarApiService? api,
    Future<String?> Function()? requestCode,
  }) : _sessionOverride = session,
       _api = api ?? GoogleCalendarApiService(session: session),
       _requestCode = requestCode ?? GoogleAuth.requestCalendarCode;

  /// La de tota l'app. Els tests la poden substituir.
  static GoogleCalendarService instance = GoogleCalendarService();

  final SessionService? _sessionOverride;
  final GoogleCalendarApiService _api;

  /// Demana el permís a l'usuari; null si cancel·la.
  final Future<String?> Function() _requestCode;

  // Es resol tard perquè els tests puguin substituir la sessió global.
  SessionService get _session => _sessionOverride ?? SessionService.instance;

  GoogleCalendarStatus _status = GoogleCalendarStatus.unknown;
  String? _statusUserId;
  bool _busy = false;
  bool _disposed = false;

  /// L'últim estat conegut del compte actual.
  GoogleCalendarStatus get status =>
      _statusUserId == _session.userId ? _status : GoogleCalendarStatus.unknown;

  /// Si s'està connectant o desconnectant.
  bool get busy => _busy;

  /// Torna a demanar l'estat. Si falla, es manté el que hi havia.
  Future<void> refresh() async {
    final userId = _session.userId;
    if (userId == null || _busy) return;
    try {
      final status = await _api.fetchStatus();
      // Si mentrestant s'ha connectat o desconnectat, aquest ja és antic.
      if (!_busy) _replace(userId, status);
    } on GoogleCalendarException catch (error) {
      debugPrint('No s’ha pogut saber l’estat de Google Calendar: $error');
    }
  }

  /// Demana permís a l'usuari i connecta el compte que triï. Retorna false
  /// si cancel·la. Llança una [GoogleCalendarException] si falla.
  Future<bool> connect() => _whileBusy((userId) async {
    final String? code;
    try {
      // Sense cap espera abans: el navegador només deixa obrir la finestra
      // de Google just després d'un toc.
      code = await _requestCode();
    } on Object catch (error) {
      debugPrint('Google no ha donat cap codi: $error');
      throw const GoogleCalendarException(GoogleCalendarErrorKind.google);
    }
    if (code == null || _session.userId != userId) return false;
    _replace(userId, await _api.connect(code));
    return true;
  });

  /// Deixa de copiar els trajectes. Els que ja són a Google s'hi queden.
  Future<bool> disconnect() => _whileBusy((userId) async {
    await _api.disconnect();
    _replace(
      userId,
      const GoogleCalendarStatus(available: true, connected: false),
    );
    return true;
  });

  Future<bool> _whileBusy(Future<bool> Function(String userId) action) async {
    final userId = _session.userId;
    if (userId == null || _busy) return false;
    _setBusy(true);
    try {
      return await action(userId);
    } finally {
      _setBusy(false);
    }
  }

  void _setBusy(bool busy) {
    _busy = busy;
    if (!_disposed) notifyListeners();
  }

  void _replace(String userId, GoogleCalendarStatus status) {
    _status = status;
    _statusUserId = userId;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
