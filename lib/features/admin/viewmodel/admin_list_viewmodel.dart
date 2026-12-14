import 'package:app_mobilicat/features/admin/model/admin_models.dart';
import 'package:app_mobilicat/features/admin/services/admin_api_service.dart';
import 'package:flutter/foundation.dart';

/// Demana la pàgina [page] d'una llista (la primera és la 1).
typedef AdminPageLoader<T> = Future<AdminPage<T>> Function(int page);

/// Una llista del panell, per pàgines. La fan servir totes les seccions;
/// els filtres són de cada pantalla, que en canviar-los crida [reset].
class AdminListViewModel<T> extends ChangeNotifier {
  AdminListViewModel(this._load);

  AdminPageLoader<T> _load;

  List<T> _items = const [];
  int _total = 0;
  int _page = 1;
  bool _loading = false;
  String? _errorMessage;
  bool _disposed = false;

  // Només compta l'última petició: en canviar ràpid de filtre, les respostes
  // anteriors poden arribar més tard.
  int _version = 0;

  List<T> get items => _items;
  int get total => _total;
  int get page => _page;
  int get pageCount =>
      _total == 0 ? 1 : (_total / AdminApiService.pageSize).ceil();
  bool get isLoading => _loading;

  /// Per què no s'ha pogut carregar la llista.
  String? get errorMessage => _errorMessage;

  /// Torna a començar, amb uns altres filtres.
  Future<void> reset(AdminPageLoader<T> load) {
    _load = load;
    _items = const [];
    _total = 0;
    return goTo(1);
  }

  /// Torna a demanar la pàgina que es veu, sense amagar-la mentrestant.
  Future<void> refresh() => goTo(_page);

  Future<void> goTo(int page) async {
    final version = ++_version;
    _loading = true;
    _errorMessage = null;
    _notify();
    try {
      var target = page;
      var result = await _load(target);
      if (version != _version) return;
      // S'ha resolt l'últim element de l'última pàgina: es va a l'anterior.
      if (result.items.isEmpty && result.total > 0 && target > 1) {
        target = (result.total / AdminApiService.pageSize).ceil();
        result = await _load(target);
        if (version != _version) return;
      }
      _items = result.items;
      _total = result.total;
      _page = target;
    } on AdminException catch (error) {
      if (version != _version) return;
      _errorMessage = error.message;
    }
    _loading = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _version++;
    super.dispose();
  }
}
