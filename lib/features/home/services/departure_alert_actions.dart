import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/departure_advice.dart';
import 'package:app_mobilicat/features/routes/model/departure_alert.dart';
import 'package:app_mobilicat/features/routes/services/route_reminders_service.dart';

/// El que cal del servei d'avisos per programar un avís de sortida (#143).
///
/// És una interfície estreta perquè la lògica es pugui provar sense el plugin
/// de notificacions.
abstract interface class DepartureAlertGateway {
  /// Si l'usuari té les notificacions activades a Preferències.
  bool get notificationsEnabled;

  /// Demana permís per notificar; retorna si s'ha concedit.
  Future<bool> requestPermission();

  /// Desa (o substitueix) l'avís de sortida pendent.
  Future<void> setDepartureAlert(DepartureAlert alert);

  /// L'avís pendent, si n'hi ha cap.
  DepartureAlert? get departureAlert;
}

/// [DepartureAlertGateway] sobre [RouteRemindersService].
class RouteRemindersGateway implements DepartureAlertGateway {
  RouteRemindersGateway([RouteRemindersService? service])
    : _service = service ?? RouteRemindersService.instance;

  final RouteRemindersService _service;

  @override
  bool get notificationsEnabled => _service.notificationsEnabled;

  @override
  Future<bool> requestPermission() => _service.requestPermission();

  @override
  Future<void> setDepartureAlert(DepartureAlert alert) =>
      _service.setDepartureAlert(alert);

  @override
  DepartureAlert? get departureAlert => _service.departureAlert;
}

/// Una opció del selector: quants minuts abans de sortir s'avisa.
typedef DepartureAlertOption = ({int minutes, bool enabled});

/// Què ha passat en intentar programar l'avís.
enum DepartureAlertOutcome {
  scheduled,

  /// Ja no queda prou temps per avisar amb tanta antelació.
  tooLate,

  /// Les notificacions estan desactivades a Preferències.
  notificationsDisabled,

  /// L'usuari no ha donat permís per notificar.
  permissionDenied,

  /// El servei no ha desat l'avís (p. ex. sense sessió iniciada).
  failed,
}

/// Resultat de [DepartureAlertActions.schedule].
class DepartureAlertResult {
  const DepartureAlertResult(this.outcome, [this.alert]);

  final DepartureAlertOutcome outcome;

  /// L'avís programat; només si [outcome] és `scheduled`.
  final DepartureAlert? alert;

  bool get isScheduled => outcome == DepartureAlertOutcome.scheduled;

  /// Missatge per a l'usuari.
  String get message {
    switch (outcome) {
      case DepartureAlertOutcome.scheduled:
        return tr('T’avisarem a les {0}', [_clock(alert!.fireAt)]);
      case DepartureAlertOutcome.tooLate:
        return tr('Queda massa poc per sortir per programar aquest avís.');
      case DepartureAlertOutcome.notificationsDisabled:
        return tr(
          'Tens les notificacions desactivades a Preferències. Activa-les '
          'per rebre l’avís.',
        );
      case DepartureAlertOutcome.permissionDenied:
        return tr(
          'Permet les notificacions al navegador o al dispositiu per rebre '
          'l’avís.',
        );
      case DepartureAlertOutcome.failed:
        return tr('No s’ha pogut programar l’avís.');
    }
  }

  static String _clock(DateTime time) {
    final local = time.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}

/// Decideix i programa l'avís "abans de sortir" de la targeta del mapa.
class DepartureAlertActions {
  DepartureAlertActions({
    DepartureAlertGateway? gateway,
    DateTime Function()? now,
  }) : _gateway = gateway ?? RouteRemindersGateway(),
       _now = now ?? DateTime.now;

  /// Minuts d'antelació que es poden triar.
  static const List<int> minutesOptions = [5, 10, 15];

  final DepartureAlertGateway _gateway;
  final DateTime Function() _now;

  DateTime _fireAt(DepartureAdvice advice, int minutes) =>
      advice.leaveAt.subtract(Duration(minutes: minutes));

  /// Opcions del selector; les que ja han passat surten desactivades.
  List<DepartureAlertOption> optionsFor(DepartureAdvice advice) {
    final now = _now();
    return [
      for (final minutes in minutesOptions)
        (minutes: minutes, enabled: _fireAt(advice, minutes).isAfter(now)),
    ];
  }

  /// Si hi ha alguna opció possible.
  bool canSchedule(DepartureAdvice advice) =>
      optionsFor(advice).any((option) => option.enabled);

  /// Programa l'avís [minutes] abans de [advice]. Cal cridar-ho just després
  /// del gest de l'usuari: a la web el permís només es pot demanar així.
  Future<DepartureAlertResult> schedule({
    required DepartureAdvice advice,
    required String destinationLabel,
    required int minutes,
  }) async {
    final fireAt = _fireAt(advice, minutes);
    if (!fireAt.isAfter(_now())) {
      return const DepartureAlertResult(DepartureAlertOutcome.tooLate);
    }
    if (!_gateway.notificationsEnabled) {
      return const DepartureAlertResult(
        DepartureAlertOutcome.notificationsDisabled,
      );
    }
    if (!await _gateway.requestPermission()) {
      return const DepartureAlertResult(DepartureAlertOutcome.permissionDenied);
    }

    final alert = DepartureAlert(
      fireAt: fireAt,
      leaveAt: advice.leaveAt,
      lineName: advice.lineName,
      stopName: advice.stopName,
      destinationLabel: destinationLabel,
    );
    await _gateway.setDepartureAlert(alert);
    // El servei no desa res sense sessió o si l'hora ja ha passat.
    if (_gateway.departureAlert != alert) {
      return const DepartureAlertResult(DepartureAlertOutcome.failed);
    }
    return DepartureAlertResult(DepartureAlertOutcome.scheduled, alert);
  }
}
