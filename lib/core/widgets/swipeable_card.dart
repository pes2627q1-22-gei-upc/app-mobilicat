import 'package:flutter/material.dart';

/// Targeta inferior que es pot arrossegar amb el dit, com una fitxa.
///
/// - Amb [onDismissed]: arrossegar-la cap avall la fa sortir de la pantalla
///   i llavors es crida [onDismissed].
/// - Amb [collapsedHeight]: arrossegar-la cap avall la plega i només en
///   queda visible aquesta alçada; arrossegar-la cap amunt (o tocar-la) la
///   torna a desplegar.
///
/// Si s'arrossega poc, torna al seu lloc.
class SwipeableCard extends StatefulWidget {
  const SwipeableCard({
    required this.child,
    super.key,
    this.onDismissed,
    this.collapsedHeight,
    this.onVisibleHeightChanged,
  }) : assert(
         onDismissed != null || collapsedHeight != null,
         'Cal onDismissed o collapsedHeight',
       );

  final Widget child;
  final VoidCallback? onDismissed;
  final double? collapsedHeight;

  /// Avisa de l'alçada que se'n veu (la de la targeta menys el que s'ha
  /// arrossegat cap avall): en obrir-se, en arrossegar-la i en canviar de
  /// mida. Mai es crida mentre es construeix.
  final ValueChanged<double>? onVisibleHeightChanged;

  @override
  State<SwipeableCard> createState() => _SwipeableCardState();
}

class _SwipeableCardState extends State<SwipeableCard>
    with SingleTickerProviderStateMixin {
  final GlobalKey _cardKey = GlobalKey();
  late final AnimationController _controller =
      AnimationController.unbounded(vsync: this)..addListener(() {
        setState(() {});
        _reportVisibleHeight();
      });

  bool _reportQueued = false;

  /// Desplaçament cap avall, en píxels.
  double get _offset => _controller.value;

  /// Velocitat (px/s) a partir de la qual un gest curt ja compta.
  static const double _flingVelocity = 700;

  double get _height => _cardKey.currentContext?.size?.height ?? 0;

  /// Fins on es pot baixar: tota l'alçada (sortir) o fins a quedar plegada.
  double get _maxOffset {
    final collapsed = widget.collapsedHeight;
    final height = _height;
    if (collapsed == null) return height;
    return (height - collapsed).clamp(0, height);
  }

  /// Plegada després d'arrossegar-la (amb [SwipeableCard.collapsedHeight]).
  bool _collapsed = false;

  @override
  void initState() {
    super.initState();
    _reportAfterLayout();
  }

  /// Informa de l'alçada visible un cop feta la disposició.
  void _reportAfterLayout() {
    if (widget.onVisibleHeightChanged == null || _reportQueued) return;
    _reportQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reportQueued = false;
      if (mounted) _reportVisibleHeight();
    });
  }

  void _reportVisibleHeight() {
    final callback = widget.onVisibleHeightChanged;
    if (callback == null || _cardKey.currentContext == null) return;
    final height = _height;
    callback((height - _offset).clamp(0, height));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _controller.value = (_offset + details.delta.dy).clamp(0, _maxOffset);
  }

  Future<void> _onDragEnd(DragEndDetails details) async {
    final velocity = details.velocity.pixelsPerSecond.dy;
    final max = _maxOffset;
    final goesDown =
        velocity > _flingVelocity ||
        (velocity > -_flingVelocity && _offset > max * 0.35);

    if (!goesDown) {
      await _expand();
      return;
    }

    setState(() => _collapsed = widget.collapsedHeight != null);
    await _animateTo(max);
    final onDismissed = widget.onDismissed;
    if (onDismissed != null && mounted) {
      onDismissed();
      // Si la targeta continua a l'arbre (p. ex. una altra selecció), torna.
      _controller.value = 0;
    }
  }

  Future<void> _expand() async {
    setState(() => _collapsed = false);
    await _animateTo(0);
  }

  Future<void> _animateTo(double target) => _controller.animateTo(
    target,
    duration: const Duration(milliseconds: 220),
    curve: Curves.easeOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragUpdate: _onDragUpdate,
      onVerticalDragEnd: _onDragEnd,
      // Plegada, tocar-la la torna a obrir.
      onTap: _collapsed ? _expand : null,
      child: Transform.translate(
        offset: Offset(0, _offset),
        child: KeyedSubtree(
          key: _cardKey,
          // Si la targeta canvia de mida (p. ex. carrega dades), es torna a
          // informar de l'alçada visible.
          child: NotificationListener<SizeChangedLayoutNotification>(
            onNotification: (_) {
              _reportAfterLayout();
              return true;
            },
            child: SizeChangedLayoutNotifier(child: widget.child),
          ),
        ),
      ),
    );
  }
}
