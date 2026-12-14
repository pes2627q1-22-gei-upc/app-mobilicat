import 'package:app_mobilicat/features/home/model/departure_advice.dart';
import 'package:app_mobilicat/features/home/services/departure_alert_actions.dart';
import 'package:app_mobilicat/features/routes/model/departure_alert.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeGateway implements DepartureAlertGateway {
  @override
  bool notificationsEnabled = true;
  bool permission = true;
  bool saves = true;
  int permissionRequests = 0;
  final List<DepartureAlert> scheduled = [];

  @override
  DepartureAlert? departureAlert;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return permission;
  }

  @override
  Future<void> setDepartureAlert(DepartureAlert alert) async {
    scheduled.add(alert);
    if (saves) departureAlert = alert;
  }
}

void main() {
  final now = DateTime(2026, 12, 9, 8);
  late _FakeGateway gateway;
  late DepartureAlertActions actions;

  DepartureAdvice adviceIn(Duration remaining) => DepartureAdvice(
    leaveAt: now.add(remaining),
    vehicleDeparture: now.add(remaining + const Duration(minutes: 5)),
    lineName: 'L3',
    stopName: 'Diagonal',
    mode: LegMode.subway,
  );

  List<int> enabledMinutes(Duration remaining) => [
    for (final option in actions.optionsFor(adviceIn(remaining)))
      if (option.enabled) option.minutes,
  ];

  setUp(() {
    gateway = _FakeGateway();
    actions = DepartureAlertActions(gateway: gateway, now: () => now);
  });

  group('optionsFor', () {
    test('sempre ofereix 5, 10 i 15 minuts', () {
      final options = actions.optionsFor(adviceIn(const Duration(hours: 1)));
      expect([for (final o in options) o.minutes], [5, 10, 15]);
    });

    test('amb molt de temps, totes les opcions són possibles', () {
      expect(enabledMinutes(const Duration(minutes: 30)), [5, 10, 15]);
    });

    test('desactiva les que ja han passat', () {
      expect(enabledMinutes(const Duration(minutes: 12)), [5, 10]);
      expect(enabledMinutes(const Duration(minutes: 7)), [5]);
    });

    test('una opció que cau just ara ja no és possible', () {
      expect(enabledMinutes(const Duration(minutes: 10)), [5]);
      expect(enabledMinutes(const Duration(minutes: 5)), isEmpty);
    });

    test('canSchedule és fals quan no queda temps per a cap opció', () {
      expect(actions.canSchedule(adviceIn(const Duration(minutes: 6))), isTrue);
      expect(
        actions.canSchedule(adviceIn(const Duration(minutes: 3))),
        isFalse,
      );
      expect(
        actions.canSchedule(adviceIn(const Duration(minutes: -2))),
        isFalse,
      );
    });
  });

  group('schedule', () {
    test('programa l’avís amb les dades de la sortida i el destí', () async {
      final advice = adviceIn(const Duration(minutes: 20));
      final result = await actions.schedule(
        advice: advice,
        destinationLabel: 'Feina',
        minutes: 10,
      );

      expect(result.outcome, DepartureAlertOutcome.scheduled);
      expect(gateway.permissionRequests, 1);
      expect(gateway.scheduled, hasLength(1));
      final alert = gateway.scheduled.single;
      expect(
        alert.fireAt,
        advice.leaveAt.subtract(const Duration(minutes: 10)),
      );
      expect(alert.leaveAt, advice.leaveAt);
      expect(alert.lineName, 'L3');
      expect(alert.stopName, 'Diagonal');
      expect(alert.destinationLabel, 'Feina');
      expect(alert.minutesBefore, 10);
      expect(result.alert, alert);
      expect(result.message, 'T’avisarem a les 08:10');
    });

    test(
      'amb les notificacions desactivades no demana permís ni programa',
      () async {
        gateway.notificationsEnabled = false;
        final result = await actions.schedule(
          advice: adviceIn(const Duration(minutes: 20)),
          destinationLabel: 'Feina',
          minutes: 5,
        );

        expect(result.outcome, DepartureAlertOutcome.notificationsDisabled);
        expect(gateway.permissionRequests, 0);
        expect(gateway.scheduled, isEmpty);
        expect(result.message, contains('desactivades a Preferències'));
      },
    );

    test('si es denega el permís, no programa res', () async {
      gateway.permission = false;
      final result = await actions.schedule(
        advice: adviceIn(const Duration(minutes: 20)),
        destinationLabel: 'Feina',
        minutes: 5,
      );

      expect(result.outcome, DepartureAlertOutcome.permissionDenied);
      expect(gateway.permissionRequests, 1);
      expect(gateway.scheduled, isEmpty);
    });

    test('si l’hora de l’avís ja ha passat, no demana res', () async {
      final result = await actions.schedule(
        advice: adviceIn(const Duration(minutes: 8)),
        destinationLabel: 'Feina',
        minutes: 10,
      );

      expect(result.outcome, DepartureAlertOutcome.tooLate);
      expect(gateway.permissionRequests, 0);
      expect(gateway.scheduled, isEmpty);
    });

    test('si el servei no desa l’avís, ho diu', () async {
      gateway.saves = false;
      final result = await actions.schedule(
        advice: adviceIn(const Duration(minutes: 20)),
        destinationLabel: 'Feina',
        minutes: 5,
      );

      expect(result.outcome, DepartureAlertOutcome.failed);
      expect(result.isScheduled, isFalse);
    });
  });
}
