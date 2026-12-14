import 'dart:math' as math;

import 'package:app_mobilicat/core/widgets/logo_rope_paths.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Color de la corda blava.
const logoBlue = Color(0xFF4D75EE);

/// Color de la corda taronja.
const logoOrange = Color(0xFFFDB653);

/// Color del contorn de les cordes.
const logoOutline = Color(0xFF000000);

/// Distància (relativa a la mida) abans del creuament a partir de la qual es
/// redibuixa la corda de sobre.
const _halfPatchFraction = 0.045;

/// Radi (relatiu a la mida) del cercle que retalla cada creuament.
const _crossingRadius = 0.05;

/// Mig tram (relatiu a la mida) de la corda de sobre que es dibuixa dins del
/// cercle de cada creuament; és més llarg que el cercle perquè només el
/// retall en delimiti la vora.
const _crossingReach = 0.09;

/// Velocitat relativa de la corda fora del nus (al nus és 1).
const _fastSpeed = 2.2;

const _lutSamples = 400;

double _smoothstep(double edge0, double edge1, double x) {
  final t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Velocitat de la corda al punt de progrés [p]: ràpida a les potes i arcs,
/// més lenta al nus.
double _ropeSpeed(double p) {
  final rise = _smoothstep(logoKnotStart - 0.04, logoKnotStart + 0.02, p);
  final fall = _smoothstep(logoKnotEnd - 0.02, logoKnotEnd + 0.04, p);
  final knot = rise * (1 - fall);
  return 1 + (_fastSpeed - 1) * (1 - knot);
}

/// Temps normalitzat (0..1) per arribar a cada mostra de progrés.
final List<double> _timeLut = () {
  final times = List<double>.filled(_lutSamples + 1, 0);
  for (var i = 1; i <= _lutSamples; i++) {
    final mid = (i - 0.5) / _lutSamples;
    times[i] = times[i - 1] + 1 / _ropeSpeed(mid) / _lutSamples;
  }
  final total = times.last;
  for (var i = 0; i <= _lutSamples; i++) {
    times[i] /= total;
  }
  return times;
}();

/// Converteix el temps normalitzat [u] (0..1) de la fase de dibuix en el
/// progrés de la corda (0..1), movent-la més de pressa fora del nus.
@visibleForTesting
double logoRopeProgress(double u) {
  if (u <= 0) return 0;
  if (u >= 1) return 1;
  var lo = 0;
  var hi = _lutSamples;
  while (hi - lo > 1) {
    final mid = (lo + hi) ~/ 2;
    if (_timeLut[mid] <= u) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  final span = _timeLut[hi] - _timeLut[lo];
  final f = span == 0 ? 0.0 : (u - _timeLut[lo]) / span;
  return (lo + f) / _lutSamples;
}

/// Animació del logotip: les dues cordes (blava i taronja) es dibuixen alhora,
/// cadascuna des de la seva pota exterior fins a la interior, amb un petit
/// zoom. Les cordes es dibuixen com a polígons d'amplada variable.
class AnimatedLogo extends StatefulWidget {
  const AnimatedLogo({
    required this.size,
    this.onCompleted,
    this.duration = const Duration(milliseconds: 1100),
    super.key,
  });

  /// Costat del quadrat que ocupa el logotip.
  final double size;

  /// Es crida una sola vegada, quan l'animació ha acabat.
  final VoidCallback? onCompleted;

  final Duration duration;

  @override
  State<AnimatedLogo> createState() => _AnimatedLogoState();
}

class _AnimatedLogoState extends State<AnimatedLogo>
    with SingleTickerProviderStateMixin {
  /// Part de la durada que es dedica a dibuixar les cordes.
  static const _drawFraction = 0.85;

  /// Mida inicial del zoom, que acaba a 1.
  static const _startScale = 0.75;

  /// Màxim que avança el rellotge en un sol fotograma.
  static const _maxStep = Duration(milliseconds: 100);

  /// Fracció (0-1) de l'animació que ja s'ha vist.
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker = createTicker(_tick);
  Duration _lastTick = Duration.zero;
  late _Rope _blue;
  late _Rope _orange;
  bool _completedNotified = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _buildRopes();
  }

  /// Les cordes depenen de la mida. A Android el primer fotograma pot arribar
  /// amb la pantalla encara sense mida (0), i després canvia.
  void _buildRopes() {
    _blue = _Rope(logoBlueRope, logoBlueWidths, widget.size);
    _orange = _Rope(logoOrangeRope, logoOrangeWidths, widget.size);
  }

  @override
  void didUpdateWidget(AnimatedLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.size != widget.size) _buildRopes();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _time.value = 1;
      // Després del primer fotograma amb el logotip final.
      WidgetsBinding.instance.addPostFrameCallback((_) => _notifyCompleted());
    } else {
      // Comença després del primer fotograma, que es pot allargar.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ticker.start();
      });
    }
  }

  /// Avança el rellotge com a molt [_maxStep] per fotograma. En obrir l'app,
  /// Android pot aturar els fotogrames més d'un segon: així l'animació s'hi
  /// espera en lloc de saltar-se'n un tros.
  void _tick(Duration elapsed) {
    var step = elapsed - _lastTick;
    _lastTick = elapsed;
    if (step > _maxStep) step = _maxStep;
    final total = widget.duration.inMicroseconds;
    final value = math
        .min(1, _time.value + step.inMicroseconds / total)
        .toDouble();
    _time.value = value;
    if (value >= 1) {
      _ticker.stop();
      _notifyCompleted();
    }
  }

  void _notifyCompleted() {
    if (_completedNotified || !mounted) return;
    _completedNotified = true;
    widget.onCompleted?.call();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _time,
      builder: (context, _) {
        final t = _time.value;
        final u = Curves.easeInOutSine.transform(
          (t / _drawFraction).clamp(0.0, 1.0),
        );
        final progress = logoRopeProgress(u);
        final scale =
            _startScale + (1 - _startScale) * Curves.easeOutCubic.transform(t);
        return Transform.scale(
          scale: scale,
          child: CustomPaint(
            size: Size.square(widget.size),
            painter: _LogoPainter(
              progress: progress,
              blue: _blue,
              orange: _orange,
            ),
          ),
        );
      },
    );
  }
}

