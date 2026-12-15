import 'dart:async';

import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/viewmodel/map_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _stops =
    '{"tbs":[{"stopId":"p1","stopName":"Marina","sourceId":"2022",'
    '"geom":{"type":"Point","coordinates":[2.169,41.386]}},'
    '{"stopId":"p2","stopName":"Marina","sourceId":"2122",'
    '"geom":{"type":"Point","coordinates":[2.169,41.3861]}}]}';

void main() {
  testWidgets('ajunta els andens encara que els operadors arribin després', (
    tester,
  ) async {
    final providers = Completer<void>();
    final viewModel = MapViewModel(
      stopsApiService: StopsApiService(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/stops')) {
            return http.Response(_stops, 200);
          }
          await providers.future;
          return http.Response('{"tbs":{"sourceId":"tbs:2"}}', 200);
        }),
      ),
    );
    addTearDown(viewModel.dispose);

    await tester.pump();
    expect(viewModel.stops, hasLength(2));

    providers.complete();
    await tester.pump();
    expect(viewModel.stops.single.allIds, ['p1', 'p2']);

    // En recarregar, ja arriben ajuntades.
    await viewModel.loadStops();
    expect(viewModel.stops.single.allIds, ['p1', 'p2']);
    expect(viewModel.filteredStops, hasLength(1));
  });
}
