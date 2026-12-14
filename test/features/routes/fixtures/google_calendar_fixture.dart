import 'package:app_mobilicat/features/routes/services/google_calendar_api_service.dart';

/// Connexió amb Google Calendar de prova, sense xarxa.
class FakeGoogleCalendarApi extends GoogleCalendarApiService {
  FakeGoogleCalendarApi(this.status);

  GoogleCalendarStatus status;

  /// Si no és null, totes les peticions fallen amb aquest error.
  GoogleCalendarErrorKind? error;

  /// Codis de Google rebuts.
  final codes = <String>[];

  void _check() {
    if (error case final kind?) throw GoogleCalendarException(kind);
  }

  @override
  Future<GoogleCalendarStatus> fetchStatus() async {
    _check();
    return status;
  }

  @override
  Future<GoogleCalendarStatus> connect(String code) async {
    _check();
    codes.add(code);
    return status = const GoogleCalendarStatus(
      available: true,
      connected: true,
      account: 'marta@example.com',
    );
  }

  @override
  Future<void> disconnect() async {
    _check();
    status = const GoogleCalendarStatus(available: true, connected: false);
  }
}
