import 'dart:convert';

import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/services/geocoder_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

/// Resposta retallada de l'endpoint `autocompletar` de l'ICGC.
const Map<String, Object?> _response = {
  'type': 'FeatureCollection',
  'features': [
    {
      'type': 'Feature',
      'geometry': {
        'type': 'Point',
        'coordinates': [2.17361257, 41.40543449],
      },
      'properties': {
        'layer': 'topo1',
        'addendum': {'tipus': 'Barri'},
        'nom': 'la Sagrada Família',
        'municipi': 'Barcelona',
        'comarca': 'Barcelonès',
        'etiqueta': 'la Sagrada Família, Barcelona',
      },
    },
    {
      'type': 'Feature',
      'geometry': {
        'type': 'Point',
        'coordinates': [2.79105799, 41.6762222],
      },
      'properties': {
        'layer': 'address',
        'nom': 'Plaça de la Sagrada Família',
        'comarca': 'Selva',
        'etiqueta': 'Plaça de la Sagrada Família, Blanes - [primer portal]',
      },
    },
    // Repetida: es descarta.
    {
      'type': 'Feature',
      'geometry': {
        'type': 'Point',
        'coordinates': [2.17361257, 41.40543449],
      },
      'properties': {'etiqueta': 'la Sagrada Família, Barcelona'},
    },
    // Sense coordenades: es descarta.
    {
      'type': 'Feature',
      'geometry': null,
      'properties': {'etiqueta': 'Sense punt'},
    },
  ],
};

void main() {
  group('IcgcGeocoderService', () {
    test('queries autocompletar and parses places', () async {
      late Uri requested;
      final client = MockClient((request) async {
        requested = request.url;
        return http.Response.bytes(
          utf8.encode(jsonEncode(_response)),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final service = IcgcGeocoderService(
        client: client,
        baseUrl: 'https://geo.test/geocodificador/',
      );

      final result = await service.autocomplete('  sagrada família ');

      expect(requested.path, '/geocodificador/autocompletar');
      expect(requested.queryParameters['text'], 'sagrada família');

      expect(result.attribution, contains('Institut Cartogràfic'));
      expect(result.places, [
        PlannerPlace.address(
          label: 'la Sagrada Família, Barcelona',
          point: const LatLng(41.40543449, 2.17361257),
          description: 'Barri · Barcelonès',
        ),
        PlannerPlace.address(
          label: 'Plaça de la Sagrada Família, Blanes',
          point: const LatLng(41.6762222, 2.79105799),
          description: 'Adreça · Selva',
        ),
      ]);
    });

    test('does not call the API for an empty text', () async {
      var calls = 0;
      final service = IcgcGeocoderService(
        client: MockClient((_) async {
          calls++;
          return http.Response('{}', 200);
        }),
      );

      expect((await service.autocomplete('   ')).places, isEmpty);
      expect(calls, 0);
    });

    test('throws on HTTP errors', () async {
      final service = IcgcGeocoderService(
        client: MockClient((_) async => http.Response('error', 500)),
      );

      expect(service.autocomplete('sagrada'), throwsException);
    });

    test('limits the number of results', () {
      final features = List.generate(
        20,
        (i) => {
          'geometry': {
            'coordinates': [2.0, 41.0 + i / 100],
          },
          'properties': {'etiqueta': 'Lloc $i'},
        },
      );

      final places = IcgcGeocoderService.parseFeatures({'features': features});

      expect(places, hasLength(IcgcGeocoderService.maxResults));
    });

    test('ignores malformed responses', () {
      expect(IcgcGeocoderService.parseFeatures(null), isEmpty);
      expect(IcgcGeocoderService.parseFeatures({'features': 'x'}), isEmpty);
    });
  });
}
