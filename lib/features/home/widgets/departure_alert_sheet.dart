import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/services/departure_alert_actions.dart';
import 'package:flutter/material.dart';

/// Obre el full per triar quants minuts abans de sortir s'avisa. Retorna els
/// minuts triats, o null si es tanca sense triar.
Future<int?> showDepartureAlertSheet(
  BuildContext context,
  List<DepartureAlertOption> options,
) {
  return showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (context) => DepartureAlertSheet(options: options),
  );
}

/// Full inferior "Avisa'm abans de sortir": una opció per cada antelació.
/// Les opcions desactivades ja no són possibles perquè l'hora de l'avís ha
/// passat.
class DepartureAlertSheet extends StatelessWidget {
  const DepartureAlertSheet({required this.options, super.key});

  final List<DepartureAlertOption> options;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              tr('Avisa’m abans de sortir'),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimaryOf(context),
              ),
            ),
          ),
          for (final option in options)
            ListTile(
              enabled: option.enabled,
              leading: const Icon(Icons.notifications_active_outlined),
              title: Text(tr('{0} minuts abans', [option.minutes])),
              onTap: option.enabled
                  ? () => Navigator.pop(context, option.minutes)
                  : null,
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