/// Punt d'una corda: posició, normal unitària i mitja amplada del color.
typedef _RopeSample = ({Offset pos, Offset normal, double half});

/// Traçat d'una corda, amb la seva mètrica i amplada a cada punt.
class _Rope {
  _Rope(List<double> coords, List<double> widths, double size)
    : points = [
        for (var i = 0; i < coords.length ~/ 2; i++)
          Offset(coords[2 * i] * size, coords[2 * i + 1] * size),
      ],
      halfWidths = [for (final w in widths) w * size / 2] {
    final n = points.length;
    arc = List<double>.filled(n, 0);
    for (var i = 1; i < n; i++) {
      arc[i] = arc[i - 1] + (points[i] - points[i - 1]).distance;
    }
    normals = [
      for (var i = 0; i < n; i++)
        () {
          final d = points[math.min(i + 1, n - 1)] - points[math.max(i - 1, 0)];
          final len = d.distance;
          return len == 0 ? Offset.zero : Offset(-d.dy / len, d.dx / len);
        }(),
    ];
  }

  final List<Offset> points;
  final List<double> halfWidths;
  late final List<double> arc;
  late final List<Offset> normals;

  double get length => arc.last;

  /// Índex del tram [i, i + 1] que conté la distància [d].
  int _segment(double d) {
    var lo = 0;
    var hi = points.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) ~/ 2;
      if (arc[mid] <= d) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  _RopeSample sampleAt(double distance) {
    final d = distance.clamp(0.0, length);
    final i = _segment(d);
    final span = arc[i + 1] - arc[i];
    final f = span == 0 ? 0.0 : (d - arc[i]) / span;
    final n = Offset.lerp(normals[i], normals[i + 1], f)!;
    final nl = n.distance;
    return (
      pos: Offset.lerp(points[i], points[i + 1], f)!,
      normal: nl == 0 ? normals[i] : n / nl,
      half: halfWidths[i] + (halfWidths[i + 1] - halfWidths[i]) * f,
    );
  }

