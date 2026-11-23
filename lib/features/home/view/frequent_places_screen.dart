import 'dart:async';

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
  final VoidCallback? onPickLocation;

  @override
  State<FrequentPlacesScreen> createState() => _FrequentPlacesScreenState();
}

class _FrequentPlacesScreenState extends State<FrequentPlacesScreen> {
  final FrequentPlacesService _service = FrequentPlacesService.instance;
  List<FrequentPlace> _places = <FrequentPlace>[];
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

    final List<FrequentPlace> places = await _service.getPlaces();
    if (!mounted) return;

    setState(() {
      _places = places;
      _isLoading = false;
    });
  }

  Future<void> _openPlaceEditor({FrequentPlace? existing}) async {
    FrequentPlaceType selectedType = existing?.type ?? FrequentPlaceType.custom;
    LatLng? selectedLocation = existing?.location ?? widget.initialLocation;
    String? selectedAddress = existing?.address;

    final TextEditingController labelController = TextEditingController(
      text: existing?.label ?? '',
    );
    final TextEditingController addressController = TextEditingController(
      text: existing?.address ?? '',
    );

    final IcgcGeocoderService geocoder = IcgcGeocoderService();

    bool searching = false;
    bool dialogIsOpen = true;
    List<PlannerPlace> matches = <PlannerPlace>[];
    String? searchError;
    StateSetter? updateDialog;

    Future<void> searchAddress() async {
      final String query = addressController.text.trim();
      if (query.isEmpty) {
        updateDialog?.call(() {
          searchError = 'Escriu una adreça per cercar-la.';
        });
        return;
      }

      updateDialog?.call(() {
        searching = true;
        searchError = null;
        matches = <PlannerPlace>[];
      });

      try {
        final List<PlannerPlace> found = await geocoder.autocomplete(query);
        if (!mounted || !dialogIsOpen) return;

        updateDialog?.call(() {
          matches = found;
          searching = false;
          if (found.isEmpty) {
            searchError = 'No s’ha trobat cap resultat. Prova amb més detalls.';
          }
        });
      } on Object catch (error) {
        if (!mounted || !dialogIsOpen) return;
        updateDialog?.call(() {
          searching = false;
          searchError = 'No s’ha pogut cercar l’adreça: $error';
        });
      }
    }

    FrequentPlace? result;

    try {
      result = await showDialog<FrequentPlace>(
        context: context,
        builder: (BuildContext dialogContext) => StatefulBuilder(
          builder: (BuildContext dialogContext, StateSetter setDialogState) {
            updateDialog = setDialogState;

            final String? latitude = selectedLocation?.latitude.toStringAsFixed(
              5,
            );
            final String? longitude = selectedLocation?.longitude
                .toStringAsFixed(5);

            return AlertDialog(
              title: Text(existing == null ? 'Afegir lloc' : 'Editar lloc'),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      DropdownButtonFormField<FrequentPlaceType>(
                        initialValue: selectedType,
                        decoration: const InputDecoration(
                          labelText: 'Tipus de lloc',
                        ),
                        items: FrequentPlaceType.values
                            .map(
                              (FrequentPlaceType type) =>
                                  DropdownMenuItem<FrequentPlaceType>(
                                    value: type,
                                    child: Row(
                                      children: <Widget>[
                                        Icon(type.icon, size: 18),
                                        const SizedBox(width: 8),
                                        Text(type.labelCa),
                                      ],
                                    ),
                                  ),
                            )
                            .toList(),
                        onChanged: (FrequentPlaceType? value) {
                          if (value == null) return;
                          setDialogState(() {
                            selectedType = value;
                            if (labelController.text.trim().isEmpty &&
                                value != FrequentPlaceType.custom) {
                              labelController.text = value.labelCa;
                            }
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: labelController,
                        decoration: const InputDecoration(
                          labelText: 'Nom (ex. Casa, Feina)',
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
                            matches = <PlannerPlace>[];
                            searchError = null;
                          });
                        },
                        decoration: const InputDecoration(
                          labelText: 'Adreça o lloc',
                          hintText: 'Carrer, número, municipi',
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
                          label: const Text('Cercar adreça'),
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
                      if (matches.isNotEmpty) ...<Widget>[
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Tria el resultat correcte:',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(height: 6),
                        ...matches.map(
                          (PlannerPlace match) => ListTile(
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
                                matches = <PlannerPlace>[];
                                searchError = null;
                              });
                            },
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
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
                                  ? 'Encara no has seleccionat cap punt'
                                  : 'Punt seleccionat: $latitude, $longitude',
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
                            label: const Text('Escollir el punt al mapa'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel·lar'),
                ),
                FilledButton(
                  onPressed: selectedLocation == null
                      ? null
                      : () {
                          final String label =
                              labelController.text.trim().isEmpty
                              ? selectedType.labelCa
                              : labelController.text.trim();
                          final String address =
                              (selectedAddress ?? addressController.text)
                                  .trim();
                          final int placeId =
                              DateTime.now().microsecondsSinceEpoch;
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
                  child: const Text('Desar'),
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
      if (existing == null) {
        await _service.createPlace(result);
      } else {
        await _service.updatePlace(result);
      }
      await _loadPlaces();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Llocs freqüents'),
        actions: <Widget>[
          if (widget.onPickLocation != null)
            IconButton(
              tooltip: 'Escollir punt al mapa',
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
          ? const Center(child: Text('Encara no tens cap lloc freqüent desat.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _places.length,
              itemBuilder: (BuildContext context, int index) {
                final FrequentPlace place = _places[index];

                return Card(
                  color: dark ? const Color(0xFF1E1E1E) : AppTheme.surface,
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
                      children: <Widget>[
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
