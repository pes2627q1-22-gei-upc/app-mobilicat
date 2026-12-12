import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Una secció del panell.
@immutable
class AdminDestination {
  const AdminDestination({
    required this.label,
    required this.icon,
    required this.page,
    this.pending = 0,
  });

  final String label;
  final IconData icon;
  final Widget page;

  /// Coses per decidir: surten en un comptador al costat del nom.
  final int pending;
}

/// Marc del panell d'administració (#286).
///
/// - En pantalles amples, menú lateral amb el nom de qui hi ha entrat i la
///   sortida cap a l'app.
/// - En pantalles estretes, barra a baix i la sortida a dalt.
///
/// Només es construeix la secció oberta: en tornar a una altra, es torna a
/// carregar i les dades sempre són les d'ara.
class AdminShell extends StatelessWidget {
  const AdminShell({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.userName,
    required this.onExit,
    super.key,
  });

  final List<AdminDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Nom de l'administrador que ha iniciat sessió.
  final String userName;

  /// Torna a l'app.
  final VoidCallback onExit;

  /// A partir d'aquesta amplada hi ha menú lateral.
  static const double wideBreakpoint = 900;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= wideBreakpoint;
    final page = KeyedSubtree(
      key: ValueKey(selectedIndex),
      child: destinations[selectedIndex].page,
    );
    final background = AppTheme.isDark(context)
        ? AppTheme.darkBackground
        : AppTheme.backgroundLight;

    if (wide) {
      return Scaffold(
        backgroundColor: background,
        body: Row(
          children: [
            _SideMenu(shell: this),
            Expanded(child: SafeArea(left: false, child: page)),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: _menuColor(context),
        foregroundColor: Colors.white,
        automaticallyImplyLeading: false,
        title: Text(
          tr('Administració'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: tr('Torna a l’app'),
            onPressed: onExit,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: page,
      bottomNavigationBar: NavigationBar(
        backgroundColor: AppTheme.surfaceOf(context),
        selectedIndex: selectedIndex,
        onDestinationSelected: onSelected,
        destinations: [
          for (final destination in destinations)
            NavigationDestination(
              icon: Badge.count(
                count: destination.pending,
                isLabelVisible: destination.pending > 0,
                child: Icon(destination.icon),
              ),
              label: destination.label,
            ),
        ],
      ),
    );
  }
}

/// Blau marí de l'app; en mode fosc, el gris de les barres.
Color _menuColor(BuildContext context) =>
    AppTheme.isDark(context) ? AppTheme.darkSurface : AppTheme.primaryDark;

class _SideMenu extends StatelessWidget {
  const _SideMenu({required this.shell});

  final AdminShell shell;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _menuColor(context),
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: 232,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 24, 20, 0),
                child: Text(
                  'MobiliCat',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 24),
                child: Text(
                  tr('Administració'),
                  style: const TextStyle(color: AppTheme.navBarAmber),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final (index, destination)
                          in shell.destinations.indexed)
                        _SideMenuItem(
                          destination: destination,
                          selected: index == shell.selectedIndex,
                          onTap: () => shell.onSelected(index),
                        ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1, color: Colors.white24),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                child: Text(
                  shell.userName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: shell.onExit,
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: Text(tr('Torna a l’app')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SideMenuItem extends StatelessWidget {
  const _SideMenuItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final AdminDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // L'ambre de la barra inferior de l'app marca la secció oberta.
    final foreground = selected ? AppTheme.navBarContent : Colors.white;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Material(
        color: selected ? AppTheme.navBarAmber : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Semantics(
            selected: selected,
            button: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(
                children: [
                  Icon(destination.icon, size: 20, color: foreground),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      destination.label,
                      style: TextStyle(
                        color: foreground,
                        fontWeight: selected
                            ? FontWeight.bold
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (destination.pending > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppTheme.navBarContent
                            : AppTheme.navBarAmber,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${destination.pending}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: selected
                              ? Colors.white
                              : AppTheme.navBarContent,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
