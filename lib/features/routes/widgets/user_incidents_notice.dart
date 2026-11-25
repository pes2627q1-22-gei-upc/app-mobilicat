import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:flutter/material.dart';

/// Text curt per als avisos d'usuaris, p. ex. "2 avisos d'usuaris".
String userIncidentsLabel(int count) =>
    count == 1 ? tr('1 avís d’usuaris') : tr('{0} avisos d’usuaris', [count]);

/// Avís petit (no oficial) d'incidències reportades per altres usuaris.
///
/// És més discret que el de les incidències oficials dels operadors: no
/// estan verificades.
class UserIncidentsChip extends StatelessWidget {
  const UserIncidentsChip({required this.incidents, super.key});

  final List<IncidentReport> incidents;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: AppTheme.backgroundOf(context),
        shape: StadiumBorder(
          side: BorderSide(color: AppTheme.borderOf(context)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showUserIncidentsPopup(context, incidents),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.groups_rounded,
                  size: 16,
                  color: AppTheme.textSecondaryOf(context),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    tr('{0} · no oficial', [
                      userIncidentsLabel(incidents.length),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondaryOf(context),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: AppTheme.textMutedOf(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Finestra petita amb els avisos d'usuaris de la ruta.
Future<void> showUserIncidentsPopup(
  BuildContext context,
  List<IncidentReport> incidents,
) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(userIncidentsLabel(incidents.length)),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: [
            Text(
              tr(
                'Reportats per altres usuaris a prop de la ruta. No són '
                'avisos oficials dels operadors.',
              ),
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondaryOf(context),
              ),
            ),
            const SizedBox(height: 8),
            for (final incident in incidents) _UserIncidentTile(incident),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(tr('D’acord')),
        ),
      ],
    ),
  );
}

class _UserIncidentTile extends StatelessWidget {
  const _UserIncidentTile(this.incident);

  final IncidentReport incident;

  @override
  Widget build(BuildContext context) {
    final target = incident.lineOrStreet?.trim();
    final description = incident.description?.trim();

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(incident.type.icon, color: incident.severity.color),
      title: Text(
        [
          incident.type.label,
          if (target != null && target.isNotEmpty) target,
        ].join(' · '),
      ),
      subtitle: Text(
        [
          tr('Gravetat: {0}', [incident.severity.label.toLowerCase()]),
          if (description != null && description.isNotEmpty) description,
        ].join('\n'),
      ),
    );
  }
}
