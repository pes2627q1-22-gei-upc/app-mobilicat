import 'package:app_mobilicat/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

// Modelos y Capas
import 'package:app_mobilicat/models/route_leg.dart';
import 'package:app_mobilicat/models/stop_model.dart';
import 'package:app_mobilicat/layers/itinerary_layer.dart';
import 'package:app_mobilicat/layers/stops_layer.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MobiliCat',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const MapScreen(),
    );
  }
}

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();

  // Estado para la línea activa
  List<RouteLeg> _activeLegs = [];
  List<LatLng> _activeLineStops = [];
  Color _activeLineColor = Colors.transparent;

  // Método auxiliar para determinar el color de la línea
  Color _getLineColor(String line) {
    switch (line.toUpperCase()) {
      case 'L1':
        return const Color(0xFFE02B28);
      case 'L3':
        return const Color(0xFF32AC44);
      case 'L5':
        return const Color(0xFF00A3E0);
      case 'R1':
        return const Color(0xFF4EA2DC);
      case 'R2':
      case 'R2 NORD':
      case 'R2 SUD':
        return const Color(0xFF007A33);
      case 'R4':
        return const Color(0xFFF39200);
      case 'H12':
      case 'V15':
      case '59':
        return const Color(0xFF005CA9);
      default:
        return const Color(0xFF2B3A67);
    }
  }

  // Mock JSON data simulating response from NestJS backend
  final List<Map<String, dynamic>> _mockBackendJson = [
    {
      'id': 'METRO_L3_CAT',
      'name': 'Plaça Catalunya (Metro L3)',
      'latitude': 41.3860,
      'longitude': 2.1690,
      'transportType': 'metro',
      'operatorName': 'TMB Metro',
      'zone': 'Zona 1',
      'isFavorite': true,
      'lines': ['L3', 'L1'],
      'lineRoutes': {
        'L3': [
          {'lat': 41.3751, 'lng': 2.1491}, // Pl. Espanya
          {'lat': 41.3758, 'lng': 2.1589}, // Poble Sec
          {'lat': 41.3790, 'lng': 2.1718}, // Paral·lel
          {'lat': 41.3811, 'lng': 2.1732}, // Liceu
          {'lat': 41.3860, 'lng': 2.1690}, // Catalunya
          {'lat': 41.3918, 'lng': 2.1648}, // Passeig de Gràcia
          {'lat': 41.3992, 'lng': 2.1581}, // Diagonal
          {'lat': 41.4035, 'lng': 2.1534}, // Fontana
          {'lat': 41.4082, 'lng': 2.1508}, // Lesseps
        ],
      },
      'lineStopPoints': {
        'L3': [
          {'lat': 41.3751, 'lng': 2.1491},
          {'lat': 41.3758, 'lng': 2.1589},
          {'lat': 41.3790, 'lng': 2.1718},
          {'lat': 41.3811, 'lng': 2.1732},
          {'lat': 41.3860, 'lng': 2.1690},
          {'lat': 41.3918, 'lng': 2.1648},
          {'lat': 41.3992, 'lng': 2.1581},
          {'lat': 41.4035, 'lng': 2.1534},
          {'lat': 41.4082, 'lng': 2.1508},
        ],
      },
      'arrivals': [
        {
          'line': 'L3',
          'destination': 'Trinitat Nova',
          'scheduledTime': '08:26',
          'minutesLeft': 2,
          'platform': 'Andana 2',
          'isConfirmedByUsers': true,
          'confirmedUserCount': 18,
          'confidenceLevel': 'alta',
        },
        {
          'line': 'L3',
          'destination': 'Zona Universitària',
          'scheduledTime': '08:31',
          'minutesLeft': 7,
          'platform': 'Andana 1',
          'isConfirmedByUsers': false,
          'confidenceLevel': 'mitjana',
        },
        {
          'line': 'L3',
          'destination': 'Trinitat Nova',
          'scheduledTime': '08:37',
          'minutesLeft': 13,
          'platform': 'Andana 2',
          'isConfirmedByUsers': false,
          'confidenceLevel': 'baixa',
        },
      ],
      'linePunctualityList': [
        {
          'line': 'L3',
          'days': [
            {'dayLabel': 'dl', 'percentage': 92, 'isWarning': false},
            {'dayLabel': 'dt', 'percentage': 89, 'isWarning': false},
            {'dayLabel': 'dc', 'percentage': 85, 'isWarning': false},
            {'dayLabel': 'dj', 'percentage': 94, 'isWarning': false},
            {'dayLabel': 'dv', 'percentage': 88, 'isWarning': false},
            {'dayLabel': 'ds', 'percentage': 96, 'isWarning': false},
            {'dayLabel': 'dg', 'percentage': 95, 'isWarning': false},
          ],
        },
      ],
    },
  ];

  late List<Stop> _stops;

  @override
  void initState() {
    super.initState();
    _stops = _mockBackendJson.map((json) => Stop.fromJson(json)).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text('MobiliCat Map'),
      ),
      body: FlutterMap(
        mapController: _mapController,
        options: const MapOptions(
          initialCenter: LatLng(41.3860, 2.1690),
          initialZoom: 13.5,
        ),
        children: [
          // 1. Capa base del mapa
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.example.app_mobilicat',
          ),

          // 2. Capa de la Polyline de la línea seleccionada
          if (_activeLegs.isNotEmpty)
            ItineraryLayer(
              legs: _activeLegs,
              lineColor: _activeLineColor,
            ),

          // 3. Capa de puntos/marcadores de las paradas de la línea
          if (_activeLineStops.isNotEmpty)
            MarkerLayer(
              markers: _activeLineStops.map((point) {
                return Marker(
                  point: point,
                  width: 14,
                  height: 14,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: _activeLineColor, width: 3.5),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 3,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),

          // 4. Capa principal de paradas
          PrintStops(
            stops: _stops,
            onStopTap: (selectedStop) {
              debugPrint('Selected Stop: ${selectedStop.name}');
            },
            onLineTap: (lineLeg, lineName, stopPoints) {
              setState(() {
                _activeLineColor = _getLineColor(lineName);
                if (stopPoints.isNotEmpty) {
                  _activeLegs = [RouteLeg(mode: 'SUBWAY', points: stopPoints)];
                  _activeLineStops = stopPoints;
                } else {
                  _activeLegs = [lineLeg];
                  _activeLineStops = lineLeg.points;
                }
              });

              if (stopPoints.isNotEmpty) {
                _mapController.move(stopPoints[stopPoints.length ~/ 2], 13.5);
              }
            },
            onClearRoute: () {
              // Esborra la Polyline i els marcadors de les parades del mapa
              setState(() {
                _activeLegs = [];
                _activeLineStops = [];
              });
            },
          ),
        ],
      ),
    );
  }
}