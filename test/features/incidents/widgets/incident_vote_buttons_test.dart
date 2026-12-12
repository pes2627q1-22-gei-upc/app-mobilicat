import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/incidents/model/incident_vote.dart';
import 'package:app_mobilicat/features/incidents/services/incidents_service.dart';
import 'package:app_mobilicat/features/incidents/widgets/incident_vote_buttons.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../moderation/fixtures/moderation_fixture.dart';
import '../../routes/fixtures/session_fixture.dart';

/// Servei fals: recorda els vots i pot fallar o fer esperar.
class _FakeIncidents implements IncidentsService {
  final votes = <(String, IncidentVote?)>[];
  IncidentsException? error;
  IncidentVotes? response;
  Completer<void>? gate;

  @override
  Future<IncidentVotes?> vote(String incidentId, IncidentVote? vote) async {
    votes.add((incidentId, vote));
    await gate?.future;
    if (error != null) throw error!;
    return response;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

IncidentReport _incident({
  bool isMine = false,
  IncidentSource source = IncidentSource.community,
  IncidentVotes? votes,
}) => IncidentReport(
  id: 'inc-1',
  type: IncidentType.delay,
  source: source,
  isMine: isMine,
  votes: votes ?? const IncidentVotes(useful: 2, notUseful: 1),
);

void main() {
  late _FakeIncidents service;

  Future<void> pump(
    WidgetTester tester, {
    IncidentReport? incident,
    SessionService? session,
  }) async {
    service = _FakeIncidents();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IncidentVoteButtons(
            incident: incident ?? _incident(),
            service: service,
            session: session ?? await testSession(),
          ),
        ),
      ),
    );
  }

  testWidgets('mostra els botons amb el recompte', (tester) async {
    await pump(tester);

    expect(find.text('Útil · 2'), findsOneWidget);
    expect(find.text('No útil · 1'), findsOneWidget);
    expect(find.text('La teva incidència'), findsNothing);
  });

  testWidgets('votar es veu a l’instant i s’envia', (tester) async {
    await pump(tester);
    service.gate = Completer<void>();

    await tester.tap(find.byKey(IncidentVoteButtons.usefulKey));
    await tester.pump();

    // Abans que respongui el backend.
    expect(find.text('Útil · 3'), findsOneWidget);
    expect(service.votes.single, ('inc-1', IncidentVote.useful));

    service.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Útil · 3'), findsOneWidget);
  });

  testWidgets('tornar a tocar el mateix botó treu el vot', (tester) async {
    await pump(
      tester,
      incident: _incident(
        votes: const IncidentVotes(useful: 3, myVote: IncidentVote.useful),
      ),
    );

    await tester.tap(find.byKey(IncidentVoteButtons.usefulKey));
    await tester.pumpAndSettle();

    expect(service.votes.single, ('inc-1', null));
    expect(find.text('Útil · 2'), findsOneWidget);
  });

  testWidgets('canviar d’útil a no útil', (tester) async {
    await pump(
      tester,
      incident: _incident(
        votes: const IncidentVotes(useful: 3, myVote: IncidentVote.useful),
      ),
    );

    await tester.tap(find.byKey(IncidentVoteButtons.notUsefulKey));
    await tester.pumpAndSettle();

    expect(service.votes.single, ('inc-1', IncidentVote.notUseful));
    expect(find.text('Útil · 2'), findsOneWidget);
    expect(find.text('No útil · 1'), findsOneWidget);
  });

  testWidgets('fa servir el recompte que torna el backend', (tester) async {
    await pump(tester);
    service.response = const IncidentVotes(
      useful: 10,
      notUseful: 1,
      myVote: IncidentVote.useful,
    );

    await tester.tap(find.byKey(IncidentVoteButtons.usefulKey));
    await tester.pumpAndSettle();

    expect(find.text('Útil · 10'), findsOneWidget);
  });

  testWidgets('si falla, es desfà i ho diu', (tester) async {
    await pump(tester);
    service.error = const IncidentsException(IncidentsErrorKind.server);

    await tester.tap(find.byKey(IncidentVoteButtons.usefulKey));
    await tester.pumpAndSettle();

    expect(find.text('Útil · 2'), findsOneWidget);
    expect(
      find.text('El servidor no respon ara mateix. Torna-ho a provar.'),
      findsOneWidget,
    );
  });

  testWidgets('la incidència pròpia no es pot valorar', (tester) async {
    await pump(tester, incident: _incident(isMine: true));

    expect(find.text('La teva incidència'), findsOneWidget);
    await tester.tap(find.byKey(IncidentVoteButtons.usefulKey));
    await tester.pumpAndSettle();

    expect(service.votes, isEmpty);
    expect(find.text('Útil · 2'), findsOneWidget);
  });

  testWidgets('sense sessió demana iniciar-la', (tester) async {
    await pump(tester, session: await testSession(signedIn: false));

    await tester.tap(find.byKey(IncidentVoteButtons.usefulKey));
    await tester.pumpAndSettle();

    expect(find.text('Inicia sessió per valorar incidències'), findsOneWidget);
    await tester.tap(find.text('Cancel·la'));
    await tester.pumpAndSettle();

    expect(service.votes, isEmpty);
    expect(find.text('Útil · 2'), findsOneWidget);
  });

  testWidgets('sense id (encara no al backend) no surten botons', (
    tester,
  ) async {
    await pump(
      tester,
      incident: const IncidentReport(type: IncidentType.delay),
    );

    expect(find.byKey(IncidentVoteButtons.usefulKey), findsNothing);
  });

  testWidgets('les oficials no es valoren', (tester) async {
    await pump(tester, incident: _incident(source: IncidentSource.official));

    expect(find.byKey(IncidentVoteButtons.usefulKey), findsNothing);
    expect(find.byKey(IncidentVoteButtons.notUsefulKey), findsNothing);
  });

  group('compte bloquejat (US #276)', () {
    late ModerationStore previous;
    setUp(() {
      previous = ModerationStore.instance;
      SharedPreferences.setMockInitialValues({});
    });
    tearDown(() => ModerationStore.instance = previous);

    testWidgets('no vota: explica el bloqueig', (tester) async {
      final moderation = (await tester.runAsync(testModerationStore))!
        ..markBlocked();
      ModerationStore.instance = moderation;
      await pump(tester);

      await tester.tap(find.byKey(IncidentVoteButtons.usefulKey));
      await tester.pumpAndSettle();

      expect(service.votes, isEmpty);
      expect(find.text('El teu compte està bloquejat'), findsOneWidget);
    });

    testWidgets('pot treure el vot que ja tenia', (tester) async {
      final moderation = (await tester.runAsync(testModerationStore))!
        ..markBlocked();
      ModerationStore.instance = moderation;
      await pump(
        tester,
        incident: _incident(
          votes: const IncidentVotes(useful: 2, myVote: IncidentVote.useful),
        ),
      );

      await tester.tap(find.byKey(IncidentVoteButtons.usefulKey));
      await tester.pumpAndSettle();

      expect(service.votes, [('inc-1', null)]);
      expect(find.text('Útil · 1'), findsOneWidget);
    });

    testWidgets('si el servidor diu que està bloquejat, desfà el vot i ho '
        'explica', (tester) async {
      final moderation = (await tester.runAsync(testModerationStore))!;
      ModerationStore.instance = moderation;
      await pump(tester);
      service
        ..error = const IncidentsException(IncidentsErrorKind.accountBlocked)
        ..gate = Completer<void>();

      await tester.tap(find.byKey(IncidentVoteButtons.usefulKey));
      // Com IncidentsService quan rep el 403.
      moderation.markBlocked();
      service.gate!.complete();
      await tester.pumpAndSettle();

      expect(find.text('Útil · 2'), findsOneWidget);
      expect(find.text('El teu compte està bloquejat'), findsOneWidget);
    });
  });
}
