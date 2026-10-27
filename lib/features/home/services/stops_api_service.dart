
import 'dart:convert';

import 'package:app_mobilicat/core/config/api_config.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:http/http.dart' as http;

class StopsApiService {
  StopsApiService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  Future<List<Stop>> fetchStops() async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/stops');

    final response = await _client.get(
      uri,
      headers: {'Accept': 'application/json'},
    );

    if (response.statusCode != 200) {
      throw Exception(
        'Failed to load stops: HTTP ${response.statusCode}',
      );
    }

    final decoded = jsonDecode(response.body);

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'Expected the /stops response to be a JSON object.',
      );
    }

    final stops = <Stop>[];

    // The backend groups stops by agency ID.
    for (final agencyStops in decoded.values) {
      if (agencyStops is! List) {
        throw const FormatException(
          'Expected each agency to contain a list of stops.',
        );
      }

      for (final item in agencyStops) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('Invalid stop JSON object.');
        }

        stops.add(Stop.fromJson(item));
      }
    }

    return stops;
  }

  void dispose() {
    _client.close();
  }
}
