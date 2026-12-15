import 'package:app_mobilicat/features/home/model/stop_kind.dart';
import 'package:flutter_test/flutter_test.dart';

StopKind _classify(String? agency, String? stop) =>
    StopKind.classify(agencySourceId: agency, stopSourceId: stop);

void main() {
  group('StopKind.classify', () {
    test('TMB: 1.x és metro i 2.x és bus', () {
      // Codis reals de Plaça Catalunya.
      expect(_classify('tmb:tmb', '1.326'), StopKind.metro);
      expect(_classify('tmb:tmb', '2.1271.675212'), StopKind.bus);
    });

    test('TMB: el funicular de Montjuïc', () {
      expect(_classify('tmb:tmb', '1.9901'), StopKind.funicular);
      expect(_classify('tmb:tmb', '1.9902'), StopKind.funicular);
    });

    test('FGC i Renfe són tren', () {
      expect(_classify('fgc:fgc', 'PC2'), StopKind.fgc);
      expect(_classify('renfe:1071VC', '78805'), StopKind.rodalies);
    });

    test('AMB i Generalitat són bus', () {
      expect(_classify('amb:44', '001272'), StopKind.bus);
      expect(_classify('generalitat:42639', 'PF08019099'), StopKind.bus);
    });

    test('les dues xarxes de TRAM són tramvia', () {
      // Francesc Macià (Trambaix) i Verdaguer (Trambesòs).
      expect(_classify('tbx:1', '1001'), StopKind.tram);
      expect(_classify('tbs:2', '2034'), StopKind.tram);
    });

    test('sense operador conegut, icona genèrica', () {
      expect(_classify(null, '1.326'), StopKind.other);
      expect(_classify('altre:1', 'X'), StopKind.other);
    });
  });

  test('les estacions es distingeixen dels busos', () {
    expect(StopKind.metro.isStation, isTrue);
    expect(StopKind.fgc.isStation, isTrue);
    expect(StopKind.rodalies.isStation, isTrue);
    expect(StopKind.tram.isStation, isTrue);
    expect(StopKind.bus.isStation, isFalse);
    expect(StopKind.other.isStation, isFalse);
  });

  test('només TRAM i FGC tenen una parada per andà', () {
    expect(StopKind.values.where((kind) => kind.hasPlatforms), [
      StopKind.tram,
      StopKind.fgc,
    ]);
  });

  test('cada tipus té una icona diferent', () {
    final icons = StopKind.values.map((kind) => kind.icon).toSet();
    expect(icons, hasLength(StopKind.values.length));
  });
}
