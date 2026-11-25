import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/services/frequent_places_service.dart';
import 'package:app_mobilicat/features/home/services/geocoder_service.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

class FrequentPlacesScreen extends StatefulWidget {
  const FrequentPlacesScreen({
    super.key,
    this.onPlaceSelected,
    this.initialLocation,
    this.onPickLocation,
  });

  final ValueChanged<FrequentPlace>? onPlaceSelected;
  final LatLng? initialLocation;

  /// Demana al mapa principal que permeti marcar un punt.
  final VoidCallback? onPickLocation;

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

  Future<void> _openPlaceEditor({FrequentPlace? existing}) async {
    var selectedType = existing?.type ?? FrequentPlaceType.custom;
    var selectedLocation = existing?.location ?? widget.initialLocation;
    var selectedAddress = existing?.address;

    final labelController = TextEditingController(text: existing?.label ?? '');

    final addressController = TextEditingController(
      text: existing?.address ?? '',
    );

    final geocoder = IcgcGeocoderService();

    var searching = false;
    var dialogIsOpen = true;
    var matches = <PlannerPlace>[];
    String? searchError;
    StateSetter? updateDialog;

    // La función debe declararse antes de construir el diálogo.
    Future<void> searchAddress() async {
      final query = addressController.text.trim();

      if (query.isEmpty) {
        updateDialog?.call(() {
          searchError = tr('Escriu una adreça per cercar-la.');
        });
        return;
      }

      updateDialog?.call(() {
        searching = true;
        searchError = null;
        matches = [];
      });

      try {
        final found = await geocoder.autocomplete(query);

        if (!mounted || !dialogIsOpen) return;

        updateDialog?.call(() {
          matches = found;
          searching = false;

          if (found.isEmpty) {
            searchError = tr(
              'No s’ha trobat cap resultat. Prova amb més detalls.',
            );
          }
        });
      } on Object catch (error) {
        if (!mounted || !dialogIsOpen) return;

        updateDialog?.call(() {
          searching = false;
          searchError = tr('No s’ha pogut cercar l’adreça: {0}', [error]);
        });
      }
    }

    FrequentPlace? result;

    try {
      result = await showDialog<FrequentPlace>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            updateDialog = setDialogState;

            final latitude = selectedLocation?.latitude.toStringAsFixed(5);
            final longitude = selectedLocation?.longitude.toStringAsFixed(5);

            return AlertDialog(
              title: Text(
                existing == null ? tr('Afegir lloc') : tr('Editar lloc'),
              ),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<FrequentPlaceType>(
                        initialValue: selectedType,
                        decoration: InputDecoration(
                          labelText: tr('Tipus de lloc'),
                        ),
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

                          setDialogState(() {
                            selectedType = value;

                            if (labelController.text.trim().isEmpty &&
                                value != FrequentPlaceType.custom) {
                              labelController.text = value.label;
                            }
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: labelController,
                        decoration: InputDecoration(
                          labelText: tr('Nom (ex. Casa, Feina)'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: addressController,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => unawaited(searchAddress()),
                        onChanged: (_) {
                          setDialogState(() {
                            selectedLocation = null;
                            selectedAddress = null;
                            matches = [];
                            searchError = null;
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
                          onPressed: searching
                              ? null
                              : () => unawaited(searchAddress()),
                          icon: const Icon(Icons.search),
                          label: Text(tr('Cercar adreça')),
                        ),
                      ),
                      if (searching)
                        const Padding(
                          padding: EdgeInsets.all(8),
                          child: CircularProgressIndicator(),
                        ),
                      if (searchError != null)
                        Text(
                          searchError!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      if (matches.isNotEmpty) ...[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            tr('Tria el resultat correcte:'),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(height: 6),
                        ...matches.map((match) {
                          return ListTile(
                            dense: true,
                            leading: const Icon(Icons.location_on_outlined),
                            title: Text(match.label),
                            subtitle: match.description == null
                                ? null
                                : Text(match.description!),
                            selected: selectedLocation == match.point,
                            onTap: () {
                              setDialogState(() {
                                selectedLocation = match.point;
                                selectedAddress = match.label;
                                addressController.text = match.label;
                                matches = [];
                                searchError = null;
                              });
                            },
                          );
                        }),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.place,
                            size: 18,
                            color: selectedLocation == null
                                ? Colors.orange
                                : Colors.green,
                          ),

                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              selectedLocation == null
                                  ? tr('Encara no has seleccionat cap punt')
                                  : tr('Punt seleccionat: {0}, {1}', [
                                      latitude,
                                      longitude,
                                    ]),
                              style: Theme.of(dialogContext)
                                  .textTheme
                                  .bodySmall,
                            ),
                          ),
                        ],
                      ),
                      if (widget.onPickLocation != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () {
                              Navigator.pop(dialogContext);
                              widget.onPickLocation!.call();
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
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(tr('Cancel·lar')),
                ),
                FilledButton(
                  onPressed: selectedLocation == null
                      ? null
                      : () {
                          final label = labelController.text.trim().isEmpty
                              ? selectedType.label
                              : labelController.text.trim();

                          final address =
                              (selectedAddress ?? addressController.text)
                                  .trim();
                          final placeId = DateTime.now().microsecondsSinceEpoch;
                          Navigator.pop(
                            dialogContext,
                            FrequentPlace(
                              id: existing?.id ?? 'place_$placeId',
                              label: label,
                              type: selectedType,
                              location: selectedLocation!,
                              address: address.isEmpty ? null : address,
                            ),
                          );
                        },
                  child: Text(tr('Desar')),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      dialogIsOpen = false;
      geocoder.dispose();
      labelController.dispose();
      addressController.dispose();
    }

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
              onPressed: widget.onPickLocation,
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
