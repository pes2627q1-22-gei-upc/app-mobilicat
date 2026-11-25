import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Alçada que ocupen sobre el mapa les fitxes arrossegables (la targeta del
/// vehicle, la fitxa de la línia...), mesurada des de la vora inferior del
/// mapa. Serveix perquè els controls que han de quedar-hi per sobre (el botó
/// de geolocalització) segueixin la fitxa mentre s'arrossega, s'obre o es
/// tanca.
///
/// Cada fitxa informa amb el seu propi propietari ([report] / [clear]): si
/// n'hi ha dues alhora (una que se substitueix per una altra), tancar la
/// vella no esborra l'alçada de la nova. El valor és el màxim de totes.
class MapSheetInset {
  MapSheetInset() : areaKey = GlobalKey(debugLabel: 'map-area');

  /// Clau de l'àrea del mapa (l'`Stack` de la pantalla). Les alçades es
  /// mesuren fins a la seva vora inferior.
  final GlobalKey areaKey;

  final ValueNotifier<double> _height = ValueNotifier<double>(0);
  final Map<Object, double> _heights = {};
  bool _disposed = false;

  /// Alçada visible de la fitxa més alta (0 si no n'hi ha cap).
  ValueListenable<double> get height => _height;

  /// Dona l'alçada visible d'una fitxa. No cal cridar-ho fora de construir.
  void report(Object owner, double visibleHeight) {
    if (_disposed) return;
    _heights[owner] = math.max(0, visibleHeight);
    _publish();
  }

  /// La fitxa d'aquest propietari ja no hi és.
  void clear(Object owner) {
    if (_disposed) return;
    if (_heights.remove(owner) != null) _publish();
  }

  /// Alçada visible de l'element amb aquesta clau: distància de la seva vora
  /// superior (amb desplaçaments i transformacions) fins a la vora inferior
  /// del mapa. Torna `null` si encara no es pot mesurar.
  double? measure(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    final area = areaKey.currentContext?.findRenderObject();
    if (box is! RenderBox || area is! RenderBox) return null;
    if (!box.attached || !area.attached || !box.hasSize || !area.hasSize) {
      return null;
    }
    final top = box.localToGlobal(Offset.zero, ancestor: area).dy;
    return (area.size.height - top).clamp(0, area.size.height);
  }

  void _publish() {
    final value = _heights.values.fold<double>(0, math.max);
    if (value == _height.value) return;

    // Mai es notifica mentre es construeix o es fa el layout.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (_disposed) return;
        _height.value = _heights.values.fold<double>(0, math.max);
      });
      return;
    }
    _height.value = value;
  }

  void dispose() {
    _disposed = true;
    _height.dispose();
  }
}

/// Funció amb què una fitxa diu quina alçada visible té.
typedef SheetHeightReporter = void Function(double visibleHeight);

/// Lliga la vida d'una fitxa a [MapSheetInset]: en desaparèixer de l'arbre
/// (també quan acaba l'animació de tancar-se), esborra la seva alçada.
class MapSheetTracker extends StatefulWidget {
  const MapSheetTracker({
    required this.inset,
    required this.builder,
    super.key,
  });

  final MapSheetInset inset;
  final Widget Function(BuildContext context, SheetHeightReporter report)
  builder;

  @override
  State<MapSheetTracker> createState() => _MapSheetTrackerState();
}

class _MapSheetTrackerState extends State<MapSheetTracker> {
  late final MapSheetInset _inset = widget.inset;

  void _report(double visibleHeight) {
    if (mounted) _inset.report(this, visibleHeight);
  }

  @override
  void dispose() {
    // Es fa en acabar el fotograma: el botó ja no és al mig de l'arbre
    // bloquejat per desmuntar.
    final inset = _inset;
    final owner = this;
    unawaited(Future<void>.microtask(() => inset.clear(owner)));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _report);
}
