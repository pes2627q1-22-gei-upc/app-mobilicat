import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/widgets/route_options_sheet.dart';
import 'package:flutter/material.dart';

/// Segona línia d'un resultat de la cerca de llocs: "Adreça · a 350 m".
///
/// Sense la ubicació de l'usuari, la distància és fins al centre del mapa i
/// el text ho diu: si no, semblaria la distància fins a l'usuari.
String? placeSearchDetail(PlannerPlace place, {bool distanceFromUser = true}) {
  final meters = place.distanceMeters;
  final distance = meters == null
      ? null
      : RouteOptionsSheet.formatDistance(meters);
  final detail = [
    ?place.description,
    if (distance != null)
      if (distanceFromUser)
        tr('a {0}', [distance])
      else
        tr('a {0} del centre del mapa', [distance]),
  ].join(' · ');
  return detail.isEmpty ? null : detail;
}

/// Font de les dades, sota els resultats de la cerca de llocs.
class PlaceSearchAttribution extends StatelessWidget {
  const PlaceSearchAttribution(this.attribution, {super.key});

  final String attribution;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Text(
        attribution,
        style: TextStyle(fontSize: 11, color: AppTheme.textMutedOf(context)),
      ),
    );
  }
}
