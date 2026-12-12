import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/admin/model/admin_models.dart';
import 'package:app_mobilicat/features/admin/services/admin_api_service.dart';
import 'package:app_mobilicat/features/admin/viewmodel/admin_list_viewmodel.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_list.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_widgets.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:flutter/material.dart';

/// Si un administrador ja ha revisat la incidència.
enum _Review {
  all(null),
  waiting(IncidentValidation.unconfirmed),
  confirmed(IncidentValidation.confirmed),
  dismissed(IncidentValidation.dismissed);

  _Review(this.validation);

  final IncidentValidation? validation;
}

/// Incidències de l'app: un administrador pot tancar o esborrar-ne
/// qualsevol, i confirmar o marcar com a falses les dels usuaris (#250).
class AdminIncidentsPage extends StatefulWidget {
  const AdminIncidentsPage({
    required this.api,
    required this.onChanged,
    super.key,
  });

  final AdminApiService api;

  /// S'ha canviat alguna cosa: cal actualitzar el resum.
  final VoidCallback onChanged;

  @override
  State<AdminIncidentsPage> createState() => _AdminIncidentsPageState();
}

class _AdminIncidentsPageState extends State<AdminIncidentsPage> {
  IncidentStatus _status = IncidentStatus.active;
  _Review _review = _Review.all;
  String _search = '';
  late final _list = AdminListViewModel<AdminIncident>(_loader());

  AdminPageLoader<AdminIncident> _loader() {
    final (status, review, search) = (_status, _review, _search);
    return (page) => widget.api.fetchIncidents(
      status: status,
      validation: review.validation,
      search: search,
      page: page,
    );
  }

  @override
  void initState() {
    super.initState();
    unawaited(_list.refresh());
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  void _filter({IncidentStatus? status, _Review? review, String? search}) {
    setState(() {
      _review = review ?? _review;
      _status = status ?? _status;
      _search = search ?? _search;
    });
    unawaited(_list.reset(_loader()));
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    final changed = await runAdminAction(context, action, done: done);
    if (!changed || !mounted) return;
    widget.onChanged();
    await _list.refresh();
  }

  Future<void> _validate(AdminIncident incident, {required bool isTrue}) =>
      _run(
        () => widget.api.validateIncident(incident.incidentId, isTrue: isTrue),
        isTrue
            ? tr('Incidència confirmada.')
            : tr('Marcada com a falsa: ja no surt a l’app.'),
      );

  Future<void> _delete(AdminIncident incident) async {
    final confirmed = await confirmAdminAction(
      context,
      title: tr('Vols esborrar aquesta incidència?'),
      text: tr(
        'Desapareixerà de l’app i de l’historial. No es pot desfer. Si només '
        'ha acabat, tanca-la.',
      ),
      action: tr('Esborra'),
    );
    if (!confirmed) return;
    await _run(
      () => widget.api.deleteIncident(incident.incidentId),
      tr('Incidència esborrada.'),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AdminPageLayout(
      title: tr('Incidències'),
      onRefresh: () => unawaited(_list.refresh()),
      filters: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminSearchField(
            hint: tr('Cerca a la descripció'),
            onChanged: (search) => _filter(search: search),
          ),
          const SizedBox(height: 10),
          AdminFilter<IncidentStatus>(
            options: {
              IncidentStatus.active: tr('Actives'),
              IncidentStatus.scheduled: tr('Programades'),
              IncidentStatus.expired: tr('Acabades'),
            },
            selected: _status,
            onChanged: (status) => _filter(status: status),
          ),
          const SizedBox(height: 8),
          AdminFilter<_Review>(
            options: {
              _Review.all: tr('Totes'),
              _Review.waiting: tr('Sense revisar'),
              _Review.confirmed: tr('Confirmades'),
              _Review.dismissed: tr('Falses'),
            },
            selected: _review,
            onChanged: (review) => _filter(review: review),
          ),
        ],
      ),
      child: AdminListView<AdminIncident>(
        viewModel: _list,
        emptyIcon: Icons.check_circle_outline_rounded,
        emptyText: tr('No hi ha cap incidència amb aquests filtres.'),
        itemBuilder: (context, incident) => _IncidentCard(
          incident: incident,
          onClose: incident.status == IncidentStatus.active
              ? () => unawaited(
                  _run(
                    () => widget.api.closeIncident(incident.incidentId),
                    tr('Incidència tancada.'),
                  ),
                )
              : null,
          onValidate: ({required isTrue}) =>
              unawaited(_validate(incident, isTrue: isTrue)),
          onDelete: () => unawaited(_delete(incident)),
        ),
      ),
    );
  }
}

class _IncidentCard extends StatelessWidget {
  const _IncidentCard({
    required this.incident,
    required this.onClose,
    required this.onValidate,
    required this.onDelete,
  });

  final AdminIncident incident;

  /// Null si no està activa.
  final VoidCallback? onClose;
  final void Function({required bool isTrue}) onValidate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final author = incident.author;
    final (startsAt, endsAt) = (incident.startsAt, incident.endsAt);
    final details = [
      if (author != null)
        '@${author.nickname}'
      else if (incident.source == IncidentSource.official)
        tr('Oficial')
      else
        tr('Usuari eliminat'),
      if (startsAt != null && endsAt != null)
        tr('De {0} a {1}', [formatAdminDate(startsAt), formatAdminDate(endsAt)])
      else if (startsAt != null)
        tr('Des de {0}', [formatAdminDate(startsAt)]),
    ];

    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              AdminChip(label: incident.type.label, icon: incident.type.icon),
              if (incident.line case final line?)
                AdminChip(
                  label: tr('Línia {0}', [line]),
                  icon: Icons.route_rounded,
                ),
              if (incident.stop case final stop?)
                AdminChip(label: stop, icon: Icons.place_outlined),
              if (incident.validation == IncidentValidation.confirmed)
                AdminChip(
                  label: tr('Confirmada'),
                  icon: Icons.verified_outlined,
                  tone: AdminTone.success,
                )
              else if (incident.validation == IncidentValidation.dismissed)
                AdminChip(
                  label: tr('Falsa'),
                  icon: Icons.cancel_outlined,
                  tone: AdminTone.danger,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            incident.description,
            style: TextStyle(
              fontSize: 15,
              color: AppTheme.textPrimaryOf(context),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            details.join(' · '),
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondaryOf(context),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (incident.canBeReviewed) ...[
                if (incident.validation != IncidentValidation.confirmed)
                  OutlinedButton.icon(
                    onPressed: () => onValidate(isTrue: true),
                    icon: const Icon(Icons.verified_outlined, size: 18),
                    label: Text(tr('Confirma-la')),
                  ),
                if (incident.validation != IncidentValidation.dismissed)
                  OutlinedButton.icon(
                    onPressed: () => onValidate(isTrue: false),
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: Text(tr('Marca-la com a falsa')),
                  ),
              ],
              if (onClose != null)
                OutlinedButton.icon(
                  onPressed: onClose,
                  icon: const Icon(Icons.done_rounded, size: 18),
                  label: Text(tr('Tanca-la')),
                ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: AdminTone.danger.of(context),
                ),
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: Text(tr('Esborra')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
