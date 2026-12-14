import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/widgets/place_search_details.dart';
import 'package:flutter/material.dart';

/// Capçalera del planificador amb els camps d'origen i destí, com a
/// Google Maps: fletxa enrere, dos camps i botó d'intercanviar.
class RoutePlannerPanel extends StatefulWidget {
  const RoutePlannerPanel({
    required this.origin,
    required this.destination,
    required this.editingField,
    required this.onBack,
    required this.onSwap,
    required this.onStartEditing,
    required this.onQueryChanged,
    super.key,
    this.onSubmitted,
    this.onOpenPreferences,
    this.activePreferences = 0,
  });

  final PlannerPlace? origin;
  final PlannerPlace? destination;
  final PlannerField? editingField;
  final VoidCallback onBack;
  final VoidCallback onSwap;
  final ValueChanged<PlannerField> onStartEditing;
  final ValueChanged<String> onQueryChanged;

  /// L'usuari prem "cerca" al teclat (tria el primer suggeriment).
  final VoidCallback? onSubmitted;

  /// Obre les preferències de ruta (US #24). Sense, no es mostra el botó.
  final VoidCallback? onOpenPreferences;

  /// Preferències diferents de les per defecte; es mostren al botó.
  final int activePreferences;

  static const Key originFieldKey = Key('planner_origin_field');
  static const Key destinationFieldKey = Key('planner_destination_field');
  static const Key preferencesButtonKey = Key('planner_preferences_button');

  @override
  State<RoutePlannerPanel> createState() => _RoutePlannerPanelState();
}

