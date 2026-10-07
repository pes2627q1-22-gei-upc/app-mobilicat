# Mobilicat Frontend

App Flutter (Android, iOS i web) per planificar desplaçaments en transport públic a Catalunya.
El backend és un repositori separat: <url>.

## Ordres
- Primer cop: copiar `config/local.example.json` a `config/local.json` (no es puja al repositori).
- Executar: `flutter run --dart-define-from-file=config/local.json`
- Abans de donar una tasca per acabada: `dart format .`, `flutter analyze` i `flutter test` han de passar.

## Estructura
- `lib/core/`: config, xarxa, tema.
- `lib/features/<èpica>/`: una carpeta per èpica.
- Els tests van a `test/` i reprodueixen l'estructura de `lib/`.

## Convencions
- La URL del backend es llegeix sempre de `Env.apiUrl`; no s'escriu mai directament al codi.
- Des de l'emulador d'Android, el backend local és a `10.0.2.2`.
- Branques: `feature/<id-taiga>-descripcio`, amb PR cap a `development`.
- Textos de la interfície en català.