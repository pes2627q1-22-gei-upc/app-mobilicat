import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Un servidor sense parades. Als tests la xarxa sempre falla i el mapa
/// tornaria a demanar les parades al cap d'una estona.
StopsApiService quietStopsApi() =>
    StopsApiService(client: MockClient((_) async => http.Response('{}', 200)));
