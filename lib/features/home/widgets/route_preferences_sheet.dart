import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:flutter/material.dart';

/// Obre el full de preferències de ruta. Retorna les preferències triades
/// en prémer «Aplicar», o null si l'usuari el tanca sense aplicar.
Future<RoutePreferences?> showRoutePreferencesSheet(
  BuildContext context,
  RoutePreferences current,
) {
  return showModalBottomSheet<RoutePreferences>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppTheme.surfaceOf(context),
    builder: (_) => RoutePreferencesSheet(initial: current),
  );
}

/// Full inferior «Preferències de ruta» (US #24): prioritat (més ràpida,
/// menys transbords o menys caminar), mitjans de transport permesos i
/// accessibilitat. Els canvis no s'apliquen fins que es prem «Aplicar».
class RoutePreferencesSheet extends StatefulWidget {
  const RoutePreferencesSheet({required this.initial, super.key});

  final RoutePreferences initial;

  /// Si el backend ja filtra les rutes accessibles (#299). Mentre no ho faci,
  /// l'opció es pot desar però el full avisa que encara no canvia res.
  static const bool wheelchairSupported = false;

  static const Key wheelchairSwitchKey = Key('route_preferences_wheelchair');
  static const Key resetButtonKey = Key('route_preferences_reset');
  static const Key applyButtonKey = Key('route_preferences_apply');

  static Key priorityKey(RoutePriority priority) =>
      Key('route_preferences_priority_${priority.name}');

  static Key modeKey(LegMode mode) =>
      Key('route_preferences_mode_${mode.name}');

  /// Resum curt de les preferències que no són per defecte, p. ex.
  /// «Menys transbords · Metro, Autobús · Accessible». Buit si són les per
  /// defecte.
  static String summary(RoutePreferences preferences) {
    return [
      if (preferences.priority != RoutePriority.fastest)
        preferences.priority.label,
      if (!preferences.allowsAllModes)
        [
          for (final mode in RoutePreferences.transitModes)
            if (preferences.allowedModes.contains(mode)) mode.label,
        ].join(', '),
      if (preferences.wheelchairAccessible) tr('Accessible'),
    ].join(' · ');
  }

  @override
  State<RoutePreferencesSheet> createState() => _RoutePreferencesSheetState();
}

class _RoutePreferencesSheetState extends State<RoutePreferencesSheet> {
  late RoutePreferences _draft = widget.initial;

  void _toggleMode(LegMode mode, {required bool selected}) {
    final modes = {..._draft.allowedModes};
    if (selected) {
      modes.add(mode);
    } else {
      modes.remove(mode);
    }
    // Sense cap mitjà no hi hauria rutes: el darrer no es pot treure.
    if (modes.isEmpty) return;
    setState(() => _draft = _draft.copyWith(allowedModes: modes));
  }

  @override
  Widget build(BuildContext context) {
    final onlyOneMode = _draft.allowedModes.length == 1;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Preferències de ruta'),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimaryOf(context),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr('Es desaran i s’aplicaran a totes les teves cerques.'),
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondaryOf(context),
              ),
            ),
            const SizedBox(height: 20),
            _SectionTitle(tr('Prioritat')),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final priority in RoutePriority.values) ...[
                  if (priority != RoutePriority.values.first)
                    const SizedBox(width: 8),
                  Expanded(
                    child: _PriorityTile(
                      key: RoutePreferencesSheet.priorityKey(priority),
                      priority: priority,
                      selected: _draft.priority == priority,
                      onTap: () => setState(
                        () => _draft = _draft.copyWith(priority: priority),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 20),
            _SectionTitle(tr('Mitjans de transport')),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final mode in RoutePreferences.transitModes)
                  _ModeChip(
                    key: RoutePreferencesSheet.modeKey(mode),
                    mode: mode,
                    selected: _draft.allowedModes.contains(mode),
                    // El darrer mitjà permès no es pot treure.
                    locked: onlyOneMode && _draft.allowedModes.contains(mode),
                    onChanged: (selected) =>
                        _toggleMode(mode, selected: selected),
                  ),
              ],
            ),
            if (onlyOneMode)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  tr('Cal permetre almenys un mitjà de transport.'),
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.textMutedOf(context),
                  ),
                ),
              ),
            const SizedBox(height: 20),
            _SectionTitle(tr('Accessibilitat')),
            const SizedBox(height: 4),
            SwitchListTile(
              key: RoutePreferencesSheet.wheelchairSwitchKey,
              contentPadding: EdgeInsets.zero,
              secondary: Icon(
                Icons.accessible_rounded,
                color: AppTheme.primaryOf(context),
              ),
              title: Text(
                tr('Rutes adaptades per a cadira de rodes'),
                style: TextStyle(color: AppTheme.textPrimaryOf(context)),
              ),
              subtitle: Text(
                RoutePreferencesSheet.wheelchairSupported
                    ? tr('Només parades i vehicles accessibles.')
                    : tr(
                        'Aviat disponible: de moment encara no canvia els '
                        'resultats.',
                      ),
                style: TextStyle(color: AppTheme.textSecondaryOf(context)),
              ),
              value: _draft.wheelchairAccessible,
              onChanged: (value) => setState(
                () => _draft = _draft.copyWith(wheelchairAccessible: value),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                TextButton(
                  key: RoutePreferencesSheet.resetButtonKey,
                  onPressed: _draft.isDefault
                      ? null
                      // Les bicicletes del selector no es toquen.
                      : () => setState(
                          () => _draft = RoutePreferences.defaults.copyWith(
                            useOwnBike: _draft.useOwnBike,
                            useBikeShare: _draft.useBikeShare,
                          ),
                        ),
                  child: Text(tr('Restablir')),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: RoutePreferencesSheet.applyButtonKey,
                    onPressed: () => Navigator.pop(context, _draft),
                    child: Text(tr('Aplicar')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontWeight: FontWeight.w600,
        color: AppTheme.textSecondaryOf(context),
      ),
    );
  }
}

/// Una de les tres prioritats, com una targeta amb icona que es marca en
/// triar-la.
class _PriorityTile extends StatelessWidget {
  const _PriorityTile({
    required this.priority,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final RoutePriority priority;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.primaryOf(context);
    final color = selected ? accent : AppTheme.textSecondaryOf(context);

    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? accent.withAlpha(28) : AppTheme.backgroundOf(context),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? accent : AppTheme.borderOf(context),
                width: selected ? 1.6 : 1.2,
              ),
            ),
            child: Column(
              children: [
                Icon(priority.icon, color: color),
                const SizedBox(height: 6),
                Text(
                  priority.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? accent : AppTheme.textPrimaryOf(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.mode,
    required this.selected,
    required this.locked,
    required this.onChanged,
    super.key,
  });

  final LegMode mode;
  final bool selected;

  /// És l'únic mitjà permès i no es pot treure.
  final bool locked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      avatar: Icon(mode.icon, size: 18),
      label: Text(mode.label),
      selected: selected,
      showCheckmark: false,
      onSelected: locked ? null : onChanged,
    );
  }
}
