import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Què prefereix l'usuari quan hi ha diversos itineraris (US #24).
enum RoutePriority {
  /// El que arriba abans (el comportament de sempre).
  fastest('FASTEST', Icons.bolt_rounded),

  /// El que té menys canvis de línia.
  fewestTransfers('FEWEST_TRANSFERS', Icons.swap_horiz_rounded),

  /// El que fa caminar menys metres.
  lessWalking('LESS_WALKING', Icons.directions_walk_rounded);

  RoutePriority(this.apiValue, this.icon);

  /// Valor del paràmetre `routingPreference` de `GET /routes` (#299).
  final String apiValue;
  final IconData icon;

  String get label => switch (this) {
    RoutePriority.fastest => tr('Més ràpida'),
    RoutePriority.fewestTransfers => tr('Menys transbords'),
    RoutePriority.lessWalking => tr('Menys caminar'),
  };
}

/// Preferències de ruta: prioritat, mitjans de transport permesos,
/// accessibilitat i amb quina bicicleta es pot combinar (US #21).
///
/// - S'envien a `GET /routes` (vegeu [toQueryParameters]). Mentre el backend
///   no les entengui (#299), les ignora.
/// - L'app les aplica també als itineraris rebuts (vegeu [apply]), de manera
///   que la prioritat i els mitjans ja funcionen sense el backend.
@immutable
class RoutePreferences {
  const RoutePreferences({
    this.priority = RoutePriority.fastest,
    this.allowedModes = transitModes,
    this.wheelchairAccessible = false,
    this.useOwnBike = false,
    this.useBikeShare = true,
  });

  /// Llegeix unes preferències desades. El que no sigui vàlid es queda amb el
  /// valor per defecte.
  factory RoutePreferences.fromJson(Object? json) {
    if (json is! Map) return defaults;

    final priority = RoutePriority.values.asNameMap()[json['priority']];

    final modesByName = LegMode.values.asNameMap();
    final rawModes = json['allowedModes'];
    final modes = rawModes is List
        ? {
            for (final name in rawModes)
              if (modesByName[name] case final mode?
                  when transitModes.contains(mode))
                mode,
          }
        : <LegMode>{};

    final wheelchair = json['wheelchairAccessible'];
    final ownBike = json['useOwnBike'];
    final bikeShare = json['useBikeShare'];

    return RoutePreferences(
      priority: priority ?? RoutePriority.fastest,
      allowedModes: modes.isEmpty ? transitModes : modes,
      wheelchairAccessible: wheelchair is bool && wheelchair,
      useOwnBike: ownBike is bool && ownBike,
      // Sense valor desat, la bici compartida va activada.
      useBikeShare: bikeShare is! bool || bikeShare,
    );
  }

  /// Llegeix les preferències del compte (`GET /me/preferences`, #301). El
  /// que l'app no conegui es queda amb el valor per defecte. Retorna null si
  /// el backend encara no les té.
  static RoutePreferences? fromAccountJson(Object? json) {
    if (json is! Map) return null;
    final priority = json['routingPreference'];
    final rawModes = json['transitModes'];
    if (priority is! String || rawModes is! List) return null;

    final modes = {
      for (final mode in transitModes)
        if (rawModes.contains(apiValueOf(mode))) mode,
    };
    return RoutePreferences(
      priority: RoutePriority.values.firstWhere(
        (value) => value.apiValue == priority,
        orElse: () => RoutePriority.fastest,
      ),
      allowedModes: modes.isEmpty ? transitModes : modes,
      wheelchairAccessible: json['wheelchair'] == true,
      useOwnBike: json['useOwnBike'] == true,
      // Sense valor, la bici compartida va activada com a l'app.
      useBikeShare: json['useBikeShare'] != false,
    );
  }

  /// Les preferències per defecte: la ruta més ràpida amb tots els mitjans.
  static const RoutePreferences defaults = RoutePreferences();

  /// Mitjans de transport públic que l'usuari pot permetre o treure, en
  /// l'ordre en què es mostren.
  static const Set<LegMode> transitModes = {
    LegMode.subway,
    LegMode.bus,
    LegMode.rail,
    LegMode.tram,
    LegMode.funicular,
    LegMode.ferry,
  };

  final RoutePriority priority;

  /// Mitjans de transport públic que pot fer servir la ruta. Mai buit.
  final Set<LegMode> allowedModes;

  /// Només rutes adaptades per a cadira de rodes.
  final bool wheelchairAccessible;

  /// Té bicicleta pròpia: es demanen rutes amb bici (`BIKE`).
  final bool useOwnBike;

  /// Vol fer servir bici compartida d'estació (Bicing, Ambici...), sola o
  /// per arribar a la parada (`BIKE_SHARE`). Per defecte, sí.
  final bool useBikeShare;

  /// Valor de `modes` de `GET /routes`: sempre a peu i transport públic, i
  /// les bicicletes triades al selector.
  String get apiModes => [
    'WALK',
    'PUBLIC_TRANSPORT',
    if (useBikeShare) 'BIKE_SHARE',
    if (useOwnBike) 'BIKE',
  ].join(',');

