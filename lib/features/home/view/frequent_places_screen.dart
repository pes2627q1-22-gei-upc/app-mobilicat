import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/services/fallback_geocoder_service.dart';
import 'package:app_mobilicat/features/home/services/frequent_places_service.dart';
import 'package:app_mobilicat/features/home/services/geocoder_service.dart';
import 'package:app_mobilicat/features/home/widgets/place_search_details.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

class FrequentPlacesScreen extends StatefulWidget {
  const FrequentPlacesScreen({
    super.key,
    this.onPlaceSelected,
    this.initialLocation,
    this.mapCenter,
    this.onPickLocation,
    this.pendingDraft,
    this.geocoder,
  });

  final ValueChanged<FrequentPlace>? onPlaceSelected;

  /// Punt per defecte d'un lloc nou (la ubicació de l'usuari).
  final LatLng? initialLocation;

  /// Centre del mapa: sense la ubicació de l'usuari, la cerca posa primer
  /// els llocs propers a aquest punt.
  final LatLng? mapCenter;

  /// Demana al mapa principal que permeti marcar un punt. Rep el formulari
  /// tal com està, perquè es pugui reobrir igual en tornar del mapa.
  final ValueChanged<FrequentPlaceDraft>? onPickLocation;

  /// Formulari que cal reobrir en tornar del mapa (amb el punt triat).
  final FrequentPlaceDraft? pendingDraft;

  /// Cerca d'adreces. Es pot substituir als tests.
  final GeocoderService? geocoder;

  @override
  State<FrequentPlacesScreen> createState() => _FrequentPlacesScreenState();
}

