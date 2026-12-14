# Mobilicat App

Frontend de **Mobilicat**, una aplicació de mobilitat per a Catalunya. És una app [Flutter](https://flutter.dev/) per a Android, iOS i web que fa servir l'[API de Mobilicat](https://github.com/pes2627q1-22-gei-upc/api-mobilicat) com a backend.

La versió web es desplega a la VM com un contenidor [nginx](https://nginx.org/) que serveix l'app compilada, amb GitHub Actions i el mateix túnel de Cloudflare que fa servir l'API.

## Índex

- [Requisits](#requisits)
- [Posada en marxa](#posada-en-marxa)
- [Configuració](#configuració)
- [Comandes útils](#comandes-útils)
- [Tests](#tests)
- [Estructura del projecte](#estructura-del-projecte)
- [Enllaços que obren l'app](#enllaços-que-obren-lapp)
- [Desplegament](#desplegament)
- [Estratègia de branques](#estratègia-de-branques)

## Requisits

- **Flutter 3.47.6**. La versió està fixada a `pubspec.yaml` (`environment.flutter`) i la CI fa servir la mateixa. Comprova-ho amb `flutter --version`.
- Per a mòbil: **Android Studio** (SDK i emulador d'Android) i, a macOS, **Xcode** per a iOS. Comprova-ho amb `flutter doctor`.
- **Docker** amb **Docker Compose v2**, només si vols provar la imatge web en local o desplegar a mà. Comprova-ho amb `docker compose version`.
- **Git**.
- L'API en marxa en local (vegeu el [README de l'API](https://github.com/pes2627q1-22-gei-upc/api-mobilicat#readme)).

## Posada en marxa

```bash
cp config/local.example.json config/local.json   # només el primer cop
flutter pub get
flutter run --dart-define-from-file=config/local.json
```

> A Windows PowerShell 5.1 no funciona `&&`: executa les comandes d'una en una, com aquí.

`flutter run` et demana en quin dispositiu vols executar l'app. Per triar-lo directament, afegeix `-d`:

| Comanda                                                                           | On s'executa                                          |
| --------------------------------------------------------------------------------- | ----------------------------------------------------- |
| `flutter run -d chrome --web-port 5173 --dart-define-from-file=config/local.json` | Navegador, a <http://localhost:5173>                  |
| `flutter run -d emulator-5554 --dart-define-from-file=config/local.json`          | Emulador d'Android (`flutter devices` llista els IDs) |
| `flutter run -d windows --dart-define-from-file=config/local.json`                | Escriptori de Windows                                 |

Per defecte, l'app fa servir l'**API desplegada** a `https://api.mobili.cat`, amb dades reals, i no cal aixecar el backend.

- **Android, iOS i escriptori:** funciona directament amb l'API desplegada.
- **Web:** l'API desplegada no accepta peticions des de `http://localhost` (CORS), i el navegador les bloquejarà. Per provar la web en local, fes servir el backend local (vegeu a sota) o demana que s'afegeixi el teu origen al `CORS_ORIGINS` de producció de l'API.

Per fer servir el **backend local**, canvia `API_URL` al teu `config/local.json`:

- **Navegador o escriptori:** `"API_URL": "http://localhost:3000"`. A la web, el port `5173` coincideix amb el `CORS_ORIGINS` per defecte de l'API local; si fas servir un altre port, afegeix-lo al `.env` de l'API.
- **Emulador d'Android:** `localhost` és el mateix emulador, no el teu ordinador. Posa `"API_URL": "http://10.0.2.2:3000"`.
- **Mòbil físic:** fes servir la IP del teu ordinador a la xarxa local (p. ex. `http://192.168.1.20:3000`).

Mentre l'app està en marxa, prem `r` per fer hot reload i `R` per fer hot restart.

## Configuració

La configuració es passa en **temps de compilació** amb `--dart-define` o `--dart-define-from-file`, i el codi la llegeix de `lib/core/config/env.dart`. La plantilla és [`config/local.example.json`](config/local.example.json). El teu `config/local.json` no es puja mai a git.

| Variable  | Per defecte              | Descripció                                                        |
| --------- | ------------------------ | ----------------------------------------------------------------- |
| `API_URL` | `https://api.mobili.cat` | URL base de l'API, sense barra final. Es llegeix amb `Env.apiUrl` |

- La URL del backend es llegeix sempre de `Env.apiUrl`: no l'escriguis mai directament al codi.
- Com que el valor queda dins de l'app compilada, si el canvies has de tornar a compilar (o a fer `flutter run`). No n'hi ha prou amb reiniciar el contenidor.
- No hi posis secrets: tot el que es passa amb `--dart-define` acaba dins del JavaScript o de l'APK, i qualsevol el pot llegir.

## Comandes útils

| Comanda                                                                 | Què fa                                                                                  |
| ----------------------------------------------------------------------- | --------------------------------------------------------------------------------------- |
| `flutter pub get`                                                       | Instal·la les dependències                                                              |
| `flutter run --dart-define-from-file=config/local.json`                 | Executa l'app amb recàrrega en calent                                                   |
| `flutter devices`                                                       | Llista els dispositius i emuladors disponibles                                          |
| `dart format .`                                                         | Formata tot el codi                                                                     |
| `dart format --output=none --set-exit-if-changed .`                     | Comprova el format sense modificar res (per a la CI)                                    |
| `flutter analyze`                                                       | Passa l'analitzador ([very_good_analysis](https://pub.dev/packages/very_good_analysis)) |
| `flutter test`                                                          | Executa els tests                                                                       |
| `flutter build web --release --dart-define-from-file=config/local.json` | Compila la versió web a `build/web/`                                                    |
| `flutter build apk --release --dart-define=API_URL=<url>`               | Compila l'APK d'Android a `build/app/outputs/flutter-apk/`                              |

## Tests

```bash
flutter test               # tots els tests
flutter test test/core     # només els d'una carpeta
flutter test --coverage    # amb informe de cobertura (coverage/lcov.info)
```

Els tests van a `test/` i reprodueixen l'estructura de `lib/`: el test de `lib/core/config/env.dart` va a `test/core/config/env_test.dart`.

## Estructura del projecte

```text
lib/
├── main.dart                  # punt d'entrada: arrenca l'app
├── core/                      # codi compartit: config, xarxa, tema
│   └── config/env.dart        # llegeix API_URL (Env.apiUrl)
└── features/<èpica>/          # una carpeta per èpica
test/                          # tests, amb la mateixa estructura que lib/
config/local.example.json      # plantilla de configuració local
web/                           # index.html, manifest i icones de la versió web
android/, ios/                 # projectes natius
Dockerfile                     # imatge nginx que serveix build/web
nginx.conf                     # configuració de nginx
docker-compose.yml             # servei web (port 8081)
docker-compose.prod.yml        # afegeix la xarxa mobilicat per al túnel de Cloudflare
.github/workflows/deploy.yml   # compila i desplega la web en fer push a main
```

## Enllaços que obren l'app

El correu per recuperar la contrasenya porta un enllaç a `https://mobili.cat/reset-password?token=...`. A Android obre l'app; a la resta de dispositius, la versió web. La seva pantalla és a `lib/core/navigation/app_links.dart`. Els enllaços compartits de parades, rutes i incidències funcionen igual i són a `lib/features/share/model/shared_link.dart`.

Android només obre l'app directament si pot comprovar que el domini és nostre ([App Links](https://developer.android.com/training/app-links)). Ho fa en instal·lar-la, amb `web/.well-known/assetlinks.json`, que conté el SHA-256 del certificat de la clau de **release**. Per tant:

- Amb l'APK de Firebase App Distribution funciona quan la web ja està desplegada amb aquest fitxer. Si es canvia la clau de release, cal actualitzar-lo (`apksigner verify --print-certs app-release.apk`).
- Amb un APK de debug l'enllaç obre la web. Per provar-lo a l'app:

  ```bash
  adb shell "am start -a android.intent.action.VIEW -d 'https://mobili.cat/reset-password?token=prova' -p cat.mobili.app"
  ```

Per obrir un enllaç nou amb l'app cal afegir-lo a un d'aquests dos fitxers i posar un altre `<data android:path="..."/>` a `AndroidManifest.xml`.

## Desplegament

Només es desplega la **versió web**. Les apps d'Android i iOS es compilen a mà (vegeu [Comandes útils](#comandes-útils)).

### Com funciona

```text
push a main ──▶ build (ubuntu-latest)                   ──▶ deploy (runner de la VM)
                flutter build web                            descarrega build/web
                --dart-define=API_URL=${{ vars.API_URL }}    docker compose up -d --build
                puja build/web com a artefacte               docker image prune -f
```

1. **`build`**: un runner de GitHub compila l'app amb `flutter build web --release`. La versió de Flutter es llegeix de `pubspec.yaml` i `API_URL` de la variable del repositori `API_URL`. El resultat (`build/web`) es puja com a artefacte.
2. **`deploy`**: el runner _self-hosted_ de la VM (etiquetes `self-hosted` i `frontend`) descarrega l'artefacte i aixeca el contenidor amb `docker-compose.yml` + `docker-compose.prod.yml`. Després esborra les imatges antigues.

Detalls de la imatge:

- El `Dockerfile` **no compila Flutter**: copia una carpeta `build/web` que ja ha d'existir a `nginx:alpine`. Per això el `.dockerignore` només deixa passar `build/web` i `nginx.conf`.
- `nginx.conf` reenvia a `index.html` totes les rutes que no són un fitxer, perquè les rutes de l'app (p. ex. `/rutes/123`) funcionin en recarregar la pàgina.
- A producció, `docker-compose.prod.yml` connecta el contenidor a la xarxa Docker externa `mobilicat` (la mateixa que l'API i `cloudflared`) amb l'àlies `mobilicat-frontend`. Així el túnel de Cloudflare hi arriba a `http://mobilicat-frontend:80`.
- El contenidor també publica el port `8081` de la VM (`WEB_PORT`).
- El workflow fa servir `concurrency: deploy-web`: si es fan dos push seguits, els desplegaments no se solapen.

### Configuració inicial (només el primer cop)

1. **Xarxa Docker.** A la VM ha d'existir la xarxa `mobilicat`. Si ja has desplegat l'API, ja hi és. Si no:

   ```bash
   docker network create mobilicat
   ```

2. **Runner self-hosted.** A GitHub, **Settings → Actions → Runners → New self-hosted runner**, i segueix les instruccions a la VM. Quan el `config.sh` et demani etiquetes addicionals, posa-hi `frontend` (el job `deploy` fa servir `runs-on: [self-hosted, frontend]`). L'usuari del runner ha de poder executar `docker` (ha d'estar al grup `docker`). Instal·la'l com a servei (`sudo ./svc.sh install` i `sudo ./svc.sh start`) perquè arrenqui sol amb la VM.

   > Si el runner té unes altres etiquetes, canvia el `runs-on` del job `deploy` a `.github/workflows/deploy.yml`.

3. **Variable `API_URL`.** A **Settings → Secrets and variables → Actions → Variables**, crea la variable de repositori `API_URL` amb la URL pública de l'API (p. ex. `https://api.mobili.cat`), o puja-la amb `gh variable set -f config/prod.env` (els valors de producció són a [`config/prod.env`](config/prod.env)). És una variable i no un secret perquè acaba dins del JavaScript públic de l'app. Si no la defineixes, l'app es compila amb una URL buida i no podrà parlar amb l'API.

4. **Túnel de Cloudflare.** Al panell de Cloudflare Zero Trust, al túnel de l'API (**Networks → Tunnels → el túnel → Public Hostname**), afegeix un hostname per al frontend (p. ex. `mobili.cat`) amb el servei `http://mobilicat-frontend:80`.

5. **CORS de l'API.** Afegeix l'origen del frontend (p. ex. `https://mobili.cat`) al `CORS_ORIGINS` del `.env` de producció de l'API i torna-la a desplegar. Si no, el navegador bloquejarà les peticions de l'app.

### Desplegar

- **Automàtic:** cada push a `main` (és a dir, cada PR fusionada de `development` a `main`) compila i desplega la web.
- **A mà des de GitHub:** **Actions → Deploy web → Run workflow**, sobre la branca `main`.

Per seguir el desplegament, obre l'execució a la pestanya **Actions**.

### Desplegar sense GitHub Actions

Des de l'arrel del repositori a la VM (cal tenir-hi Flutter 3.47.6):

```bash
flutter build web --release --dart-define=API_URL=https://api.mobili.cat
docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d --build
```

Si la VM no té Flutter, compila a un altre ordinador i copia la carpeta `build/web` a l'arrel del repositori de la VM abans del `docker compose`.

### Provar la imatge en local

Per comprovar la imatge de producció abans de pujar-la:

```bash
flutter build web --release --dart-define-from-file=config/local.json
docker compose up --build
```

L'app queda a <http://localhost:8081>. Per fer servir un altre port, defineix `WEB_PORT` (p. ex. `WEB_PORT=9000 docker compose up --build`). Si vols fer peticions a l'API local, afegeix aquest origen al `CORS_ORIGINS` de l'API.

### Comandes útils a la VM

Des de la carpeta del repositori on treballa el runner (o on hagis desplegat a mà):

| Comanda                                                                       | Què fa                        |
| ----------------------------------------------------------------------------- | ----------------------------- |
| `docker compose -f docker-compose.yml -f docker-compose.prod.yml ps`          | Mostra l'estat del contenidor |
| `docker compose -f docker-compose.yml -f docker-compose.prod.yml logs -f web` | Mostra els logs de nginx      |
| `docker compose -f docker-compose.yml -f docker-compose.prod.yml restart web` | Reinicia el contenidor        |
| `docker compose -f docker-compose.yml -f docker-compose.prod.yml down`        | Atura i esborra el contenidor |

## Estratègia de branques

```text
feature/*  ──PR──▶  development  ──PR──▶  main  ──▶  desplegament
```

- **`main`**: el codi desplegat. Només rep canvis per PR des de `development`, i cada push hi desplega la web.
- **`development`**: la branca d'integració. Totes les funcionalitats s'hi fusionen abans de passar a `main`.
- **`feature/*`**: una branca per a cada història de Taiga, creada a partir de `development`, amb el format `feature/<id-taiga>-descripcio`. Per exemple, `feature/TG-12-pantalla-inici`.

Normes:

1. No es fa mai push directe a `development` ni a `main`: tots els canvis hi entren amb una **Pull Request**.
2. Cada PR ha de referenciar la història de Taiga amb **`US-XX`** (al títol i al nom de la branca), per exemple: `US-12: Pantalla d'inici`.
3. Abans d'obrir la PR, comprova que passa tot:

   ```bash
   dart format .
   flutter analyze
   flutter test
   ```

4. Manté la branca al dia amb `development` i resol els conflictes abans de fusionar.

