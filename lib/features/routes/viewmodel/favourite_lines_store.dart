import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:app_mobilicat/features/routes/services/favourite_lines_local_storage.dart';
import 'package:flutter/foundation.dart';

/// Línies desades de l'usuari. Viuen al dispositiu (l'API no té línies
/// desades), una llista per compte, i cal haver iniciat sessió, igual que amb
/// les parades. En tancar sessió no s'esborra res: simplement deixen de
/// mostrar-se i tornen en entrar de nou amb el mateix compte.
class FavouriteLinesStore extends ChangeNotifier {
  FavouriteLinesStore({
    FavouriteLinesLocalStorage? storage,
    SessionService? session,
  }) : _storage = storage ?? const FavouriteLinesLocalStorage(),
       _session = session ?? SessionService.instance {
    _activeUserId = _session.userId;
    _session.addListener(_onSessionChanged);
  }

  /// Instància de l'app. Es pot substituir als tests.
  static FavouriteLinesStore instance = FavouriteLinesStore();

  final FavouriteLinesLocalStorage _storage;
  final SessionService _session;

  /// Compte al qual pertanyen les llistes de memòria.
  String? _activeUserId;

  /// Canvia amb cada canvi de compte: el que acaba després d'un canvi ja no
  /// és del compte actual i es descarta.
  int _generation = 0;

  bool _loaded = false;
  bool _loadFailed = false;
  Future<void>? _loading;

  /// Final de la cua d'escriptures: cada canvi espera l'anterior.
  Future<void> _writeQueue = Future.value();

  /// El que hi ha escrit al dispositiu; la base de cada nova escriptura.
  List<FavouriteLine> _committed = [];

  /// El que es mostra: [_committed] més els canvis que encara s'estan desant.
  List<FavouriteLine> _lines = [];

  /// Línies que s'estan desant o traient (per desactivar el botó).
  final Set<String> _pending = {};

  /// Les llistes de memòria només es mostren si són del compte actual.
  bool get _visible =>
      _session.isSignedIn &&
      _activeUserId != null &&
      _activeUserId == _session.userId;

  /// Línies desades; buit si no hi ha sessió.
  List<FavouriteLine> get lines =>
      List.unmodifiable(_visible ? _lines : const []);

  /// L'última lectura ha fallat (no és el mateix que no tenir línies).
  bool get loadFailed => _visible && _loadFailed;

  bool isFavourite(String agencyId, String routeId) =>
      _visible &&
      _lines.any((line) => line.key == FavouriteLine.keyOf(agencyId, routeId));

  bool isPending(String agencyId, String routeId) =>
      _visible && _pending.contains(FavouriteLine.keyOf(agencyId, routeId));

  /// Si el compte ha canviat, descarta les llistes de memòria (les del disc
  /// no es toquen). Retorna si hi ha hagut canvi.
  bool _syncUser() {
    final userId = _session.userId;
    if (userId == _activeUserId) return false;
    _activeUserId = userId;
    _generation++;
    _loaded = false;
    _loadFailed = false;
    _loading = null;
    _committed = [];
    _lines = [];
    _pending.clear();
    return true;
  }

  void _onSessionChanged() {
    _syncUser();
    notifyListeners();
    if (_session.isSignedIn) unawaited(load());
  }

  /// Carrega les línies del compte actual una sola vegada; les crides
  /// concurrents comparteixen la mateixa càrrega. Si falla, es pot tornar a
  /// provar. Sense compte no llegeix res.
  Future<void> load() {
    _syncUser();
    if (_loaded || _activeUserId == null) return Future.value();

    final pending = _loading;
    if (pending != null) return pending;

    final load = _doLoad(_activeUserId!, _generation);
    _loading = load;
    return load.whenComplete(() {
      if (identical(_loading, load)) _loading = null;
    });
  }

  Future<void> _doLoad(String userId, int generation) async {
    try {
      final loaded = await _storage.load(userId);
      // Mentrestant s'ha canviat de compte: aquestes línies no són d'ara.
      if (generation != _generation) return;
      _committed = loaded;
      _lines = List.of(loaded);
      _loaded = true;
      _loadFailed = false;
      notifyListeners();
    } on Object catch (error) {
      debugPrint('No s’han pogut carregar les línies desades: $error');
      if (generation == _generation) {
        _loadFailed = true;
        notifyListeners();
      }
    }
  }

  /// Desa la línia si no ho està, o la treu si ja ho està. El canvi es veu
  /// d'immediat i es desfà si l'escriptura falla. Retorna el missatge per a
  /// l'usuari.
  Future<String> toggle(FavouriteLine line) async {
    final failure = tr('No s’ha pogut desar el canvi. Torna-ho a provar.');
    if (!_session.isSignedIn) return tr('Inicia sessió per desar línies.');

    _syncUser();
    final userId = _activeUserId;
    // Sense saber de quin compte és, no es llegeix ni s'escriu res.
    if (userId == null) return failure;

    final key = line.key;
    if (_pending.contains(key)) return tr('Un moment…');

    final generation = _generation;
    _pending.add(key);
    notifyListeners();
    try {
      // Sense la llista llegida no es pot escriure: se sobreescriuria el que
      // hi hagi desat amb una llista gairebé buida.
      await load();
      if (generation != _generation || !_loaded) return failure;

      final index = _lines.indexWhere((saved) => saved.key == key);
      final wasSaved = index != -1;
      final removed = wasSaved ? _lines[index] : null;
      _lines = wasSaved
          ? [
              for (final saved in _lines)
                if (saved.key != key) saved,
            ]
          : [line, ..._lines];
      notifyListeners();

      try {
        await _enqueue(() async {
          // Si ja s'ha canviat de compte, la base és el que hi ha al disc
          // d'aquell compte: l'escriptura va a la seva llista.
          final base = generation == _generation
              ? _committed
              : await _storage.load(userId);
          final next = wasSaved
              ? [
                  for (final saved in base)
                    if (saved.key != key) saved,
                ]
              : [line, ...base.where((saved) => saved.key != key)];
          await _storage.save(userId, next);
          if (generation == _generation) _committed = next;
        });
      } on Object catch (error) {
        debugPrint('No s’ha pogut desar la línia: $error');
        if (generation == _generation) {
          // Es desfà només aquest canvi, sense tocar els d'altres línies.
          final others = [
            for (final saved in _lines)
              if (saved.key != key) saved,
          ];
          if (removed != null) {
            others.insert(index.clamp(0, others.length), removed);
          }
          _lines = others;
        }
        return failure;
      }

      return wasSaved
          ? tr('Línia treta de les desades.')
          : tr('Línia desada en aquest dispositiu.');
    } finally {
      if (generation == _generation) _pending.remove(key);
      notifyListeners();
    }
  }

  /// Executa les escriptures d'una en una: cada una parteix del que ha deixat
  /// l'anterior, i així no es trepitgen.
  Future<void> _enqueue(Future<void> Function() action) {
    final result = _writeQueue.then((_) => action());
    _writeQueue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    super.dispose();
  }
}