class _FrequentPlacesScreenState extends State<FrequentPlacesScreen> {
  final FrequentPlacesService _service = FrequentPlacesService.instance;
  List<FrequentPlace> _places = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPlaces());

    final draft = widget.pendingDraft;
    if (draft != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openPlaceEditor(draft: draft));
      });
    }
  }

  Future<void> _loadPlaces() async {
    if (mounted) {
      setState(() => _isLoading = true);
    }

    final places = await _service.getPlaces();

    if (!mounted) return;

    setState(() {
      _places = places;
      _isLoading = false;
    });
  }

  /// Obre el formulari d'un lloc. Amb [draft], el reprèn tal com estava
  /// abans d'anar a triar el punt al mapa.
  Future<void> _openPlaceEditor({
    FrequentPlace? existing,
    FrequentPlaceDraft? draft,
  }) async {
    final place = existing ?? draft?.existing;
    final result = await showDialog<FrequentPlace>(
      context: context,
      builder: (_) => _PlaceEditorDialog(
        existing: place,
        initialType: draft?.type ?? place?.type ?? FrequentPlaceType.custom,
        initialLabel: draft?.label ?? place?.label ?? '',
        initialAddress: draft != null ? draft.address : place?.address,
        initialLocation: draft != null
            ? draft.location
            : place?.location ?? widget.initialLocation,
        onPickLocation: widget.onPickLocation,
        userLocation: widget.initialLocation,
        mapCenter: widget.mapCenter,
        geocoder: widget.geocoder,
      ),
    );

    if (result != null) {
      await _service.savePlace(result);
      await _loadPlaces();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Llocs freqüents')),
        actions: [
          if (widget.onPickLocation != null)
            IconButton(
              tooltip: tr('Escollir punt al mapa'),
              icon: const Icon(Icons.add_location_alt_outlined),
              onPressed: () =>
                  widget.onPickLocation!.call(const FrequentPlaceDraft()),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: dark ? Colors.white : AppTheme.primaryDark,
        foregroundColor: dark ? AppTheme.primaryDark : Colors.white,
        onPressed: () => unawaited(_openPlaceEditor()),
        child: const Icon(Icons.add_rounded),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _places.isEmpty
          ? Center(child: Text(tr('Encara no tens cap lloc freqüent desat.')))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _places.length,
              itemBuilder: (context, index) {
                final place = _places[index];

                return Card(
                  color: dark
                      ? const Color(0xFF1E1E1E)
                      : AppTheme.surfaceOf(context),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: Icon(
                      place.type.icon,
                      color: dark ? Colors.white70 : AppTheme.primaryDark,
                    ),
                    title: Text(
                      place.label,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      place.address ??
                          '${place.location.latitude.toStringAsFixed(5)}, '
                              '${place.location.longitude.toStringAsFixed(5)}',
                    ),
                    onTap: widget.onPlaceSelected != null
                        ? () {
                            widget.onPlaceSelected!(place);
                            Navigator.pop(context);
                          }
                        : () => unawaited(_openPlaceEditor(existing: place)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () =>
                              unawaited(_openPlaceEditor(existing: place)),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () async {
                            await _service.deletePlace(place.id);
                            await _loadPlaces();
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

/// Formulari per afegir o editar un lloc. És un widget propi perquè els
/// controladors de text visquin fins que el diàleg acaba de tancar-se.
class _PlaceEditorDialog extends StatefulWidget {
  const _PlaceEditorDialog({
    required this.existing,
    required this.initialType,
    required this.initialLabel,
    required this.initialAddress,
    required this.initialLocation,
    required this.onPickLocation,
    required this.userLocation,
    required this.mapCenter,
    required this.geocoder,
  });

  final FrequentPlace? existing;
  final FrequentPlaceType initialType;
  final String initialLabel;
  final String? initialAddress;
  final LatLng? initialLocation;
  final ValueChanged<FrequentPlaceDraft>? onPickLocation;
  final LatLng? userLocation;
  final LatLng? mapCenter;
  final GeocoderService? geocoder;

  @override
  State<_PlaceEditorDialog> createState() => _PlaceEditorDialogState();
}

class _PlaceEditorDialogState extends State<_PlaceEditorDialog> {
  late final GeocoderService _geocoder =
      widget.geocoder ?? FallbackGeocoderService();
  late final _labelController = TextEditingController(
    text: widget.initialLabel,
  );
  late final _addressController = TextEditingController(
    text: widget.initialAddress ?? '',
  );

  late FrequentPlaceType _type = widget.initialType;
  late LatLng? _location = widget.initialLocation;
  late String? _address = widget.initialAddress;

  bool _searching = false;
  List<PlannerPlace> _matches = [];
  String? _attribution;
  String? _searchError;

  // Cada cerca té una versió: la resposta d'un text anterior s'ignora.
  int _searchVersion = 0;

  @override
  void dispose() {
    if (widget.geocoder == null) _geocoder.dispose();
    _labelController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _searchAddress() async {
    final query = _addressController.text.trim();

    if (query.isEmpty) {
      setState(() => _searchError = tr('Escriu una adreça per cercar-la.'));
      return;
    }

    final version = ++_searchVersion;
    setState(() {
      _searching = true;
      _searchError = null;
      _matches = [];
    });

    try {
      final found = await _geocoder.autocomplete(
        query,
        near: widget.userLocation ?? widget.mapCenter,
      );
      if (!mounted || version != _searchVersion) return;

      setState(() {
        _matches = found.places;
        _attribution = found.attribution;
        _searching = false;
        if (found.places.isEmpty) {
          _searchError = tr(
            'No s’ha trobat cap resultat. Prova amb més detalls.',
          );
        }
      });
    } on Object catch (error) {
      if (!mounted || version != _searchVersion) return;

      setState(() {
        _searching = false;
        _searchError = tr('No s’ha pogut cercar l’adreça: {0}', [error]);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final latitude = _location?.latitude.toStringAsFixed(5);
    final longitude = _location?.longitude.toStringAsFixed(5);

    return AlertDialog(
      title: Text(
        widget.existing == null ? tr('Afegir lloc') : tr('Editar lloc'),
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<FrequentPlaceType>(
                initialValue: _type,
                decoration: InputDecoration(labelText: tr('Tipus de lloc')),
                items: FrequentPlaceType.values.map((type) {
                  return DropdownMenuItem(
                    value: type,
                    child: Row(
                      children: [
                        Icon(type.icon, size: 18),
                        const SizedBox(width: 8),
                        Text(type.label),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value == null) return;

                  setState(() {
                    _type = value;

                    if (_labelController.text.trim().isEmpty &&
                        value != FrequentPlaceType.custom) {
                      _labelController.text = value.label;
                    }
                  });
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _labelController,
                decoration: InputDecoration(
                  labelText: tr('Nom (ex. Casa, Feina)'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _addressController,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => unawaited(_searchAddress()),
                onChanged: (_) {
                  ++_searchVersion;
                  setState(() {
                    _searching = false;
                    _location = null;
                    _address = null;
                    _matches = [];
                    _searchError = null;
                  });
                },
                decoration: InputDecoration(
                  labelText: tr('Adreça o lloc'),
                  hintText: tr('Carrer, número, municipi'),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _searching
                      ? null
                      : () => unawaited(_searchAddress()),
                  icon: const Icon(Icons.search),
                  label: Text(tr('Cercar adreça')),
                ),
              ),
              if (_searching)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: CircularProgressIndicator(),
                ),
              if (_searchError != null)
                Text(
                  _searchError!,
                  style: TextStyle(
                    color: AppTheme.errorOf(context, Colors.red),
                  ),
                ),
              if (_matches.isNotEmpty) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    tr('Tria el resultat correcte:'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 6),
                ..._matches.map((match) {
                  final detail = placeSearchDetail(
                    match,
                    distanceFromUser: widget.userLocation != null,
                  );
                  return ListTile(
                    dense: true,
                    leading: const Icon(Icons.location_on_outlined),
                    title: Text(match.label),
                    subtitle: detail == null ? null : Text(detail),
                    selected: _location == match.point,
                    onTap: () {
                      setState(() {
                        _location = match.point;
                        _address = match.label;
                        _addressController.text = match.label;
                        _matches = [];
                        _searchError = null;
                      });
                    },
                  );
                }),
                if (_attribution case final attribution?)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: PlaceSearchAttribution(attribution),
                  ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.place,
                    size: 18,
                    color: _location == null ? Colors.orange : Colors.green,
                  ),

                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _location == null
                          ? tr('Encara no has seleccionat cap punt')
                          : tr('Punt seleccionat: {0}, {1}', [
                              latitude,
                              longitude,
                            ]),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
              if (widget.onPickLocation != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () {
                      final current = FrequentPlaceDraft(
                        existing: widget.existing,
                        type: _type,
                        label: _labelController.text,
                        address: _address,
                        location: _location,
                      );
                      Navigator.pop(context);
                      widget.onPickLocation!.call(current);
                    },
                    icon: const Icon(Icons.map_outlined),
                    label: Text(tr('Escollir el punt al mapa')),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel·lar')),
        ),
        FilledButton(
          onPressed: _location == null
              ? null
              : () {
                  final label = _labelController.text.trim().isEmpty
                      ? _type.label
                      : _labelController.text.trim();

                  final address = (_address ?? _addressController.text).trim();
                  final placeId = DateTime.now().microsecondsSinceEpoch;
                  Navigator.pop(
                    context,
                    FrequentPlace(
                      id: widget.existing?.id ?? 'place_$placeId',
                      label: label,
                      type: _type,
                      location: _location!,
                      address: address.isEmpty ? null : address,
                    ),
                  );
                },
          child: Text(tr('Desar')),
        ),
      ],
    );
  }
}
