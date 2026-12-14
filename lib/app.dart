import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/active_route/viewmodel/active_route_store.dart';
import 'package:app_mobilicat/features/active_route/widgets/active_route_banner.dart';
import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/model/planner_route_request.dart';
import 'package:app_mobilicat/features/home/view/map_screen.dart';
import 'package:app_mobilicat/features/profile/view/profile_screen.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/view/route_detail_screen.dart';
import 'package:app_mobilicat/features/routes/view/routes_screen.dart';
import 'package:app_mobilicat/features/share/model/shared_link.dart';
import 'package:app_mobilicat/features/share/services/shared_link_opener.dart';
import 'package:flutter/material.dart';

/// Main application shell managing the bottom navigation bar with the amber
/// background and 3 primary tabs: Mapa, Rutes, and Profile.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.mapTargetInbox,
    this.initialLink,
    this.linkOpener,
  });

  /// Enllaç compartit amb què s'ha obert l'app (#292).
  final SharedLink? initialLink;

  /// Per als tests; per defecte, el del backend.
  final SharedLinkOpener? linkOpener;

  /// Bústia de peticions per al mapa. Per als tests; per defecte, la de l'app.
  final MapTargetInbox? mapTargetInbox;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _currentIndex = 0; // Map (Home) is now index 0 and selected by default.

  /// Rutes que la pestanya Rutes demana obrir al planificador del mapa.
  final ValueNotifier<PlannerRouteRequest?> _routeRequests = ValueNotifier(
    null,
  );

  /// Parades i línies que altres pantalles demanen veure al mapa.
  final ValueNotifier<MapTargetRequest?> _mapTargets = ValueNotifier(null);

  late final MapTargetInbox _inbox =
      widget.mapTargetInbox ?? MapTargetInbox.instance;

  @override
  void initState() {
    super.initState();
    _inbox.requests.addListener(_openOnMap);
    _links.addListener(_openNewLink);
    _activeRoute.openRequested.addListener(_openActiveRoute);
    // Pot haver arribat abans que es creés la pantalla.
    WidgetsBinding.instance.addPostFrameCallback((_) => _openActiveRoute());
    final link = widget.initialLink;
    if (link != null) {
      // Després del primer frame: el mapa ja es pot moure.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_openLink(link)),
      );
    }
  }

  @override
  void dispose() {
    _inbox.requests.removeListener(_openOnMap);
    _links.removeListener(_openNewLink);
    _activeRoute.openRequested.removeListener(_openActiveRoute);
    _ownLinkOpener?.dispose();
    _mapTargets.dispose();
    _routeRequests.dispose();
    super.dispose();
  }

  // ── Enllaços compartits (#292) ───────────────────────────────────────

  SharedLinkOpener? _ownLinkOpener;
  SharedLinkOpener get _linkOpener =>
      widget.linkOpener ?? (_ownLinkOpener ??= SharedLinkOpener());
  final ValueNotifier<SharedLink?> _links = SharedLinkInbox.instance.links;
  int _linkRequest = 0;

  /// Un enllaç obert amb l'app ja en marxa.
  void _openNewLink() {
    final link = _links.value;
    if (link != null) unawaited(_openLink(link));
  }

  Future<void> _openLink(SharedLink link) async {
    final request = ++_linkRequest;
    try {
      final target = await _linkOpener.resolve(link);
      // Si mentrestant se n'ha obert un altre, mana l'últim.
      if (mounted && request == _linkRequest) _inbox.post(target);
    } on SharedLinkException catch (error) {
      if (!mounted || request != _linkRequest) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  // ── Ruta activa (US #50) ─────────────────────────────────────────────

  final ActiveRouteStore _activeRoute = ActiveRouteStore.instance;

  /// L'usuari ha tocat una notificació de la ruta activa (#315).
  void _openActiveRoute() {
    if (!mounted || !_activeRoute.openRequested.value) return;
    _activeRoute.openRequested.value = false;
    final itinerary = _activeRoute.route?.itinerary;
    if (itinerary == null) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    _openItinerary(itinerary);
  }

  /// Obre el detall de la ruta activa, amb el que l'afecta, o l'alternativa.
  void _openItinerary(Itinerary itinerary) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RouteDetailScreen(itinerary: itinerary),
      ),
    );
  }

  /// Passa al mapa i hi obre la ruta triada.
  void _openRoute(PlannerPlace origin, PlannerPlace destination) {
    setState(() => _currentIndex = 0);
    _routeRequests.value = PlannerRouteRequest(
      origin: origin,
      destination: destination,
    );
  }

  /// Passa al mapa i hi mostra la parada o la línia demanada. Primer tanca
  /// les pantalles obertes per sobre (el perfil també es pot obrir des d'altres
  /// llocs), de manera que es vegi el mapa amb la fitxa.
  void _openOnMap() {
    final request = _inbox.requests.value;
    if (request == null) return;

    Navigator.of(context).popUntil((route) => route.isFirst);
    if (request case OpenRouteRequest(
      :final origin,
      :final destination,
      :final itinerary,
    )) {
      _openRoute(origin, destination);
      if (itinerary != null) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (detailContext) => RouteDetailScreen(
              itinerary: itinerary,
              isShared: true,
              onSwap: () {
                Navigator.pop(detailContext);
                _openRoute(destination, origin);
              },
            ),
          ),
        );
      }
      return;
    }
    setState(() => _currentIndex = 0);
    _mapTargets.value = request;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Ordre de pantalles: [Mapa, Rutes, Perfil]
      body: Column(
        children: [
          Expanded(
            child: IndexedStack(
              index: _currentIndex,
              children: [
                MapScreen(
                  routeRequests: _routeRequests,
                  targetRequests: _mapTargets,
                  visible: _currentIndex == 0,
                ),
                RoutesScreen(onOpenRoute: _openRoute),
                ProfileScreen(visible: _currentIndex == 2),
              ],
            ),
          ),
          ActiveRouteBanner(onOpen: _openItinerary),
        ],
      ),
      bottomNavigationBar: _AmberBottomNavBar(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
      ),
    );
  }
}

