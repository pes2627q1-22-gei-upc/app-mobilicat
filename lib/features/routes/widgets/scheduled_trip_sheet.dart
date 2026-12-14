import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/services/route_reminders_service.dart';
import 'package:flutter/material.dart';

/// Full inferior per programar un trajecte o editar-ne un (US #269, #270).
///
/// Si [initial] és null es crea un trajecte nou a partir de [origin] i
/// [destination] (que vénen de l'itinerari o de la ruta desada); si no,
/// s'edita i apareix el botó d'esborrar.
///
/// En desar crida [onSave] i es tanca amb el [ScheduledTrip] resultant (amb
/// l'`id` buit si és nou). En esborrar, després de confirmar-ho, crida
/// [onDelete] i es tanca amb null. Triar un altre origen o destí no és cosa
/// del full: [onPickOrigin] i [onPickDestination] ho deleguen.
class ScheduledTripSheet extends StatefulWidget {
  const ScheduledTripSheet({
    required this.today,
    this.initial,
    this.origin,
    this.destination,
    this.suggestedName,
    this.favouriteRouteId,
    this.initialDate,
    this.initialTimeMode,
    this.initialMinuteOfDay,
    this.initialRecurrence,
    this.initialWeekdays = const {},
    this.durationMinutes,
    this.showGoogleSync = true,
    this.googleConnected = true,
    this.onSave,
    this.onDelete,
    this.onPickOrigin,
    this.onPickDestination,
    this.requestNotificationPermission,
    this.notificationsEnabled,
    super.key,
  }) : assert(
         initial != null || (origin != null && destination != null),
         'Cal un trajecte, o un origen i un destí',
       );

  final DateTime today;
  final ScheduledTrip? initial;
  final ScheduledTripPlace? origin;
  final ScheduledTripPlace? destination;

  /// Nom prellenat en un trajecte nou.
  final String? suggestedName;

  /// Ruta desada de la qual ve el trajecte nou, si en ve.
  final String? favouriteRouteId;

  /// Dia prellenat en un trajecte nou (per defecte, [today]).
  final DateTime? initialDate;

  /// Tipus d'hora prellenat en un trajecte nou (per defecte, arribada).
  final ScheduledTripTimeMode? initialTimeMode;

  /// Hora prellenada en un trajecte nou, en minuts des de mitjanit (per
  /// defecte, les 9:00).
  final int? initialMinuteOfDay;

  /// Recurrència prellenada en un trajecte nou (per defecte, un sol cop).
  final ScheduledTripRecurrence? initialRecurrence;

  /// Dies prellenats si el trajecte nou es repeteix; si és buit, els feiners.
  final Set<Weekday> initialWeekdays;

  /// Durada prevista del trajecte nou, si se sap (no es pot editar).
  final int? durationMinutes;

  /// Si es mostra el commutador de Google Calendar; s'amaga si el backend no
  /// el té configurat.
  final bool showGoogleSync;

  /// Si hi ha un compte de Google connectat; si no, no es pot sincronitzar.
  final bool googleConnected;
  final ValueChanged<ScheduledTrip>? onSave;
  final ValueChanged<ScheduledTrip>? onDelete;
  final VoidCallback? onPickOrigin;
  final VoidCallback? onPickDestination;

  /// Demana permís per notificar en triar un avís. Per defecte, el de
  /// [RouteRemindersService].
  final Future<bool> Function()? requestNotificationPermission;

  /// Si les notificacions estan activades a Preferències. Per defecte, el
  /// valor de [RouteRemindersService].
  final bool Function()? notificationsEnabled;

  static const int maxNameLength = 50;

  @override
  State<ScheduledTripSheet> createState() => _ScheduledTripSheetState();
}