  bool get allowsAllModes => allowedModes.containsAll(transitModes);

  /// Si la prioritat, els mitjans i l'accessibilitat són els per defecte
  /// (les bicicletes es mostren a part, al selector).
  bool get isDefault =>
      copyWith(
        useOwnBike: defaults.useOwnBike,
        useBikeShare: defaults.useBikeShare,
      ) ==
      defaults;

  /// Nombre de preferències diferents de les per defecte (per al botó).
  ///
  /// No hi compten les bicicletes: es trien i es veuen al selector del
  /// planificador.
  int get activeCount =>
      (priority != RoutePriority.fastest ? 1 : 0) +
      (allowsAllModes ? 0 : 1) +
      (wheelchairAccessible ? 1 : 0);

  RoutePreferences copyWith({
    RoutePriority? priority,
    Set<LegMode>? allowedModes,
    bool? wheelchairAccessible,
    bool? useOwnBike,
    bool? useBikeShare,
  }) {
    return RoutePreferences(
      priority: priority ?? this.priority,
      allowedModes: allowedModes ?? this.allowedModes,
      wheelchairAccessible: wheelchairAccessible ?? this.wheelchairAccessible,
      useOwnBike: useOwnBike ?? this.useOwnBike,
      useBikeShare: useBikeShare ?? this.useBikeShare,
    );
  }

  /// Valor de `transitModes` per a cada mitjà (enum TRoute del backend).
  static String apiValueOf(LegMode mode) => switch (mode) {
    LegMode.subway => 'SUBWAY',
    LegMode.bus => 'BUS',
    LegMode.rail => 'RAIL',
    LegMode.tram => 'TRAM',
    LegMode.funicular => 'FUNICULAR',
    LegMode.ferry => 'FERRY',
    LegMode.walk => 'WALK',
    LegMode.bike => 'BIKE',
    LegMode.bikeShare => 'BIKE_SHARE',
  };

  /// Paràmetres per a `GET /routes` (proposta de #299). Només s'envien els
  /// que no són per defecte, de manera que una cerca normal no canvia.
  Map<String, String> toQueryParameters() => {
    if (priority != RoutePriority.fastest)
      'routingPreference': priority.apiValue,
    if (!allowsAllModes)
      'transitModes': [
        for (final mode in transitModes)
          if (allowedModes.contains(mode)) apiValueOf(mode),
      ].join(','),
    if (wheelchairAccessible) 'wheelchair': 'true',
  };

  /// Treu els itineraris que fan servir un mitjà no permès i ordena la resta
  /// segons la prioritat. A igualtat, el que arriba abans; després, el que
  /// dura menys.
  ///
  /// L'accessibilitat no es pot comprovar aquí: els itineraris no diuen si
  /// un tram és adaptat. Ho ha de filtrar el backend.
  List<Itinerary> apply(Iterable<Itinerary> itineraries) {
    int byArrival(Itinerary a, Itinerary b) {
      final arrival = a.endTime.compareTo(b.endTime);
      return arrival != 0 ? arrival : a.duration.compareTo(b.duration);
    }

    final allowed = [
      for (final itinerary in itineraries)
        if (itinerary.transitLegs.every(
          (leg) => allowedModes.contains(leg.mode),
        ))
          itinerary,
    ];

    return allowed..sort((a, b) {
      final first = switch (priority) {
        RoutePriority.fastest => 0,
        RoutePriority.fewestTransfers => a.transfers.compareTo(b.transfers),
        RoutePriority.lessWalking => a.walkDistanceMeters.compareTo(
          b.walkDistanceMeters,
        ),
      };
      return first != 0 ? first : byArrival(a, b);
    });
  }

  /// Cos de `PATCH /me/preferences` per desar-les al compte (#301).
  Map<String, Object> toAccountJson() => {
    'routingPreference': priority.apiValue,
    'transitModes': [
      for (final mode in transitModes)
        if (allowedModes.contains(mode)) apiValueOf(mode),
    ],
    'wheelchair': wheelchairAccessible,
    'useOwnBike': useOwnBike,
    'useBikeShare': useBikeShare,
  };

  /// Com es desen al dispositiu.
  Map<String, Object> toJson() => {
    'priority': priority.name,
    'allowedModes': [
      for (final mode in transitModes)
        if (allowedModes.contains(mode)) mode.name,
    ],
    'wheelchairAccessible': wheelchairAccessible,
    'useOwnBike': useOwnBike,
    'useBikeShare': useBikeShare,
  };

  @override
  bool operator ==(Object other) =>
      other is RoutePreferences &&
      other.priority == priority &&
      setEquals(other.allowedModes, allowedModes) &&
      other.wheelchairAccessible == wheelchairAccessible &&
      other.useOwnBike == useOwnBike &&
      other.useBikeShare == useBikeShare;

  @override
  int get hashCode => Object.hash(
    priority,
    Object.hashAllUnordered(allowedModes),
    wheelchairAccessible,
    useOwnBike,
    useBikeShare,
  );
}
