# Running Divvy in a browser

Divvy is built for phones, but it also runs in Chrome, which is the quickest way
to look at the screens during development. This page covers how the web build
stores data, the files it needs, and what does not work there.

```bash
flutter pub get
flutter run -d chrome --web-port=5000
```

**Keep the port fixed.** The web database lives in the browser's IndexedDB, which
belongs to one *origin* (`http://localhost:5000`). Flutter picks a random port on
every run unless told otherwise, so without `--web-port` each run opens a
different origin with an empty database, and your bills look as if they vanished.
They are still there, under the old port.

## How the database works on the web

On a phone Divvy uses `sqflite`, the platform plugin. sqflite has no browser
implementation, and it only sets up its global `databaseFactory` on Android, iOS
and macOS. Anywhere else, using that global throws:

> Bad state: databaseFactory not initialized ...

so the app never uses the global. It opens the database with a factory chosen at
compile time (`lib/data/database/database_platform.dart`):

| Build | Factory | Stored in |
| ----- | ------- | --------- |
| iOS, Android | `sqflite`'s own, unchanged | `divvy.db` in the app's databases folder |
| Web | `sqflite_common_ffi_web` | IndexedDB, under the name `divvy.db` |

The web package is imported only by `database_platform_web.dart`, so a phone
build never includes it. The schema, migrations, repositories and transactions
are the same code on both: the web factory is a different driver for the same
SQLite.

On the web, SQLite is compiled to WebAssembly and runs in a shared worker.

## The two files it needs

Both live in `web/` and are committed, because the app cannot start without them:

| File | What it is |
| ---- | ---------- |
| `web/sqlite3.wasm` | SQLite compiled to WebAssembly |
| `web/sqflite_sw.js` | the shared worker that loads it and talks to IndexedDB |

They come from the package's setup tool, not from hand-editing:

```bash
dart run sqflite_common_ffi_web:setup
```

**Run it again whenever `sqflite_common_ffi_web` or `sqlite3` changes version**
(`flutter pub upgrade`, a new lockfile), and commit the result. The tool downloads
`sqlite3.wasm` from the `sqlite3.dart` GitHub releases and builds the worker, so it
needs network access. The wasm and the worker must come from the same run.

If the files are missing or stale, the app shows "Divvy couldn't start" with
`sqflite web worker initialization failed`.

## What does not work on the web

- **Receipt photos.** Camera and gallery, ML Kit text recognition and photo
  storage are phone-only: ML Kit has no web version, and a browser has no app
  folder to keep files in. Use **Enter details manually**. Saving a bill that has a
  photo fails with a clear message and writes nothing. (The Take photo and Upload
  buttons are still shown on the web and will not work; hiding them is not done.)
- **Portrait lock** and other phone behaviour: the layout is a phone layout in a
  wide window.

## Tests

- `test/data/database_platform_test.dart` runs with the normal `flutter test`. It
  checks that the phone path is still sqflite's own global factory, that nothing
  else in `lib/` reaches for that global, and that the web package is imported by
  one file only. It cannot vouch for the browser.
- `test/web/web_database_test.dart` opens the real database through the web
  factory, saves and reads a bill, and checks a failed save leaves nothing behind.
  It runs only in a browser: `flutter test --platform chrome test/web`. It was
  written but **has not been run**: Flutter's headless Chrome test runner failed to
  connect on the machine it was written on, even for a trivial test. Treat it as
  unverified until it has been run.

The web build itself was checked by hand in Chrome: it starts, shows the seeded
account holder, and a bill entered by hand was saved and was still listed after a
full page reload. None of this says anything about iOS.

## Known risk

`pubspec.lock` pins `sqlite3` 3.5.2, while the setup tool fetched `sqlite3.wasm`
from the 3.6.0 release. The shared worker and the wasm come from the same setup
run, and the app worked in Chrome with them, but a different browser, or a
different way of running the web build, has not been tried.