class _ScheduledTripSheetState extends State<ScheduledTripSheet> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.initial?.name ?? _shorten(widget.suggestedName ?? ''),
  );

  /// El nom proposat pot ser una adreça llarga, i el camp només limita el
  /// que s'hi escriu.
  static String _shorten(String name) =>
      name.length <= ScheduledTripSheet.maxNameLength
      ? name
      : name.substring(0, ScheduledTripSheet.maxNameLength).trim();

  late ScheduledTripTimeMode _timeMode =
      widget.initial?.timeMode ??
      widget.initialTimeMode ??
      ScheduledTripTimeMode.arriveBy;
  late int _minuteOfDay =
      widget.initial?.minuteOfDay ?? widget.initialMinuteOfDay ?? 9 * 60;
  late ScheduledTripRecurrence _recurrence =
      widget.initial?.recurrence ??
      widget.initialRecurrence ??
      ScheduledTripRecurrence.once;
  late DateTime _date = ScheduledTrip.dateOnly(
    widget.initial?.startDate ?? widget.initialDate ?? widget.today,
  );
  late final Set<Weekday> _weekdays =
      (widget.initial?.weekdays.isNotEmpty ?? false)
      ? {...widget.initial!.weekdays}
      : widget.initial == null && widget.initialWeekdays.isNotEmpty
      ? {...widget.initialWeekdays}
      : {
          Weekday.monday,
          Weekday.tuesday,
          Weekday.wednesday,
          Weekday.thursday,
          Weekday.friday,
        };
  late int? _alertMinutes = widget.initial?.alertMinutesBefore;

  /// Explica per què l'avís podria no arribar (notificacions apagades o
  /// sense permís). El trajecte es desa igualment.
  String? _alertNote;

  /// Durada prevista del trajecte, si se sap: sense ella no es pot calcular
  /// quan cal sortir d'un trajecte d'hora d'arribada.
  int? get _duration =>
      widget.initial?.durationMinutes ?? widget.durationMinutes;

  /// Sense compte connectat no es pot canviar, però es conserva: en tornar-lo
  /// a connectar, el trajecte s'hi copia.
  late bool _syncToGoogle = widget.initial?.syncToGoogle ?? false;

  /// Els errors només es mostren un cop s'ha intentat desar.
  bool _submitted = false;

  ScheduledTrip get _base =>
      widget.initial ??
      ScheduledTrip(
        id: '',
        name: '',
        origin: widget.origin!,
        destination: widget.destination!,
        timeMode: _timeMode,
        minuteOfDay: _minuteOfDay,
        startDate: _date,
        favouriteRouteId: widget.favouriteRouteId,
        durationMinutes: widget.durationMinutes,
      );

  bool get _nameMissing => _nameController.text.trim().isEmpty;
  bool get _weekdaysMissing =>
      _recurrence == ScheduledTripRecurrence.weekly && _weekdays.isEmpty;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _minuteOfDay ~/ 60,
        minute: _minuteOfDay % 60,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _minuteOfDay = picked.hour * 60 + picked.minute);
    }
  }

  /// En triar un avís (just després del gest de l'usuari) es comprova que
  /// les notificacions estiguin activades i se'n demana permís.
  Future<void> _chooseAlert(int? minutes) async {
    setState(() {
      _alertMinutes = minutes;
      _alertNote = null;
    });
    if (minutes == null) return;

    final enabled =
        (widget.notificationsEnabled ??
        () => RouteRemindersService.instance.notificationsEnabled)();
    if (!enabled) {
      setState(
        () => _alertNote = tr(
          'Tens les notificacions desactivades a Preferències. Activa-les '
          'per rebre l’avís.',
        ),
      );
      return;
    }

    final granted =
        await (widget.requestNotificationPermission ??
            RouteRemindersService.instance.requestPermission)();
    if (!granted && mounted && _alertMinutes == minutes) {
      setState(
        () => _alertNote = tr(
          'Permet les notificacions al navegador o al dispositiu per rebre '
          'l’avís.',
        ),
      );
    }
  }

  Future<void> _pickDate() async {
    final today = ScheduledTrip.dateOnly(widget.today);
    final first = _date.isBefore(today) ? _date : today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: first,
      lastDate: DateTime(today.year + 2, today.month, today.day),
    );
    if (picked != null && mounted) {
      setState(() => _date = ScheduledTrip.dateOnly(picked));
    }
  }

  void _save() {
    setState(() => _submitted = true);
    if (_nameMissing || _weekdaysMissing) return;
    final trip = _base.copyWith(
      name: _nameController.text.trim(),
      timeMode: _timeMode,
      minuteOfDay: _minuteOfDay,
      startDate: _date,
      recurrence: _recurrence,
      weekdays: _recurrence == ScheduledTripRecurrence.weekly
          ? Set.of(_weekdays)
          : const {},
      alertMinutesBefore: () => _alertMinutes,
      syncToGoogle: _syncToGoogle,
    );
    widget.onSave?.call(trip);
    Navigator.pop(context, trip);
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Vols esborrar aquest trajecte?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancel·la')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              tr('Esborra'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    widget.onDelete?.call(widget.initial!);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final base = _base;
    final error = Theme.of(context).colorScheme.error;
    final isEdit = widget.initial != null;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          8,
          20,
          20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isEdit ? tr('Edita el trajecte') : tr('Programa un trajecte'),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimaryOf(context),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              maxLength: ScheduledTripSheet.maxNameLength,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: tr('Nom'),
                border: const OutlineInputBorder(),
                errorText: _submitted && _nameMissing
                    ? tr('Posa un nom al trajecte.')
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 4),
            _PlaceRow(
              icon: Icons.trip_origin_rounded,
              label: tr('Origen'),
              place: base.origin,
              onPick: widget.onPickOrigin,
            ),
            const SizedBox(height: 8),
            _PlaceRow(
              icon: Icons.place_rounded,
              label: tr('Destí'),
              place: base.destination,
              onPick: widget.onPickDestination,
            ),
            const SizedBox(height: 16),
            SegmentedButton<ScheduledTripTimeMode>(
              showSelectedIcon: false,
              segments: [
                for (final mode in ScheduledTripTimeMode.values)
                  ButtonSegment(value: mode, label: Text(mode.label)),
              ],
              selected: {_timeMode},
              onSelectionChanged: (selection) =>
                  setState(() => _timeMode = selection.first),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickTime,
              icon: const Icon(Icons.schedule_rounded),
              label: Text(ScheduledTrip.formatMinuteOfDay(_minuteOfDay)),
            ),
            const SizedBox(height: 16),
            SegmentedButton<ScheduledTripRecurrence>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: ScheduledTripRecurrence.once,
                  label: Text(tr('Un sol cop')),
                ),
                ButtonSegment(
                  value: ScheduledTripRecurrence.weekly,
                  label: Text(tr('Es repeteix')),
                ),
              ],
              selected: {_recurrence},
              onSelectionChanged: (selection) =>
                  setState(() => _recurrence = selection.first),
            ),
            const SizedBox(height: 12),
            if (_recurrence == ScheduledTripRecurrence.once)
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.event_rounded),
                label: Text(ScheduledTrip.formatDisplayDate(_date)),
              )
            else ...[
              Text(
                tr('Dies de la setmana'),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondaryOf(context),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final day in Weekday.values)
                    FilterChip(
                      label: Text(day.label),
                      selected: _weekdays.contains(day),
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _weekdays.add(day);
                        } else {
                          _weekdays.remove(day);
                        }
                      }),
                    ),
                ],
              ),
              if (_submitted && _weekdaysMissing)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    tr('Tria almenys un dia.'),
                    style: TextStyle(color: error, fontSize: 12),
                  ),
                ),
            ],
            const SizedBox(height: 16),
            Text(
              tr('Avisa’m abans de sortir'),
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondaryOf(context),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(tr('Sense avís')),
                  selected: _alertMinutes == null,
                  onSelected: (_) => unawaited(_chooseAlert(null)),
                ),
                for (final minutes in scheduledTripAlertOptions)
                  ChoiceChip(
                    label: Text(tr('{0} min', [minutes])),
                    selected: _alertMinutes == minutes,
                    onSelected: (_) => unawaited(_chooseAlert(minutes)),
                  ),
              ],
            ),
            for (final note in [
              if (_alertMinutes != null &&
                  _timeMode == ScheduledTripTimeMode.arriveBy &&
                  _duration == null)
                tr(
                  'Sense la durada del trajecte no podem calcular quan has de '
                  'sortir.',
                ),
              ?_alertNote,
            ])
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  note,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondaryOf(context),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            if (widget.showGoogleSync)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Afegeix a Google Calendar')),
                subtitle: widget.googleConnected
                    ? null
                    : Text(
                        tr('Connecta un compte de Google per sincronitzar-lo'),
                      ),
                value: widget.googleConnected && _syncToGoogle,
                onChanged: widget.googleConnected
                    ? (value) => setState(() => _syncToGoogle = value)
                    : null,
              ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: _save, child: Text(tr('Desa'))),
            ),
            if (isEdit)
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: _delete,
                  style: TextButton.styleFrom(foregroundColor: error),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: Text(tr('Esborra')),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Origen o destí, de només lectura; tocar-lo avisa [onPick] si n'hi ha.
class _PlaceRow extends StatelessWidget {
  const _PlaceRow({
    required this.icon,
    required this.label,
    required this.place,
    required this.onPick,
  });

  final IconData icon;
  final String label;
  final ScheduledTripPlace place;
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onPick,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.backgroundOf(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.borderOf(context)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppTheme.primaryOf(context)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondaryOf(context),
                    ),
                  ),
                  Text(
                    place.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
            if (onPick != null)
              Icon(
                Icons.chevron_right_rounded,
                color: AppTheme.textMutedOf(context),
              ),
          ],
        ),
      ),
    );
  }
}
