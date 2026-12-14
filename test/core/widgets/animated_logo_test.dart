import 'package:app_mobilicat/core/widgets/animated_logo.dart';
import 'package:app_mobilicat/core/widgets/logo_rope_paths.dart';
import 'package:flutter/material.dart';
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

    await tester.pump(const Duration(milliseconds: 500));
    expect(completed, 0);

    await tester.pump(const Duration(milliseconds: 700));
    expect(completed, 1);

    await tester.pump(const Duration(seconds: 1));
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
}
