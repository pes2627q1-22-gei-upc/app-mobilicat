import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/route_reminder.dart';
import 'package:app_mobilicat/features/routes/services/favourite_routes_api_service.dart';
import 'package:app_mobilicat/features/routes/services/route_reminders_service.dart';
import 'package:flutter/material.dart';

/// Dades que l'usuari tria per desar una ruta.
@immutable
class SaveRouteRequest {
  const SaveRouteRequest({
    required this.name,
    required this.weekdays,
    required this.targetTime,
    required this.timePreference,
    this.reminderMinutes,
  });

  final String name;
  final Set<Weekday> weekdays;

  /// `HH:MM`.
  final String targetTime;
  final TimePreference timePreference;

  /// Minuts abans de la sortida en què s'avisa, o null si no es vol avís.
  final int? reminderMinutes;
}

/// Full inferior «Desa la ruta» (#187): nom, dies de la setmana, hora de
/// sortida o d'arribada, l'avís abans de sortir (#51) i el botó per desar.
///
/// [onSave] fa la petició; si llança un [FavouriteRoutesException], el full
/// en mostra el missatge i es queda obert. Si acaba bé, es tanca amb `true`.
class SaveRouteSheet extends StatefulWidget {
  const SaveRouteSheet({
    required this.itinerary,
    required this.onSave,
    this.requestNotificationPermission,
    this.notificationsEnabled,
    super.key,
  });

  final Itinerary itinerary;
  final Future<void> Function(SaveRouteRequest request) onSave;

  /// Demana permís per notificar en triar un avís. Per defecte, el de
  /// [RouteRemindersService].
  final Future<bool> Function()? requestNotificationPermission;

  /// Si les notificacions estan activades a Preferències. Per defecte, el
  /// valor de [RouteRemindersService].
  final bool Function()? notificationsEnabled;

  static const int maxNameLength = 50;

  /// «Origen → Destí», retallat a [maxNameLength] caràcters.
  static String defaultName(Itinerary itinerary) {
    final name = '${itinerary.origin.name} → ${itinerary.destination.name}'
        .trim();
    return name.length <= maxNameLength
        ? name
        : name.substring(0, maxNameLength).trim();
  }

  static String formatTime(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';

  @override
  State<SaveRouteSheet> createState() => _SaveRouteSheetState();
}

class _SaveRouteSheetState extends State<SaveRouteSheet> {
  late final TextEditingController _nameController = TextEditingController(
    text: SaveRouteSheet.defaultName(widget.itinerary),
  );
  final Set<Weekday> _weekdays = {
    Weekday.monday,
    Weekday.tuesday,
    Weekday.wednesday,
    Weekday.thursday,
    Weekday.friday,
  };
  TimePreference _preference = TimePreference.departAt;
  late TimeOfDay _time = TimeOfDay.fromDateTime(widget.itinerary.startTime);

  /// Minuts d'antelació de l'avís; null si no se'n vol.
  int? _reminderMinutes;

  /// Explica per què potser no arribarà l'avís triat.
  String? _reminderNote;

  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  bool get _canSave =>
      !_saving &&
      _nameController.text.trim().isNotEmpty &&
      _weekdays.isNotEmpty;

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null && mounted) setState(() => _time = picked);
  }

  /// En triar un avís es demana permís per notificar (a la web, el navegador
  /// només el deixa demanar just després d'un gest de l'usuari).
  Future<void> _selectReminder(int? minutes) async {
    setState(() {
      _reminderMinutes = minutes;
      _reminderNote = null;
    });
    if (minutes == null) return;

    final enabled =
        (widget.notificationsEnabled ??
        () => RouteRemindersService.instance.notificationsEnabled)();
    if (!enabled) {
      setState(
        () => _reminderNote = tr(
          'Tens les notificacions desactivades a Preferències. Activa-les '
          'per rebre l’avís.',
        ),
      );
      return;
    }

    final granted =
        await (widget.requestNotificationPermission ??
            RouteRemindersService.instance.requestPermission)();
    if (!granted && mounted && _reminderMinutes == minutes) {
      setState(
        () => _reminderNote = tr(
          'Permet les notificacions al navegador o al dispositiu per rebre '
          'l’avís.',
        ),
      );
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(
        SaveRouteRequest(
          name: _nameController.text.trim(),
          weekdays: Set.of(_weekdays),
          targetTime: SaveRouteSheet.formatTime(_time),
          timePreference: _preference,
          reminderMinutes: _reminderMinutes,
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } on FavouriteRoutesException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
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
              tr('Desa la ruta'),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimaryOf(context),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              enabled: !_saving,
              maxLength: SaveRouteSheet.maxNameLength,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: tr('Nom'),
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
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
                    onSelected: _saving
                        ? null
                        : (selected) => setState(() {
                            if (selected) {
                              _weekdays.add(day);
                            } else {
                              _weekdays.remove(day);
                            }
                          }),
                  ),
              ],
            ),
            if (_weekdays.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  tr('Tria almenys un dia.'),
                  style: TextStyle(
                    color: AppTheme.errorOf(context, Colors.red),
                    fontSize: 12,
                  ),
                ),
              ),
            const SizedBox(height: 16),
            SegmentedButton<TimePreference>(
              showSelectedIcon: false,
              segments: [
                for (final preference in TimePreference.values)
                  ButtonSegment(
                    value: preference,
                    label: Text(preference.label),
                  ),
              ],
              selected: {_preference},
              onSelectionChanged: _saving
                  ? null
                  : (selection) =>
                        setState(() => _preference = selection.first),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _saving ? null : _pickTime,
              icon: const Icon(Icons.schedule_rounded),
              label: Text(SaveRouteSheet.formatTime(_time)),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int?>(
              key: const Key('reminder-dropdown'),
              initialValue: _reminderMinutes,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: tr('Avisa’m abans de sortir'),
                prefixIcon: const Icon(Icons.notifications_active_outlined),
                border: const OutlineInputBorder(),
              ),
              items: [
                DropdownMenuItem<int?>(child: Text(tr('Sense avís'))),
                for (final minutes in routeReminderOptions)
                  DropdownMenuItem<int?>(
                    value: minutes,
                    child: Text(tr('{0} minuts abans', [minutes])),
                  ),
              ],
              onChanged: _saving ? null : _selectReminder,
            ),
            if (_reminderNote != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _reminderNote!,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondaryOf(context),
                  ),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: AppTheme.errorOf(context, Colors.red)),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _canSave ? _save : null,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(tr('Desa')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
