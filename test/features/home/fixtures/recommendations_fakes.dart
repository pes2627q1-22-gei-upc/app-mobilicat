import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/model/mobility_recommendation.dart';
import 'package:app_mobilicat/features/home/services/recommendation_dismissals_store.dart';
import 'package:app_mobilicat/features/home/services/recommendations_api_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:app_mobilicat/features/settings/model/user_settings.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../routes/fixtures/scheduled_trips_fixture.dart';

/// Backend de recomanacions de prova, sense xarxa.
class FakeRecommendationsApi extends RecommendationsApiService {
  /// El que respon cada petició.
  List<MobilityRecommendation> result = [];

  /// Peticions rebudes.
  int calls = 0;

  /// Si no és null, les peticions esperen que es completi.
  Completer<void>? gate;

  @override
  Future<List<MobilityRecommendation>> fetch() async {
    calls++;
    final result = List.of(this.result);
    await gate?.future;
    return result;
  }

  @override
  void dispose() {}
}

/// Preferències de prova: només es pot canviar l'opció de recomanacions, i
/// sense llegir ni desar res al dispositiu.
class FakeSettings extends SettingsViewModel {
  FakeSettings({bool recommendationsEnabled = true})
    : _fake = UserSettings(recommendationsEnabled: recommendationsEnabled);

  UserSettings _fake;

  @override
  UserSettings get settings => _fake;

  void setRecommendations({required bool enabled}) {
    _fake = _fake.copyWith(recommendationsEnabled: enabled);
    notifyListeners();
  }
}

/// Trajectes programats de prova, en memòria i sense cap trajecte.
ScheduledTripsService emptyTrips(SessionService session) {
  final service = ScheduledTripsService(
    session: session,
    api: FakeScheduledTripsApi(session),
    store: MemoryScheduledTripsStore(),
  );
  addTearDown(service.dispose);
  return service;
}

/// Recomanacions descartades en memòria, sense SharedPreferences.
class MemoryDismissals extends RecommendationDismissalsStore {
  final data = <String, List<String>>{};

  @override
  Future<List<String>> load(String userId) async => data[userId] ?? const [];

  @override
  Future<List<String>> add(String userId, String id) async =>
      data[userId] = [...?data[userId], id];
}