/// Amber bottom navigation bar matching the mockup design,
/// featuring a blue rounded square indicator for the active screen.
class _AmberBottomNavBar extends StatelessWidget {
  const _AmberBottomNavBar({required this.currentIndex, required this.onTap});

  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      decoration: BoxDecoration(
        // Taronja en mode clar; blau del logotip en mode fosc.
        color: AppTheme.navBarOf(context),
        boxShadow: const [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 8,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.only(
          top: 6,
          bottom: bottomInset > 0 ? bottomInset : 6,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            // 1r Lloc: MAPA (Índex 0)
            _NavBarItem(
              icon: MapPinIcon(isSelected: currentIndex == 0),
              label: tr('Mapa'),
              isSelected: currentIndex == 0,
              onTap: () => onTap(0),
            ),
            // 2n Lloc: RUTES (Índex 1)
            _NavBarItem(
              icon: _RouteIcon(isSelected: currentIndex == 1),
              label: tr('Rutes'),
              isSelected: currentIndex == 1,
              onTap: () => onTap(1),
            ),
            // 3r Lloc: Perfil (Índex 2)
            _NavBarItem(
              icon: _WarningIcon(isSelected: currentIndex == 2),
              label: tr('Perfil'),
              isSelected: currentIndex == 2,
              onTap: () => onTap(2),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavBarItem extends StatelessWidget {
  const _NavBarItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final Widget icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkResponse(
        onTap: onTap,
        radius: 36,
        highlightColor: Colors.transparent,
        splashColor: AppTheme.navBarContentOf(context).withAlpha(30),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Blue rounded square indicator for the active screen
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                width: 44,
                height: 40,
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppTheme.navBarIndicatorOf(context)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: Colors.black.withAlpha(45),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Center(child: icon),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: AppTheme.navBarContentOf(context),
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Transit route icon with path and destination pin.
class _RouteIcon extends StatelessWidget {
  const _RouteIcon({required this.isSelected});
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.alt_route_rounded,
      size: 24,
      color: isSelected
          ? AppTheme.navBarSelectedIconOf(context)
          : AppTheme.navBarContentOf(context),
    );
  }
}

/// Map icon with folded map and pin marker.
///
/// El pin porta un contorn del color del fons (la barra o el quadre de la
/// pestanya activa) perquè es destaqui sobre el mapa encara que tots dos
/// siguin del mateix color.
class MapPinIcon extends StatelessWidget {
  const MapPinIcon({required this.isSelected, super.key});
  final bool isSelected;

  static const pinKey = Key('map-pin-icon-pin');
  static const outlineKey = Key('map-pin-icon-outline');

  /// Color del pin: taronja a la pestanya activa; sense seleccionar, blanc
  /// sobre la barra taronja (o taronja sobre la barra blava del mode fosc).
  static Color pinColorOf(BuildContext context, {required bool isSelected}) {
    if (isSelected || AppTheme.isDark(context)) return AppTheme.accentOrange;
    return Colors.white;
  }

  @override
  Widget build(BuildContext context) {
    final background = isSelected
        ? AppTheme.navBarIndicatorOf(context)
        : AppTheme.navBarOf(context);

    return SizedBox(
      width: 26,
      height: 26,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Icon(
            Icons.map_rounded,
            size: 23,
            color: isSelected
                ? AppTheme.navBarSelectedIconOf(context)
                : AppTheme.navBarContentOf(context),
          ),
          // Contorn: el mateix pin una mica més gran, del color del fons.
          Positioned(
            top: -1,
            right: 0,
            child: Icon(
              Icons.location_on,
              key: outlineKey,
              size: 17,
              color: background,
            ),
          ),
          Positioned(
            top: 1,
            right: 2,
            child: Icon(
              Icons.location_on,
              key: pinKey,
              size: 13,
              color: pinColorOf(context, isSelected: isSelected),
            ),
          ),
        ],
      ),
    );
  }
}

/// Profile warning triangle icon.
class _WarningIcon extends StatelessWidget {
  const _WarningIcon({required this.isSelected});
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.account_circle_outlined,
      size: 24,
      color: isSelected
          ? AppTheme.navBarSelectedIconOf(context)
          : AppTheme.navBarContentOf(context),
    );
  }
}
