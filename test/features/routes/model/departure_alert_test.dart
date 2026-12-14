import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/routes/model/departure_alert.dart';
import 'package:flutter_test/flutter_test.dart';

DepartureAlert _alert() => DepartureAlert(
  fireAt: DateTime(2030, 1, 1, 8, 25),
  leaveAt: DateTime(2030, 1, 1, 8, 30),
  lineName: 'L3',
  stopName: 'Catalunya',
  destinationLabel: 'Feina',
);

void main() {
  tearDown(() => AppLanguage.setForTesting('ca'));

  test('toJson i fromJson són simètrics', () {
    final alert = _alert();
    expect(DepartureAlert.fromJson(alert.toJson()), alert);
  });

  test('fromJson ignora dades no vàlides', () {
    expect(DepartureAlert.fromJson(null), isNull);
    expect(DepartureAlert.fromJson('x'), isNull);
    expect(DepartureAlert.fromJson(<String, Object?>{}), isNull);
    expect(
      DepartureAlert.fromJson({..._alert().toJson(), 'fireAt': 'no és data'}),
      isNull,
    );
    expect(
      DepartureAlert.fromJson({..._alert().toJson(), 'leaveAt': 3}),
      isNull,
    );
    expect(
      DepartureAlert.fromJson({..._alert().toJson(), 'lineName': null}),
      isNull,
    );
  });

  test('fromJson accepta un destí absent', () {
    final json = _alert().toJson()..remove('destinationLabel');
    expect(DepartureAlert.fromJson(json)!.destinationLabel, '');
  });

  test('textos de la notificació', () {
    final alert = _alert();
    expect(alert.minutesBefore, 5);
    expect(alert.notificationTitle, 'Surt cap a Feina d’aquí a 5 min');
    expect(
      alert.notificationBody,
      'Agafa L3 a Catalunya: has de sortir a les 08:30.',
    );

    AppLanguage.setForTesting('es');
    expect(alert.notificationTitle, 'Sal hacia Feina en 5 min');
  });

  test('sense destí, el títol no l’esmenta', () {
    final alert = DepartureAlert(
      fireAt: DateTime(2030, 1, 1, 8, 25),
      leaveAt: DateTime(2030, 1, 1, 8, 30),
      lineName: 'L3',
      stopName: 'Catalunya',
    );
    expect(alert.notificationTitle, 'Surt d’aquí a 5 min');
  });
}
