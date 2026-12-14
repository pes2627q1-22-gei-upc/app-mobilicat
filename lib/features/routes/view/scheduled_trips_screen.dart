import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:flutter/material.dart';

/// Noms dels mesos en català (la clau de `tr`).
const List<String> _monthNamesCa = [
  'Gener',
  'Febrer',
  'Març',
  'Abril',
  'Maig',
  'Juny',
  'Juliol',
  'Agost',
  'Setembre',
  'Octubre',
  'Novembre',
  'Desembre',
];

/// «Desembre 2026», traduït.
String monthTitle(DateTime month) =>
    '${tr(_monthNamesCa[month.month - 1])} ${month.year}';

/// Calendari de trajectes programats (US #269, #270): un mes amb un punt als
/// dies que tenen trajectes i, a sota, els del dia triat.
///
/// És només la vista: rep els trajectes i avisa amb callbacks. No parla amb
/// cap servei ni navega.
class ScheduledTripsScreen extends StatefulWidget {
  const ScheduledTripsScreen({
    required this.trips,
    required this.today,
    required this.onAdd,
    required this.onTapTrip,
    this.onToggleGoogleSync,
    this.showGoogleSync = true,
    this.googleSyncEnabled = false,
    this.googleAccount,
    super.key,
  });

  final List<ScheduledTrip> trips;

  /// Avui; es rep de fora perquè la pantalla no depengui del rellotge.
  final DateTime today;

  /// L'usuari vol programar un trajecte nou (botó o dia buit).
  final ValueChanged<DateTime> onAdd;
  final ValueChanged<ScheduledTrip> onTapTrip;

  /// Si es mostra la fila de Google Calendar; s'amaga si el backend no el té
  /// configurat.
  final bool showGoogleSync;

  /// L'usuari activa o desactiva la sincronització amb Google Calendar. Si
  /// és null, no es pot tocar.
  final ValueChanged<bool>? onToggleGoogleSync;
  final bool googleSyncEnabled;

  /// Compte de Google connectat (correu); null si no n'hi ha cap.
  final String? googleAccount;

  @override
  State<ScheduledTripsScreen> createState() => _ScheduledTripsScreenState();
}

class _ScheduledTripsScreenState extends State<ScheduledTripsScreen> {
  late DateTime _selected = ScheduledTrip.dateOnly(widget.today);
  late DateTime _month = DateTime(_selected.year, _selected.month);

  void _moveMonth(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  List<ScheduledTrip> _tripsOn(DateTime day) =>
      widget.trips.where((trip) => trip.occursOn(day)).toList()..sort((a, b) {
        final byTime = a.minuteOfDay.compareTo(b.minuteOfDay);
        return byTime != 0 ? byTime : a.name.compareTo(b.name);
      });

  @override
  Widget build(BuildContext context) {
    final today = ScheduledTrip.dateOnly(widget.today);
    final dayTrips = _tripsOn(_selected);
    return Scaffold(
      backgroundColor: AppTheme.screenOf(context),
      appBar: AppBar(
        title: Text(
          tr('Trajectes programats'),
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: AppTheme.primaryOf(context),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => widget.onAdd(_selected),
        backgroundColor: AppTheme.navBarAmber,
        foregroundColor: AppTheme.navBarContent,
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('Programa un trajecte')),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.showGoogleSync) ...[
              GoogleSyncTile(
                enabled: widget.googleSyncEnabled,
                account: widget.googleAccount,
                onChanged: widget.onToggleGoogleSync,
              ),
              const SizedBox(height: 12),
            ],
            _MonthHeader(
              month: _month,
              onPrevious: () => _moveMonth(-1),
              onNext: () => _moveMonth(1),
            ),
            const SizedBox(height: 4),
            const _WeekdayHeader(),
            _MonthGrid(
              month: _month,
              today: today,
              selected: _selected,
              hasTrips: (day) => widget.trips.any((t) => t.occursOn(day)),
              onSelect: (day) => setState(() {
                _selected = day;
                _month = DateTime(day.year, day.month);
              }),
            ),
            const SizedBox(height: 16),
            Text(
              _selected == today
                  ? tr('Trajectes d’avui')
                  : tr('Trajectes del {0}', [
                      ScheduledTrip.formatDisplayDate(_selected),
                    ]),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimaryOf(context),
              ),
            ),
            const SizedBox(height: 8),
            if (dayTrips.isEmpty)
              _EmptyDay(onAdd: () => widget.onAdd(_selected))
            else
              for (final trip in dayTrips)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ScheduledTripTile(
                    trip: trip,
                    onTap: () => widget.onTapTrip(trip),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// Fila «Sincronitza amb Google Calendar» amb l'estat del compte.
class GoogleSyncTile extends StatelessWidget {
  const GoogleSyncTile({
    required this.enabled,
    required this.account,
    required this.onChanged,
    super.key,
  });

  final bool enabled;
  final String? account;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.backgroundOf(context),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppTheme.borderOf(context)),
      ),
      child: SwitchListTile(
        secondary: Icon(
          Icons.event_available_rounded,
          color: AppTheme.primaryOf(context),
        ),
        title: Text(
          tr('Sincronitza amb Google Calendar'),
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimaryOf(context),
          ),
        ),
        subtitle: Text(switch (account) {
          _ when !enabled => tr('No hi ha cap compte de Google connectat'),
          null => tr('Connectat'),
          final account => tr('Connectat com a {0}', [account]),
        }, style: TextStyle(color: AppTheme.textSecondaryOf(context))),
        value: enabled,
        onChanged: onChanged,
      ),
    );
  }
}

