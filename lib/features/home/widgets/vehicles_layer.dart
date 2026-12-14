import 'dart:math' as math;

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/vehicle_model.dart';
import 'package:app_mobilicat/features/occupancy/model/occupancy.dart';
import 'package:app_mobilicat/features/occupancy/widgets/occupancy_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

/// Capa del mapa amb els vehicles en temps real.
///
/// Els feeds dels operadors només actualitzen les posicions cada 1-3 minuts.
/// Perquè els vehicles no estiguin quiets i després facin un salt, cada
/// vehicle reprodueix el seu últim desplaçament a velocitat constant durant
/// el mateix temps que va trigar a fer-lo (el temps entre les dues mesures
/// del feed). Així es mou contínuament, a canvi d'anar un interval del feed
/// per darrere de l'última posició coneguda.
class VehiclesLayer extends StatefulWidget {
  const VehiclesLayer({
    required this.vehicles,
    required this.lineOf,
    required this.headingOf,
    required this.isStale,
    super.key,
    this.selectedKey,
    this.onVehicleTap,
    this.followSelected = false,
    this.minZoom = 9,
    this.occupancyOf,
  });

  final List<Vehicle> vehicles;
  final VehicleLine? Function(Vehicle vehicle) lineOf;
  final double? Function(Vehicle vehicle) headingOf;
  final bool Function(Vehicle vehicle) isStale;
  final String? selectedKey;
  final ValueChanged<Vehicle>? onVehicleTap;

  /// Si la càmera ha de seguir la posició animada del vehicle seleccionat.
  final bool followSelected;
  final double minZoom;

  /// Nivell d'ocupació de cada vehicle (US #41), si se sap.
  final OccupancyLevel? Function(Vehicle vehicle)? occupancyOf;

  @override
  State<VehiclesLayer> createState() => _VehiclesLayerState();
}

/// Desplaçament d'un vehicle entre dues posicions del feed.
class _Motion {
  const _Motion({
    required this.from,
    required this.to,
    required this.start,
    required this.duration,
    required this.measuredAt,
  });

  /// Vehicle aturat a [position].
  _Motion.still(LatLng position, this.start, this.measuredAt)
    : from = position,
      to = position,
      duration = Duration.zero;

  final LatLng from;
  final LatLng to;

  /// Moment (rellotge de la capa) en què comença el desplaçament.
  final Duration start;
  final Duration duration;

  /// Quan va mesurar el feed la posició [to].
  final DateTime measuredAt;

  double progress(Duration now) {
    if (duration <= Duration.zero) return 1;
    final t = (now - start).inMicroseconds / duration.inMicroseconds;
    return t.clamp(0, 1).toDouble();
  }

  bool isMoving(Duration now) => from != to && progress(now) < 1;

  LatLng positionAt(Duration now) {
    final t = progress(now);
    if (t >= 1) return to;
    return LatLng(
      from.latitude + (to.latitude - from.latitude) * t,
      from.longitude + (to.longitude - from.longitude) * t,
    );
  }
}

