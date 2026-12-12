import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/share/model/shared_link.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  const web = 'https://mobili.cat';
  SharedLink? parse(String path) => SharedLink.tryParse(Uri.parse(path));

  test('una parada', () {
    const link = SharedStopLink(agencyId: 'tmb', stopId: 'TMB:1/2 ñ');
    final uri = link.toUri(web);
    expect(uri.toString(), startsWith('https://mobili.cat/parada/tmb/'));
    final read = SharedLink.tryParse(uri)! as SharedStopLink;
    expect((read.agencyId, read.stopId), ('tmb', 'TMB:1/2 ñ'));
  });

  test('una incidència', () {
    final uri = const SharedIncidentLink('i1').toUri(web);
    expect(uri.toString(), 'https://mobili.cat/incidencia/i1');
    expect((SharedLink.tryParse(uri)! as SharedIncidentLink).incidentId, 'i1');
  });

  test('una ruta, amb els noms i les coordenades', () {
    final uri = SharedRouteLink(
      origin: PlannerPlace.address(
        label: 'Gran Via & Balmes, 12',
        point: const LatLng(41.385851234, 2.16545),
      ),
      destination: PlannerPlace.address(
        label: 'Plaça d’Espanya',
        point: const LatLng(41.375, 2.149),
      ),
    ).toUri(web);
    final read = SharedLink.tryParse(uri)! as SharedRouteLink;
    expect(read.origin.label, 'Gran Via & Balmes, 12');
    expect(read.origin.point, const LatLng(41.38585, 2.16545));
    expect(read.destination.label, 'Plaça d’Espanya');
  });

  test('una ruta sense noms surt com a punts del mapa', () {
    final read = parse('/ruta?de=41.38,2.16&a=41.4,2.17')! as SharedRouteLink;
    expect(read.origin.kind, PlaceKind.mapPoint);
  });

  test('una ruta amb l’itinerari tallat s’obre pels dos extrems', () {
    final read =
        parse('/ruta?de=41.38,2.16&a=41.4,2.17&i=eNpj')! as SharedRouteLink;
    expect(read.itinerary, isNull);
    expect(read.destination.point, const LatLng(41.4, 2.17));
  });

  for (final path in [
    '/',
    '/admin',
    '/parada',
    '/parada/tmb',
    '/parada/tmb/s1/mes',
    '/incidencia/',
    '/ruta',
    '/ruta?de=41.38,2.16',
    '/ruta?de=41.38&a=41.4,2.17',
    '/ruta?de=NaN,2.16&a=41.4,2.17',
    '/ruta?de=141.38,2.16&a=41.4,2.17',
  ]) {
    test('$path no és un enllaç compartit', () => expect(parse(path), isNull));
  }
}
