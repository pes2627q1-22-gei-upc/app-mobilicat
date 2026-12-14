import 'package:flutter/foundation.dart';

/// Valoració d'una incidència d'un altre usuari (US #261).
enum IncidentVote {
  useful('USEFUL'),
  notUseful('NOT_USEFUL');

  IncidentVote(this.apiValue);

  /// Valor que espera el backend.
  final String apiValue;

  static IncidentVote? fromApi(Object? raw) {
    final value = raw?.toString().trim().toUpperCase();
    for (final vote in values) {
      if (vote.apiValue == value) return vote;
    }
    return null;
  }
}

/// Recompte de valoracions d'una incidència i el vot de l'usuari actual.
@immutable
class IncidentVotes {
  const IncidentVotes({this.useful = 0, this.notUseful = 0, this.myVote});

  /// Llegeix els vots d'una incidència de `GET /incidents` o la resposta
  /// de `PUT|DELETE /incidents/{id}/vote`. Accepta els camps dins de
  /// `votes` o al mateix nivell, en snake_case o camelCase.
  factory IncidentVotes.fromJson(Map<String, dynamic> json) {
    final nested = json['votes'];
    final votes = nested is Map ? Map<String, dynamic>.from(nested) : json;

    return IncidentVotes(
      useful: _count(votes['useful']),
      notUseful: _count(votes['not_useful'] ?? votes['notUseful']),
      myVote: IncidentVote.fromApi(
        votes['my_vote'] ??
            votes['myVote'] ??
            json['my_vote'] ??
            json['myVote'],
      ),
    );
  }

  final int useful;
  final int notUseful;

  /// Vot de l'usuari que ha iniciat sessió; null si no n'ha fet cap.
  final IncidentVote? myVote;

  /// Els vots després que l'usuari voti [vote] (o el tregui, amb null).
  IncidentVotes withMyVote(IncidentVote? vote) {
    var useful = this.useful;
    var notUseful = this.notUseful;

    if (myVote == IncidentVote.useful) useful--;
    if (myVote == IncidentVote.notUseful) notUseful--;
    if (vote == IncidentVote.useful) useful++;
    if (vote == IncidentVote.notUseful) notUseful++;

    return IncidentVotes(
      useful: useful < 0 ? 0 : useful,
      notUseful: notUseful < 0 ? 0 : notUseful,
      myVote: vote,
    );
  }

  static int _count(Object? raw) => raw is num && raw > 0 ? raw.toInt() : 0;

  @override
  bool operator ==(Object other) =>
      other is IncidentVotes &&
      other.useful == useful &&
      other.notUseful == notUseful &&
      other.myVote == myVote;

  @override
  int get hashCode => Object.hash(useful, notUseful, myVote);

  @override
  String toString() =>
      'IncidentVotes(useful: $useful, notUseful: $notUseful, '
      'myVote: $myVote)';
}