class _VehiclesLayerState extends State<VehiclesLayer>
    with SingleTickerProviderStateMixin {
  /// Si un vehicle salta més d'això, no s'anima (canvi de servei, etc.).
  static const double _maxAnimatedMeters = 3000;

  /// Durada si el feed no indica quan es va mesurar cada posició.
  static const Duration _defaultGlide = Duration(seconds: 30);
  static const Duration _minGlide = Duration(seconds: 3);
  static const Duration _maxGlide = Duration(minutes: 3);

  /// Un vehicle aturat va directament a l'estació, sense recórrer el trajecte.
  static const Duration _toStopGlide = Duration(seconds: 1);

  /// ~20 fotogrames per segon: prou fluid i molt més lleuger que 60.
  static const Duration _frameInterval = Duration(milliseconds: 50);

  /// Cada quant es recentra la càmera en mode seguiment.
  static const Duration _followInterval = Duration(seconds: 2);

  late final Ticker _ticker = createTicker(_onTick);
  final Stopwatch _clock = Stopwatch()..start();
  final Map<String, _Motion> _motions = {};

  Duration _lastFrame = Duration.zero;
  Duration? _lastFollowMove;

  Duration get _now => _clock.elapsed;

  @override
  void initState() {
    super.initState();
    _syncMotions();
  }

  @override
  void didUpdateWidget(VehiclesLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.vehicles, widget.vehicles)) _syncMotions();

    final startedFollowing =
        widget.followSelected &&
        (!oldWidget.followSelected ||
            oldWidget.selectedKey != widget.selectedKey);
    if (startedFollowing) {
      // No es pot moure la càmera durant el build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _followSelected(force: true);
      });
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  /// Actualitza el desplaçament de cada vehicle amb les dades noves.
  void _syncMotions() {
    const distance = Distance();
    final now = _now;
    final keys = <String>{};

    for (final vehicle in widget.vehicles) {
      final key = vehicle.key;
      final target = vehicle.position;
      keys.add(key);

      final previous = _motions[key];
      if (previous == null) {
        _motions[key] = _Motion.still(target, now, vehicle.updatedAt);
        continue;
      }

      // Comença des d'on es veu ara, encara que no hagi acabat.
      final current = previous.positionAt(now);
      final jump = distance.as(LengthUnit.Meter, current, target);
      if (jump > _maxAnimatedMeters) {
        _motions[key] = _Motion.still(target, now, vehicle.updatedAt);
        continue;
      }

      // Aturat a una parada: es mostra quiet a l'estació. Reproduir el
      // trajecte en línia recta el faria creuar edificis mentre el feed diu
      // que està aturat.
      if (vehicle.currentStatus == VehicleStopStatus.stoppedAt) {
        final alreadyThere = previous.to == target && !previous.isMoving(now);
        if (!alreadyThere) {
          _motions[key] = _Motion(
            from: current,
            to: target,
            start: now,
            duration: _toStopGlide,
            measuredAt: vehicle.updatedAt,
          );
        }
        continue;
      }

      // Mateixa posició (consulta sense dades noves): continua igual.
      if (previous.to == target) continue;

      var glide = vehicle.updatedAt.difference(previous.measuredAt);
      if (glide <= Duration.zero) glide = _defaultGlide;
      if (glide < _minGlide) glide = _minGlide;
      if (glide > _maxGlide) glide = _maxGlide;

      _motions[key] = _Motion(
        from: current,
        to: target,
        start: now,
        duration: glide,
        measuredAt: vehicle.updatedAt,
      );
    }

    _motions.removeWhere((key, _) => !keys.contains(key));

    if (_anyMoving && !_ticker.isActive) _ticker.start();
  }

  bool get _anyMoving {
    final now = _now;
    return _motions.values.any((motion) => motion.isMoving(now));
  }

  void _onTick(Duration _) {
    if (!mounted) return;

    final now = _now;
    if (now - _lastFrame < _frameInterval) return;
    _lastFrame = now;

    _followSelected();
    setState(() {});

    if (!_anyMoving) _ticker.stop();
  }

  /// Centra la càmera a la posició animada del vehicle seguit.
  void _followSelected({bool force = false}) {
    if (!widget.followSelected) return;

    final key = widget.selectedKey;
    final motion = key == null ? null : _motions[key];
    final controller = MapController.maybeOf(context);
    if (motion == null || controller == null) return;

    final now = _now;
    final last = _lastFollowMove;
    if (!force && last != null && now - last < _followInterval) return;
    _lastFollowMove = now;

    final zoom = controller.camera.zoom;
    controller.move(motion.positionAt(now), force ? math.max(zoom, 14) : zoom);
  }

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    if (camera.zoom < widget.minZoom || widget.vehicles.isEmpty) {
      return const SizedBox.shrink();
    }

    final now = _now;
    final bounds = camera.visibleBounds;
    final markers = <Marker>[];
    Marker? selectedMarker;

    for (final vehicle in widget.vehicles) {
      final position =
          _motions[vehicle.key]?.positionAt(now) ?? vehicle.position;
      if (!bounds.contains(position)) continue;

      final isSelected = vehicle.key == widget.selectedKey;
      final line = widget.lineOf(vehicle);
      final heading = widget.headingOf(vehicle);

      final marker = Marker(
        key: ValueKey('vehicle-${vehicle.key}'),
        point: position,
        width: VehicleMarker.width,
        height: VehicleMarker.height,
        // Manté la insígnia dreta encara que es giri el mapa.
        rotate: true,
        child: VehicleMarker(
          mode: line?.mode ?? VehicleMode.rail,
          color: line?.color,
          badge: line?.badge,
          // La fletxa ha de compensar el gir del mapa.
          heading: heading == null ? null : heading + camera.rotation,
          isSelected: isSelected,
          isStale: widget.isStale(vehicle),
          occupancy: widget.occupancyOf?.call(vehicle),
          onTap: widget.onVehicleTap == null
              ? null
              : () => widget.onVehicleTap!(vehicle),
        ),
      );

      // El seleccionat es dibuixa l'últim perquè quedi a sobre.
      if (isSelected) {
        selectedMarker = marker;
      } else {
        markers.add(marker);
      }
    }

    if (selectedMarker != null) markers.add(selectedMarker);

    return MarkerLayer(markers: markers);
  }
}

