import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_api_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_store.dart';

/// Backend de prova en memòria, sense xarxa, amb els trajectes de cada
/// compte. Assigna els ids `srv_1`, `srv_2`...
class FakeScheduledTripsApi extends ScheduledTripsApiService {
  FakeScheduledTripsApi(this.session) : super(session: session);

  final SessionService session;
  final data = <String, List<ScheduledTrip>>{};

  /// Si no és null, totes les peticions fallen amb aquest error.
  ScheduledTripsErrorKind? error;

  /// L'esdeveniment dels trajectes que es desen amb `syncToGoogle`; null si
  /// Google falla.
  String? googleEventId;

  /// Peticions rebudes: `GET`, `POST`, `PATCH` i `DELETE`.
  final calls = <String>[];
  int _nextId = 1;

  List<ScheduledTrip> _trips(String call) {
    calls.add(call);
    if (error case final kind?) throw ScheduledTripsException(kind);
    return data.putIfAbsent(session.userId!, () => []);
  }

  ScheduledTrip _synced(ScheduledTrip trip) =>
      trip.syncToGoogle ? trip.copyWith(googleEventId: googleEventId) : trip;

  int _indexOf(List<ScheduledTrip> trips, String id) {
    final index = trips.indexWhere((trip) => trip.id == id);
    if (index < 0) {
      throw const ScheduledTripsException(ScheduledTripsErrorKind.notFound);
    }
    return index;
  }

  @override
  Future<List<ScheduledTrip>> fetchAll() async => List.of(_trips('GET'));

  @override
  Future<ScheduledTrip> create(ScheduledTrip trip) async {
    final trips = _trips('POST');
    final saved = _synced(trip.copyWith(id: 'srv_${_nextId++}'));
    trips.add(saved);
    return saved;
  }

  @override
  Future<ScheduledTrip> update(ScheduledTrip trip) async {
    final trips = _trips('PATCH');
    return trips[_indexOf(trips, trip.id)] = _synced(trip);
  }

  @override
  Future<void> delete(String id) async {
    final trips = _trips('DELETE');
    trips.removeAt(_indexOf(trips, id));
  }
}

/// Còpia del dispositiu en memòria.
class MemoryScheduledTripsStore implements ScheduledTripsStore {
  final data = <String, List<ScheduledTrip>>{};

  @override
  Future<List<ScheduledTrip>> load(String userId) async =>
      List.of(data[userId] ?? const []);

  @override
  Future<void> save(String userId, List<ScheduledTrip> trips) async =>
      data[userId] = List.of(trips);
}