  /// Polígon tancat del tram [a, b] de la corda, engrossit [e] per cada
  /// costat respecte de l'amplada del color.
  Path band(double a, double b, double e) {
    final path = Path();
    if (b <= a) return path;
    final start = sampleAt(a);
    final end = sampleAt(b);
    final first = _segment(a.clamp(0.0, length));
    final last = _segment(b.clamp(0.0, length));
    final left = <Offset>[start.pos + start.normal * (start.half + e)];
    final right = <Offset>[start.pos - start.normal * (start.half + e)];
    for (var i = first + 1; i <= last; i++) {
      if (arc[i] <= a || arc[i] >= b) continue;
      final h = halfWidths[i] + e;
      left.add(points[i] + normals[i] * h);
      right.add(points[i] - normals[i] * h);
    }
    left.add(end.pos + end.normal * (end.half + e));
    right.add(end.pos - end.normal * (end.half + e));
    path.moveTo(left.first.dx, left.first.dy);
    for (final p in left.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    for (final p in right.reversed) {
      path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter({
    required this.progress,
    required this.blue,
    required this.orange,
  });

  final double progress;
  final _Rope blue;
  final _Rope orange;

  _Rope _rope(LogoRope rope) => rope == LogoRope.blue ? blue : orange;

  @override
  void paint(Canvas canvas, Size size) {
    _paintVector(canvas, size);
  }

  /// Dibuixa, per al tram [a, b] de [rope], el contorn negre (si [e] > 0) o
  /// el color, amb la tapa rodona si el cap és dins del tram.
  void _fill(
    Canvas canvas,
    _Rope rope,
    double a,
    double b,
    double head,
    Color color,
    double e,
  ) {
    final paint = Paint()..color = color;
    canvas.drawPath(rope.band(a, b, e), paint);
    if (b >= head) {
      final h = rope.sampleAt(head);
      canvas.drawCircle(h.pos, h.half + e, paint);
    }
  }

  void _paintVector(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final s = size.width;
    const big = 1000.0;
    final outline = logoOutlineThickness * s;
    final blueHead = blue.length * progress;
    final orangeHead = orange.length * progress;
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(-big, -big, s + big, logoLegBottom * s));

    // Base: cada corda amb el seu contorn.
    for (final (rope, head, color) in [
      (blue, blueHead, logoBlue),
      (orange, orangeHead, logoOrange),
    ]) {
      if (head < 1e-6) continue;
      _fill(canvas, rope, 0, head, head, logoOutline, outline);
      _fill(canvas, rope, 0, head, head, color, 0);
    }

    // Creuaments: la corda de sobre es torna a dibuixar damunt de l'altra,
    // retallada per un cercle centrat al creuament.
    final halfPatch = _halfPatchFraction * s;
    final reach = _crossingReach * s;
    for (final c in logoCrossings) {
      final over = _rope(c.over);
      final under = _rope(c.under);
      final overHead = c.over == LogoRope.blue ? blueHead : orangeHead;
      final underHead = c.under == LogoRope.blue ? blueHead : orangeHead;
      final overPos = c.overAt * over.length;
      final underPos = c.underAt * under.length;
      if (overHead < overPos - halfPatch || underHead < underPos - halfPatch) {
        continue;
      }
      final a = math.max(0, overPos - reach).toDouble();
      final b = math.min(overPos + reach, overHead);
      if (b <= a) continue;
      final color = c.over == LogoRope.blue ? logoBlue : logoOrange;
      canvas
        ..save()
        ..clipPath(
          Path()..addOval(
            Rect.fromCircle(
              center: over.sampleAt(overPos).pos,
              radius: _crossingRadius * s,
            ),
          ),
          // Sense antialiàsing: la vora del cercle cau sobre el mateix color i,
          // suavitzada, hi deixaria una línia fosca.
          doAntiAlias: false,
        );
      _fill(canvas, over, a, b, overHead, logoOutline, outline);
      _fill(canvas, over, a, b, overHead, color, 0);
      canvas.restore();
    }

    // Vora negra al final de les potes.
    final bottom = logoLegBottom * s;
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(-big, bottom - outline, s + big, bottom));
    for (final (rope, head) in [(blue, blueHead), (orange, orangeHead)]) {
      if (head < 1e-6) continue;
      _fill(canvas, rope, 0, head, head, logoOutline, outline);
    }
    canvas
      ..restore()
      ..restore();
  }

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.progress != progress || old.blue != blue || old.orange != orange;
}