/// Marcador d'un vehicle: cercle amb el color de la línia i la icona del
/// mitjà de transport, una fletxa amb el sentit de la marxa i, si se sap,
/// el nom curt de la línia.
class VehicleMarker extends StatelessWidget {
  const VehicleMarker({
    required this.mode,
    super.key,
    this.color,
    this.badge,
    this.heading,
    this.isSelected = false,
    this.isStale = false,
    this.occupancy,
    this.onTap,
  });

  static const double width = 64;
  static const double height = 58;

  final VehicleMode mode;
  final Color? color;
  final String? badge;

  /// Graus en sentit horari des de dalt de la pantalla.
  final double? heading;
  final bool isSelected;
  final bool isStale;

  /// Nivell d'ocupació: es mostra com un punt de color a la cantonada.
  final OccupancyLevel? occupancy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fill = color ?? mode.fallbackColor;
    final occupancyLevel = occupancy;
    final diameter = isSelected ? 36.0 : 30.0;
    // L'Stack fa la mida del seu fill més gran (el cos està centrat).
    final stackSize = <double>[
      diameter,
      if (heading != null) diameter + 14,
      if (isSelected) diameter + 18,
    ].reduce(math.max);
    final badgeText = badge;

    return Semantics(
      button: onTap != null,
      label: badgeText == null
          ? tr('Vehicle')
          : tr('Vehicle de la línia {0}', [badgeText]),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: isStale ? 0.45 : 1,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              // Halo del vehicle seleccionat.
              if (isSelected)
                Container(
                  width: diameter + 18,
                  height: diameter + 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: fill.withAlpha(50),
                    border: Border.all(color: fill.withAlpha(120), width: 2),
                  ),
                ),

              // Fletxa de direcció.
              if (heading != null)
                Transform.rotate(
                  angle: heading! * math.pi / 180,
                  child: SizedBox(
                    width: diameter + 14,
                    height: diameter + 14,
                    child: CustomPaint(painter: _HeadingPainter(color: fill)),
                  ),
                ),

              // Cos del marcador.
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: diameter,
                height: diameter,
                decoration: BoxDecoration(
                  color: fill,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black26,
                      blurRadius: 5,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(
                  mode.icon,
                  color: Colors.white,
                  size: diameter * 0.56,
                ),
              ),

              // Ocupació, a la cantonada de dalt a la dreta.
              if (occupancyLevel != null)
                Positioned(
                  top: (stackSize - diameter) / 2 - 5,
                  left: (stackSize + diameter) / 2 - 11,
                  child: OccupancyDot(level: occupancyLevel),
                ),

              // Nom de la línia.
              if (badgeText != null)
                Positioned(
                  bottom: 0,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: width),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: fill, width: 1.5),
                    ),
                    child: Text(
                      badgeText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fill,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Triangle petit a la vora superior: apunta cap on va el vehicle.
class _HeadingPainter extends CustomPainter {
  const _HeadingPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final path = Path()
      ..moveTo(centerX, 0)
      ..lineTo(centerX + 6, 9)
      ..lineTo(centerX - 6, 9)
      ..close();

    canvas
      ..drawPath(
        path,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_HeadingPainter oldDelegate) => oldDelegate.color != color;
}