class _MonthHeader extends StatelessWidget {
  const _MonthHeader({
    required this.month,
    required this.onPrevious,
    required this.onNext,
  });

  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: tr('Mes anterior'),
          onPressed: onPrevious,
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: Text(
            monthTitle(month),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: AppTheme.textPrimaryOf(context),
            ),
          ),
        ),
        IconButton(
          tooltip: tr('Mes següent'),
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }
}

class _WeekdayHeader extends StatelessWidget {
  const _WeekdayHeader();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final day in Weekday.values)
          Expanded(
            child: Center(
              child: Text(
                day.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondaryOf(context),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.today,
    required this.selected,
    required this.hasTrips,
    required this.onSelect,
  });

  final DateTime month;
  final DateTime today;
  final DateTime selected;
  final bool Function(DateTime day) hasTrips;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    // La setmana comença en dilluns: `weekday` ja és 1 per al dilluns.
    final leading = DateTime(month.year, month.month).weekday - 1;
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 1.15,
      children: [
        for (var i = 0; i < leading; i++) const SizedBox.shrink(),
        for (var d = 1; d <= daysInMonth; d++)
          _DayCell(
            day: DateTime(month.year, month.month, d),
            isToday: DateTime(month.year, month.month, d) == today,
            isSelected: DateTime(month.year, month.month, d) == selected,
            hasTrips: hasTrips(DateTime(month.year, month.month, d)),
            onTap: onSelect,
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.isToday,
    required this.isSelected,
    required this.hasTrips,
    required this.onTap,
  });

  final DateTime day;
  final bool isToday;
  final bool isSelected;
  final bool hasTrips;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final navy = AppTheme.primaryOf(context);
    final onNavy = AppTheme.isDark(context)
        ? AppTheme.primaryDark
        : Colors.white;
    final textColor = isSelected ? onNavy : AppTheme.textPrimaryOf(context);
    return Semantics(
      button: true,
      selected: isSelected,
      label: [
        ScheduledTrip.formatDisplayDate(day),
        if (isToday) tr('Avui'),
        if (hasTrips) tr('Té trajectes'),
      ].join(', '),
      excludeSemantics: true,
      child: InkWell(
        key: Key('day-${ScheduledTrip.formatIsoDate(day)}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => onTap(day),
        child: Container(
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: isSelected ? navy : null,
            borderRadius: BorderRadius.circular(12),
            // Avui es distingeix pel contorn, també quan no és el triat.
            border: isToday
                ? Border.all(color: AppTheme.navBarAmber, width: 2)
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${day.day}',
                style: TextStyle(
                  fontWeight: isToday || isSelected
                      ? FontWeight.bold
                      : FontWeight.normal,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 3),
              SizedBox(
                height: 6,
                child: hasTrips
                    ? DecoratedBox(
                        key: Key('dot-${ScheduledTrip.formatIsoDate(day)}'),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected ? onNavy : AppTheme.navBarAmber,
                        ),
                        child: const SizedBox(width: 6, height: 6),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Un trajecte programat a la llista del dia.
class ScheduledTripTile extends StatelessWidget {
  const ScheduledTripTile({required this.trip, required this.onTap, super.key});

  final ScheduledTrip trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final secondary = AppTheme.textSecondaryOf(context);
    return Material(
      color: AppTheme.backgroundOf(context),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.borderOf(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      trip.scheduleLabel,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryOf(context),
                      ),
                    ),
                  ),
                  if (trip.syncToGoogle && !trip.isMissingInGoogle)
                    Tooltip(
                      message: tr('Sincronitzat amb Google Calendar'),
                      child: Icon(
                        Icons.event_available_rounded,
                        size: 18,
                        semanticLabel: tr('Sincronitzat amb Google Calendar'),
                        color: secondary,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                trip.name,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimaryOf(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${trip.origin.name} → ${trip.destination.name}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: secondary),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  _Meta(icon: Icons.repeat_rounded, text: trip.recurrenceLabel),
                  if (trip.alertMinutesBefore != null)
                    _Meta(
                      icon: Icons.notifications_active_outlined,
                      text: tr('Avís {0} min abans', [trip.alertMinutesBefore]),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.textSecondaryOf(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(fontSize: 12, color: color)),
      ],
    );
  }
}

class _EmptyDay extends StatelessWidget {
  const _EmptyDay({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      decoration: BoxDecoration(
        color: AppTheme.backgroundOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderOf(context)),
      ),
      child: Column(
        children: [
          Icon(
            Icons.calendar_month_outlined,
            size: 36,
            color: AppTheme.textMutedOf(context),
          ),
          const SizedBox(height: 8),
          Text(
            tr('Cap trajecte programat aquest dia'),
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.textSecondaryOf(context)),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded),
            label: Text(tr('Programa un trajecte')),
          ),
        ],
      ),
    );
  }
}
