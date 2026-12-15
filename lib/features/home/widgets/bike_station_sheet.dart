import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/bike_station_model.dart';
import 'package:app_mobilicat/features/home/services/bike_stations_api_service.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/material.dart';

/// Color de les estacions de bici compartida, el mateix que els trams de
/// bici compartida de les rutes (US #21).
const Color bikeStationColor = LegMode.bikeShareColor;

/// Gris de les estacions on ara no es pot agafar cap bici.
const Color bikeStationUnavailableColor = Color(0xFF8E95A5);

/// Marcador d'una estació al mapa, amb les bicis disponibles al costat.
/// Gris si ara no s'hi pot agafar cap bici.
class BikeStationMarker extends StatelessWidget {
  const BikeStationMarker({required this.station, super.key});

  final BikeStation station;

  /// Mida del marcador; la xifra sobresurt per dalt a la dreta.
  static const double size = 44;

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final usable = !station.hasLiveStatus || station.canRent;
    final color = usable ? bikeStationColor : bikeStationUnavailableColor;

    return Semantics(
      button: true,
      label: station.hasLiveStatus
          ? tr('{0}: {1} bicis, {2} llocs lliures', [
              station.name,
              station.bikesAvailable,
              station.docksAvailable,
            ])
          : station.name,
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              margin: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: dark ? Colors.black54 : Colors.white,
                  width: 2.5,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: const Center(
                child: Icon(
                  Icons.pedal_bike_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ),
          if (station.hasLiveStatus)
            Positioned(
              right: -4,
              top: -2,
              child: Container(
                constraints: const BoxConstraints(minWidth: 20),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: color, width: 1.5),
                ),
                child: Text(
                  '${station.bikesAvailable}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Obre la fitxa d'una estació. Es torna a demanar l'estació perquè les
/// xifres siguin les d'ara mateix.
Future<void> showBikeStationSheet(
  BuildContext context,
  BikeStation station, {
  BikeStationsApiService? service,
  ValueChanged<BikeStation>? onUpdated,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: AppTheme.surfaceOf(context),
    builder: (_) => BikeStationSheet(
      station: station,
      service: service,
      onUpdated: onUpdated,
    ),
  );
}

/// Fitxa d'una estació: bicis disponibles, llocs lliures i estat.
class BikeStationSheet extends StatefulWidget {
  const BikeStationSheet({
    required this.station,
    super.key,
    this.service,
    this.onUpdated,
  });

  final BikeStation station;

  /// S'avisa amb cada estació actualitzada, perquè el mapa tingui les
  /// mateixes xifres que la fitxa.
  final ValueChanged<BikeStation>? onUpdated;

  /// Cada quant es torna a demanar l'estat mentre la fitxa és oberta.
  static const Duration refreshInterval = Duration(seconds: 30);

  /// Per actualitzar l'estat en obrir-la; per defecte, un de nou.
  final BikeStationsApiService? service;

  static const Key bikesKey = Key('bike-station-bikes');
  static const Key docksKey = Key('bike-station-docks');
  static const Key disabledKey = Key('bike-station-disabled');
  static const Key disabledDocksKey = Key('bike-station-disabled-docks');

  @override
  State<BikeStationSheet> createState() => _BikeStationSheetState();
}

class _BikeStationSheetState extends State<BikeStationSheet> {
  late BikeStation _station = widget.station;
  BikeStationsApiService? _ownService;
  Timer? _timer;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    _timer = Timer.periodic(
      BikeStationSheet.refreshInterval,
      (_) => unawaited(_refresh()),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ownService?.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final station = widget.station;
    if (station.agencyId.isEmpty || station.stationId.isEmpty || _refreshing) {
      return;
    }
    _refreshing = true;
    final service =
        widget.service ?? (_ownService ??= BikeStationsApiService());
    try {
      final fresh = await service.fetchStationDetails(
        station.agencyId,
        station.stationId,
      );
      if (!mounted) return;
      setState(() => _station = fresh);
      widget.onUpdated?.call(fresh);
    } on Object catch (error) {
      // Es queda amb les xifres que ja tenia el mapa.
      debugPrint('No s’ha pogut actualitzar l’estació: $error');
    } finally {
      _refreshing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final station = _station;
    final live = station.hasLiveStatus;
    final secondary = AppTheme.textSecondaryOf(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.pedal_bike_rounded,
                  color: AppTheme.readableOf(context, bikeStationColor),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    station.name,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimaryOf(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              [
                station.statusLabel,
                if (station.capacity > 0)
                  tr('{0} ancoratges', [station.capacity]),
              ].join(' · '),
              style: TextStyle(fontSize: 13, color: secondary),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _Counter(
                    key: BikeStationSheet.bikesKey,
                    icon: Icons.pedal_bike_rounded,
                    label: tr('Bicis disponibles'),
                    value: live ? station.bikesAvailable : null,
                    ok: station.canRent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Counter(
                    key: BikeStationSheet.docksKey,
                    icon: Icons.local_parking_rounded,
                    label: tr('Llocs lliures'),
                    value: live ? station.docksAvailable : null,
                    ok: station.canReturn,
                  ),
                ),
              ],
            ),
            if (live && _brokenValue(station) != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: _Counter(
                  key: BikeStationSheet.disabledKey,
                  icon: Icons.build_rounded,
                  label: station.bikesDisabled != null
                      ? tr('Bicis espatllades')
                      : tr('Espatllades o fora de servei'),
                  value: _brokenValue(station),
                  ok: false,
                ),
              ),
              if (_disabledDocksText(station) case final text?) ...[
                const SizedBox(height: 6),
                Text(
                  text,
                  key: BikeStationSheet.disabledDocksKey,
                  style: TextStyle(fontSize: 13, color: secondary),
                ),
              ],
            ],
            if (live && !station.canRent) ...[
              const SizedBox(height: 10),
              _Warning(tr('Ara no s’hi pot agafar cap bici.')),
            ],
            if (live && !station.canReturn) ...[
              const SizedBox(height: 6),
              _Warning(tr('Ara no s’hi pot deixar cap bici.')),
            ],
            if (!live) ...[
              const SizedBox(height: 10),
              Text(
                tr(
                  'L’operador no informa de la disponibilitat d’aquesta '
                  'estació ara mateix.',
                ),
                style: TextStyle(fontSize: 13, color: secondary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Xifra del tercer comptador: les bicis espatllades si l'operador les diu;
/// si no, el que falta per arribar a la capacitat.
int? _brokenValue(BikeStation station) =>
    station.bikesDisabled ?? station.unaccounted;

/// Línia dels ancoratges que no van amb les bicis espatllades, només si hi
/// són (quan les bicis espatllades són conegudes).
String? _disabledDocksText(BikeStation station) {
  final bikes = station.bikesDisabled;
  if (bikes == null) return null;
  final docks = station.docksDisabled;
  if (docks != null) {
    return docks > 0 ? tr('Ancoratges fora de servei: {0}', [docks]) : null;
  }
  final rest = (station.unaccounted ?? 0) - bikes;
  return rest > 0 ? tr('Altres places no disponibles: {0}', [rest]) : null;
}

class _Counter extends StatelessWidget {
  const _Counter({
    required this.icon,
    required this.label,
    required this.value,
    required this.ok,
    super.key,
  });

  final IconData icon;
  final String label;

  /// Null si no se sap.
  final int? value;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final color = value == null
        ? AppTheme.textMutedOf(context)
        : ok
        ? bikeStationColor
        : bikeStationUnavailableColor;
    // Fons i vora amb el color de l'estat; el text, llegible en mode fosc.
    final text = AppTheme.readableOf(context, color);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: text),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value?.toString() ?? '—',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: text,
                  ),
                ),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondaryOf(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Warning extends StatelessWidget {
  const _Warning(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          Icons.info_outline_rounded,
          size: 16,
          color: AppTheme.textSecondaryOf(context),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondaryOf(context),
            ),
          ),
        ),
      ],
    );
  }
}