class _RoutePlannerPanelState extends State<RoutePlannerPanel> {
  final _originController = TextEditingController();
  final _destinationController = TextEditingController();
  final _originFocus = FocusNode();
  final _destinationFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _syncFields();
    _focusEditingField();
  }

  @override
  void didUpdateWidget(RoutePlannerPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.editingField != null && widget.editingField == null) {
      _originFocus.unfocus();
      _destinationFocus.unfocus();
    }
    _syncFields();
    if (widget.editingField != oldWidget.editingField) _focusEditingField();
  }

  /// Posa el cursor al camp que s'està editant (p. ex. el destí, just
  /// després de fixar l'origen).
  void _focusEditingField() {
    final field = widget.editingField;
    if (field == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.editingField == field) {
        _focusFor(field).requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _originController.dispose();
    _destinationController.dispose();
    _originFocus.dispose();
    _destinationFocus.dispose();
    super.dispose();
  }

  FocusNode _focusFor(PlannerField field) {
    return field == PlannerField.origin ? _originFocus : _destinationFocus;
  }

  /// Mostra el nom del lloc triat als camps que no s'estan editant.
  void _syncFields() {
    if (widget.editingField != PlannerField.origin) {
      _setText(_originController, widget.origin?.label ?? '');
    }
    if (widget.editingField != PlannerField.destination) {
      _setText(_destinationController, widget.destination?.label ?? '');
    }
  }

  void _setText(TextEditingController controller, String text) {
    if (controller.text != text) controller.text = text;
  }

  void _onTapField(PlannerField field, TextEditingController controller) {
    if (widget.editingField == field) return;
    // Com a Google Maps: en tocar un camp ple, se selecciona tot el text
    // perquè escriure el substitueixi.
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: controller.text.length,
    );
    widget.onStartEditing(field);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.borderOf(context), width: 1.2),
        boxShadow: AppTheme.softShadow,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: tr('Enrere'),
            icon: Icon(Icons.arrow_back, color: AppTheme.primaryOf(context)),
            onPressed: widget.onBack,
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _PlaceField(
                  fieldKey: RoutePlannerPanel.originFieldKey,
                  controller: _originController,
                  focusNode: _originFocus,
                  hint: tr('Punt de sortida'),
                  icon: Icons.trip_origin,
                  iconColor: const Color(0xFF2563EB),
                  onTap: () =>
                      _onTapField(PlannerField.origin, _originController),
                  onChanged: widget.onQueryChanged,
                  onSubmitted: widget.onSubmitted,
                ),
                const SizedBox(height: 8),
                _PlaceField(
                  fieldKey: RoutePlannerPanel.destinationFieldKey,
                  controller: _destinationController,
                  focusNode: _destinationFocus,
                  hint: tr('On vols anar?'),
                  icon: Icons.location_on,
                  iconColor: const Color(0xFFE02B28),
                  onTap: () => _onTapField(
                    PlannerField.destination,
                    _destinationController,
                  ),
                  onChanged: widget.onQueryChanged,
                  onSubmitted: widget.onSubmitted,
                ),
              ],
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: tr('Intercanvia origen i destí'),
                icon: Icon(Icons.swap_vert, color: AppTheme.primaryOf(context)),
                onPressed: widget.onSwap,
              ),
              if (widget.onOpenPreferences != null)
                IconButton(
                  key: RoutePlannerPanel.preferencesButtonKey,
                  tooltip: tr('Preferències de ruta'),
                  icon: Badge(
                    isLabelVisible: widget.activePreferences > 0,
                    backgroundColor: AppTheme.accentOrange,
                    label: Text('${widget.activePreferences}'),
                    child: Icon(
                      Icons.tune_rounded,
                      color: AppTheme.primaryOf(context),
                    ),
                  ),
                  onPressed: widget.onOpenPreferences,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlaceField extends StatelessWidget {
  const _PlaceField({
    required this.fieldKey,
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.icon,
    required this.iconColor,
    required this.onTap,
    required this.onChanged,
    this.onSubmitted,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;
  final ValueChanged<String> onChanged;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: iconColor, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            key: fieldKey,
            controller: controller,
            focusNode: focusNode,
            onTap: onTap,
            onChanged: onChanged,
            onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
            textInputAction: TextInputAction.search,
            style: TextStyle(
              fontSize: 16,
              color: AppTheme.textPrimaryOf(context),
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: AppTheme.textMutedOf(context)),
              filled: true,
              fillColor: AppTheme.backgroundOf(context),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: AppTheme.borderOf(context)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: AppTheme.borderOf(context)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Llista de suggeriments sota els camps: ubicació actual, triar al mapa,
/// adreces i llocs del geocodificador i parades carregades que
/// coincideixen amb el text. Amb el camp buit, també preferits i historial.
class PlaceSuggestionsList extends StatefulWidget {
  const PlaceSuggestionsList({
    required this.stops,
    required this.onCurrentLocation,
    required this.onPickOnMap,
    required this.onStopSelected,
    super.key,
    this.showCurrentLocation = true,
    this.places = const [],
    this.placesAttribution,
    this.distancesFromUser = true,
    this.isSearchingPlaces = false,
    this.placeSearchError,
    this.onPlaceSelected,
    this.favourites,
    this.recents = const [],
    this.favouriteBeingSet,
    this.onFavouriteSelected,
    this.onFavouriteLongPress,
    this.onRecentSelected,
    this.onRecentRemoved,
  });

  /// Preferits desats. Si és `null`, no es mostra la secció de preferits
  /// (només té sentit amb el camp buit).
  final Map<FavouriteSlot, PlannerPlace>? favourites;

  /// Historial de llocs triats, el més recent primer.
  final List<PlannerPlace> recents;

  /// Preferit que s'està desant: es mostra una indicació a la llista.
  final FavouriteSlot? favouriteBeingSet;
  final ValueChanged<FavouriteSlot>? onFavouriteSelected;
  final ValueChanged<FavouriteSlot>? onFavouriteLongPress;
  final ValueChanged<PlannerPlace>? onRecentSelected;
  final ValueChanged<PlannerPlace>? onRecentRemoved;

  static const Key favouriteHintKey = Key('favourite_hint');

  static Key favouriteKey(FavouriteSlot slot) =>
      ValueKey('favourite_${slot.name}');

  static Key recentKey(PlannerPlace place) =>
      ValueKey('recent_${place.label}_${place.point}');

  static Key recentRemoveKey(PlannerPlace place) =>
      ValueKey('recent_remove_${place.label}_${place.point}');

  /// Llocs reals trobats pel geocodificador.
  final List<PlannerPlace> places;

  /// Font de [places]: es mostra a sota.
  final String? placesAttribution;

  /// Si les distàncies de [places] són fins a l'usuari o fins al centre del
  /// mapa.
  final bool distancesFromUser;
  final bool isSearchingPlaces;
  final String? placeSearchError;
  final ValueChanged<PlannerPlace>? onPlaceSelected;

  static const Key searchingIndicatorKey = Key('place_search_indicator');

  final List<Stop> stops;
  final bool showCurrentLocation;
  final VoidCallback onCurrentLocation;
  final VoidCallback onPickOnMap;
  final ValueChanged<Stop> onStopSelected;

  @override
  State<PlaceSuggestionsList> createState() => _PlaceSuggestionsListState();
}

class _PlaceSuggestionsListState extends State<PlaceSuggestionsList> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Widget _favouriteTile(
    BuildContext context,
    FavouriteSlot slot,
    PlannerPlace? place,
  ) {
    return ListTile(
      key: PlaceSuggestionsList.favouriteKey(slot),
      leading: Icon(slot.icon, color: AppTheme.primaryOf(context)),
      title: Text(slot.label),
      subtitle: Text(
        place?.label ?? tr('Toca per desar-la'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: widget.onFavouriteSelected == null
          ? null
          : () => widget.onFavouriteSelected!(slot),
      // Mantenir premut un preferit desat permet canviar-lo.
      onLongPress: place == null || widget.onFavouriteLongPress == null
          ? null
          : () => widget.onFavouriteLongPress!(slot),
    );
  }

  Widget _placeTile(BuildContext context, PlannerPlace place) {
    final detail = placeSearchDetail(
      place,
      distanceFromUser: widget.distancesFromUser,
    );
    return ListTile(
      leading: Icon(
        Icons.place_outlined,
        color: AppTheme.textSecondaryOf(context),
      ),
      title: Text(place.label, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: detail == null ? null : Text(detail),
      onTap: widget.onPlaceSelected == null
          ? null
          : () => widget.onPlaceSelected!(place),
    );
  }

  Widget _recentTile(BuildContext context, PlannerPlace place) {
    return ListTile(
      key: PlaceSuggestionsList.recentKey(place),
      leading: Icon(Icons.history, color: AppTheme.textSecondaryOf(context)),
      title: Text(place.label, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: place.description == null ? null : Text(place.description!),
      trailing: IconButton(
        key: PlaceSuggestionsList.recentRemoveKey(place),
        tooltip: tr('Elimina de l’historial'),
        icon: Icon(Icons.close, color: AppTheme.textMutedOf(context)),
        onPressed: widget.onRecentRemoved == null
            ? null
            : () => widget.onRecentRemoved!(place),
      ),
      onTap: widget.onRecentSelected == null
          ? null
          : () => widget.onRecentSelected!(place),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Els suggeriments formen part del camp de text: tocar-ne un no compta
    // com a "tocar fora". Si no, el primer toc només amagava el teclat.
    return TextFieldTapRegion(child: _buildList(context));
  }

  Widget _buildList(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      constraints: const BoxConstraints(maxHeight: 360),
      decoration: BoxDecoration(
        color: AppTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        boxShadow: AppTheme.softShadow,
      ),
      child: Material(
        color: Colors.transparent,
        // La barra sempre es veu si hi ha més resultats dels que hi caben.
        // La que Flutter posa sola a l'ordinador es treu per no repetir-la.
        child: Scrollbar(
          controller: _scroll,
          thumbVisibility: true,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(scrollbars: false),
            child: ListView(
              controller: _scroll,
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 6),
              children: [
                if (widget.showCurrentLocation)
                  ListTile(
                    leading: const Icon(
                      Icons.my_location,
                      color: Color(0xFF2563EB),
                    ),
                    title: Text(PlannerPlace.currentLocationLabel),
                    onTap: widget.onCurrentLocation,
                  ),
                ListTile(
                  leading: Icon(
                    Icons.push_pin,
                    color: AppTheme.primaryOf(context),
                  ),
                  title: Text(tr('Tria al mapa')),
                  onTap: widget.onPickOnMap,
                ),
                if (widget.favouriteBeingSet case final slot?)
                  ListTile(
                    key: PlaceSuggestionsList.favouriteHintKey,
                    leading: Icon(
                      slot.icon,
                      color: AppTheme.primaryOf(context),
                    ),
                    title: Text(
                      tr('Tria la ubicació de {0}', [slot.label]),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                if (widget.favourites case final saved?)
                  for (final slot in FavouriteSlot.values)
                    _favouriteTile(context, slot, saved[slot]),
                for (final recent in widget.recents)
                  _recentTile(context, recent),
                if (widget.isSearchingPlaces)
                  const Padding(
                    key: PlaceSuggestionsList.searchingIndicatorKey,
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                if (widget.placeSearchError case final error?)
                  ListTile(
                    leading: Icon(
                      Icons.cloud_off,
                      color: AppTheme.textMutedOf(context),
                    ),
                    title: Text(
                      error,
                      style: TextStyle(
                        color: AppTheme.textSecondaryOf(context),
                      ),
                    ),
                  ),
                for (final place in widget.places) _placeTile(context, place),
                if (widget.placesAttribution case final attribution?
                    when widget.places.isNotEmpty)
                  PlaceSearchAttribution(attribution),
                for (final stop in widget.stops)
                  ListTile(
                    leading: Icon(
                      Icons.directions_bus,
                      color: AppTheme.textSecondaryOf(context),
                    ),
                    title: Text(stop.name),
                    subtitle: stop.lines.isEmpty
                        ? null
                        : Text(
                            stop.lines.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                    onTap: () => widget.onStopSelected(stop),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
