import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/viewmodel/map_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('un error no esborra les parades i es torna a provar', (
    tester,
  ) async {
    var fail = false;
    var requests = 0;
    final viewModel = MapViewModel(
      stopsApiService: StopsApiService(
        client: MockClient((request) async {
          if (!request.url.path.endsWith('/stops')) {
            return http.Response('{}', 200);
          }
          requests++;
          if (fail) return http.Response('', 503);
          return http.Response(
            '{"tmb":[{"stopId":"s1","stopName":"Parada",'
            '"geom":{"type":"Point","coordinates":[2.169,41.386]}}]}',
            200,
          );
        }),
      ),
    );
    await tester.pump();
    expect(viewModel.stops, hasLength(1));

    fail = true;
    await viewModel.loadStops();
    expect(viewModel.stopsError, isNotNull);
    expect(viewModel.stops, hasLength(1));
    expect(requests, 2);

    fail = false;
    await tester.pump(MapViewModel.stopsRetryDelay);
    await tester.pump();
    expect(requests, 3);
    expect(viewModel.stopsError, isNull);
    expect(viewModel.stops, hasLength(1));

    viewModel.dispose();
  });
}
