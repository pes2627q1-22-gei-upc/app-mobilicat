import 'package:app_mobilicat/features/home/model/vehicle_model.dart';
import 'package:app_mobilicat/features/home/widgets/vehicle_details_card.dart';
import 'package:app_mobilicat/features/home/widgets/vehicles_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

Vehicle _vehicle(String id, LatLng position) => Vehicle(
  vehicleId: id,
  agencyId: 'a1',
  position: position,
  routeId: 'r1',
  currentStopId: 's1',
  currentStatus: VehicleStopStatus.stoppedAt,
  updatedAt: DateTime.now(),
);

const _line = VehicleLine(
  routeId: 'r1',
  shortName: 'L12',
  longName: 'Sarrià - Reina Elisenda',
  mode: VehicleMode.subway,
  color: Color(0xFFB2AE3E),
  textColor: Colors.white,
);

void main() {
  testWidgets('la capa dibuixa els vehicles i avisa en tocar-los', (
    tester,
  ) async {
    Vehicle? tapped;
    const center = LatLng(41.3988, 2.1191);

    await tester.pumpWidget(
      MaterialApp(
        home: FlutterMap(
          options: const MapOptions(initialCenter: center, initialZoom: 15),
          children: [
            VehiclesLayer(
              vehicles: [_vehicle('v1', center)],
              lineOf: (_) => _line,
              headingOf: (_) => 90,
              isStale: (_) => false,
              onVehicleTap: (vehicle) => tapped = vehicle,
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(VehicleMarker), findsOneWidget);
    expect(find.text('L12'), findsOneWidget);

    await tester.tap(find.byType(VehicleMarker));
    expect(tapped?.vehicleId, 'v1');
  });

  testWidgets('el vehicle es mou contínuament fins a la posició nova', (
    tester,
  ) async {
    const a = LatLng(41.3900, 2.1500);
    const b = LatLng(41.3960, 2.1500);
    final measuredAt = DateTime(2026, 11, 16, 13, 36);

    Vehicle at(LatLng position, DateTime time) => Vehicle(
      vehicleId: 'v1',
      agencyId: 'a1',
      position: position,
      updatedAt: time,
    );

    Widget map(Vehicle vehicle) => MaterialApp(
      home: FlutterMap(
        options: const MapOptions(initialCenter: a, initialZoom: 14),
        children: [
          VehiclesLayer(
            vehicles: [vehicle],
            lineOf: (_) => null,
            headingOf: (_) => null,
            isStale: (_) => false,
          ),
        ],
      ),
    );

    LatLng markerPoint() => tester
        .widget<MarkerLayer>(find.byType(MarkerLayer))
        .markers
        .single
        .point;

    await tester.pumpWidget(map(at(a, measuredAt)));
    expect(markerPoint(), a);

    // El feed diu que ha trigat 60 s a anar d'A a B: el desplaçament dura 60 s.
    await tester.pumpWidget(
      map(at(b, measuredAt.add(const Duration(seconds: 60)))),
    );

    // La capa fa servir un rellotge real, no el del test.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 600)),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final midway = markerPoint();
    expect(midway.latitude, greaterThan(a.latitude));
    expect(midway.latitude, lessThan(b.latitude));
  });

  testWidgets('un vehicle aturat va directament a l’estació i s’hi queda', (
    tester,
  ) async {
    const a = LatLng(41.3900, 2.1500);
    const station = LatLng(41.3960, 2.1500);
    final measuredAt = DateTime(2026, 11, 16, 13, 36);

    Widget map(Vehicle vehicle) => MaterialApp(
      home: FlutterMap(
        options: const MapOptions(initialCenter: a, initialZoom: 14),
        children: [
          VehiclesLayer(
            vehicles: [vehicle],
            lineOf: (_) => null,
            headingOf: (_) => null,
            isStale: (_) => false,
          ),
        ],
      ),
    );

    LatLng markerPoint() => tester
        .widget<MarkerLayer>(find.byType(MarkerLayer))
        .markers
        .single
        .point;

    await tester.pumpWidget(
      map(
        Vehicle(
          vehicleId: 'v1',
          agencyId: 'a1',
          position: a,
          updatedAt: measuredAt,
          currentStatus: VehicleStopStatus.inTransitTo,
        ),
      ),
    );

    // Han passat 2 minuts entre mesures, però el feed diu que està aturat:
    // no ha de trigar 2 minuts a arribar-hi.
    await tester.pumpWidget(
      map(
        Vehicle(
          vehicleId: 'v1',
          agencyId: 'a1',
          position: station,
          updatedAt: measuredAt.add(const Duration(minutes: 2)),
          currentStatus: VehicleStopStatus.stoppedAt,
        ),
      ),
    );

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1200)),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(markerPoint(), station);
  });

  testWidgets('la capa no dibuixa vehicles amb poc zoom', (tester) async {
    const center = LatLng(41.3988, 2.1191);

    await tester.pumpWidget(
      MaterialApp(
        home: FlutterMap(
          options: const MapOptions(initialCenter: center, initialZoom: 6),
          children: [
            VehiclesLayer(
              vehicles: [_vehicle('v1', center)],
              lineOf: (_) => null,
              headingOf: (_) => null,
              isStale: (_) => false,
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(VehicleMarker), findsNothing);
  });

  testWidgets('la targeta mostra la línia, la parada i el botó de seguir', (
    tester,
  ) async {
    var followTaps = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: VehicleDetailsCard(
              vehicle: _vehicle('v1', const LatLng(41.39, 2.11)),
              line: _line,
              stopName: 'Reina Elisenda',
              agencyName: 'FGC',
              isFollowing: false,
              isStale: false,
              onClose: () {},
              onToggleFollow: () => followTaps++,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Sarrià - Reina Elisenda'), findsOneWidget);
    expect(find.text('Aturat a Reina Elisenda'), findsOneWidget);
    expect(find.text('FGC'), findsOneWidget);

    await tester.tap(find.text('Seguir'));
    expect(followTaps, 1);
  });

  testWidgets('una posició estimada no es presenta com a directe', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VehicleDetailsCard(
            vehicle: Vehicle(
              vehicleId: 'LT12',
              agencyId: 'a1',
              position: const LatLng(41.39, 2.11),
              updatedAt: DateTime.now(),
              isEstimated: true,
            ),
            isFollowing: false,
            isStale: false,
            onClose: () {},
            onToggleFollow: () {},
          ),
        ),
      ),
    );

    expect(find.text('Posició estimada'), findsOneWidget);
    expect(find.textContaining('En directe'), findsNothing);
  });
}
