import 'package:app_mobilicat/core/widgets/animated_logo.dart';
import 'package:app_mobilicat/core/widgets/logo_rope_paths.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget host({required VoidCallback onCompleted, bool disable = false}) {
    return MediaQuery(
      data: MediaQueryData(disableAnimations: disable),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: AnimatedLogo(size: 200, onCompleted: onCompleted),
      ),
    );
  }

  /// Fa passar [total] en fotogrames de 16 ms, com en un dispositiu.
  Future<void> frames(WidgetTester tester, Duration total) async {
    const frame = Duration(milliseconds: 16);
    for (var t = Duration.zero; t < total; t += frame) {
      await tester.pump(frame);
    }
  }

  testWidgets('dibuixa el logotip i avisa en acabar', (tester) async {
    var completed = 0;
    await tester.pumpWidget(host(onCompleted: () => completed++));
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(AnimatedLogo),
        matching: find.byType(CustomPaint),
      ),
      findsWidgets,
    );
    expect(completed, 0);

    await frames(tester, const Duration(milliseconds: 500));
    expect(completed, 0);

    await frames(tester, const Duration(milliseconds: 700));
    expect(completed, 1);

    await frames(tester, const Duration(seconds: 1));
    expect(completed, 1);
  });

  testWidgets('un fotograma lent atura el dibuix en lloc de saltar-lo', (
    tester,
  ) async {
    var completed = 0;
    await tester.pumpWidget(host(onCompleted: () => completed++));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    // Com el primer fotograma d'Android, que pot trigar més d'un segon.
    await tester.pump(const Duration(milliseconds: 1500));
    expect(completed, 0);

    await frames(tester, const Duration(seconds: 1));
    expect(completed, 1);
  });

  testWidgets('sense animacions mostra el logotip final de seguida', (
    tester,
  ) async {
    var completed = 0;
    await tester.pumpWidget(
      host(onCompleted: () => completed++, disable: true),
    );
    await tester.pump();

    expect(completed, 1);
    expect(
      find.descendant(
        of: find.byType(AnimatedLogo),
        matching: find.byType(CustomPaint),
      ),
      findsWidgets,
    );
  });

  test('logoRopeProgress és monòton i va de 0 a 1', () {
    expect(logoRopeProgress(0), 0);
    expect(logoRopeProgress(1), 1);
    var previous = 0.0;
    for (var i = 1; i <= 200; i++) {
      final p = logoRopeProgress(i / 200);
      expect(p, greaterThanOrEqualTo(previous));
      previous = p;
    }
  });

  test('logoRopeProgress dedica més de la meitat del temps al nus', () {
    // Temps per recórrer el nus = u(knotEnd) - u(knotStart).
    double timeAt(double p) {
      var lo = 0.0;
      var hi = 1.0;
      for (var i = 0; i < 40; i++) {
        final mid = (lo + hi) / 2;
        if (logoRopeProgress(mid) < p) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      return lo;
    }

    final knotTime = timeAt(logoKnotEnd) - timeAt(logoKnotStart);
    expect(knotTime, greaterThan(0.5));
  });

  // A Android el primer fotograma pot arribar amb la pantalla sense mida.
  testWidgets('es dibuixa encara que comenci amb mida 0', (tester) async {
    final key = GlobalKey();
    Widget logo(double size) => Center(
      child: RepaintBoundary(
        key: key,
        child: SizedBox.square(
          dimension: 200,
          child: Center(child: AnimatedLogo(size: size)),
        ),
      ),
    );

    await tester.pumpWidget(logo(0));
    await tester.pumpWidget(logo(200));
    await frames(tester, const Duration(seconds: 2));

    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData();
      image.dispose();
      return data!;
    });
    var painted = 0;
    for (var i = 3; i < bytes!.lengthInBytes; i += 4) {
      if (bytes.getUint8(i) > 0) painted++;
    }
    expect(painted, greaterThan(1000));
  });
}
