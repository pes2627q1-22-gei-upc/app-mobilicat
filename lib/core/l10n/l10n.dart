import 'package:app_mobilicat/core/l10n/translations_en.dart';
import 'package:app_mobilicat/core/l10n/translations_es.dart';
import 'package:flutter/widgets.dart';

/// Idioma actual de l'app i traducció dels textos.
///
/// Els textos s'escriuen en català al codi, dins de [tr]. Si l'idioma triat
/// a Preferències és el castellà o l'anglès, [tr] en retorna la traducció;
/// si encara no n'hi ha, es mostra el català.
abstract final class AppLanguage {
  /// Idiomes disponibles, amb el seu nom (sempre en el mateix idioma).
  static const Map<String, String> names = {
    'ca': 'Català',
    'es': 'Castellano',
    'en': 'English',
  };

  static const String fallback = 'ca';

  static String _code = fallback;

  /// Codi de l'idioma actual: `ca`, `es` o `en`.
  static String get code => _code;

  /// Canvia l'idioma de tota l'app. Totes les pantalles es tornen a pintar
  /// amb el nou idioma, sense perdre on és l'usuari.
  static void set(String code) {
    final next = names.containsKey(code) ? code : fallback;
    if (next == _code) return;
    _code = next;
    _rebuildAll();
  }

  /// Per als tests: canvia l'idioma sense tornar a pintar res.
  @visibleForTesting
  static void setForTesting(String code) {
    assert(names.containsKey(code), 'Idioma desconegut: $code');
    _code = code;
  }

  static Map<String, String>? get _table => switch (_code) {
    'es' => translationsEs,
    'en' => translationsEn,
    _ => null,
  };

  /// Torna a construir tots els widgets: molts textos no depenen de cap
  /// InheritedWidget i no s'actualitzarien sols.
  static void _rebuildAll() {
    final binding = WidgetsBinding.instance;
    void markAll(Element element) {
      element
        ..markNeedsBuild()
        ..visitChildren(markAll);
    }

    final root = binding.rootElement;
    if (root == null) return;
    markAll(root);
  }
}

/// [catalan] traduït a l'idioma actual.
///
/// Els valors que canvien van a [args] i al text com a `{0}`, `{1}`...:
/// `tr('Capacitat: {0}', [station.capacity])`.
String tr(String catalan, [List<Object?> args = const []]) {
  var text = AppLanguage._table?[catalan] ?? catalan;
  for (var i = 0; i < args.length; i++) {
    text = text.replaceAll('{$i}', '${args[i]}');
  }
  return text;
}
