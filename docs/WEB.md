# Running Divvy in Chrome

Android is Divvy's primary platform. Chrome is the secondary one, for
development, UI previews and demonstrations on Windows. This page covers how the
browser build stores data and photos, the files it needs, and what does not work
there.

```bash
flutter pub get
flutter run -d chrome --web-port=5000
```

**Keep the port fixed.** Everything the web build stores lives in the browser's
IndexedDB, which belongs to one *origin* (`http://localhost:5000`). Flutter picks
a random port on every run unless told otherwise, so without `--web-port` each
run opens a different origin with an empty database, and your bills look as if
they vanished. They are still there, under the old port. Clearing the browser's
site data for that origin deletes them for good.

## What is different from Android

| | Android | Chrome |
| --- | --- | --- |
| Database | `sqflite`, a file | `sqflite_common_ffi_web`: SQLite as WebAssembly in a shared worker, stored in IndexedDB |
| Receipt photos | files in the app folder | bytes in IndexedDB (`divvy_receipts`) |
| Reading receipts (OCR) | Google ML Kit | **not available**: items are entered by hand |
| Camera button | the system camera | a file chooser (asks for the camera on devices that have one) |

Everything else is the same code: the screens, the calculation engine, the schema,
the migrations and the repositories. See [ARCHITECTURE.md](ARCHITECTURE.md#platforms)
for how each difference is chosen at compile time.

## The database

sqflite has no browser implementation, and it only sets up its global
`databaseFactory` on Android, iOS and macOS. Anywhere else, using that global
throws:

> Bad state: databaseFactory not initialized ...

so the app never uses the global. It opens the database with a factory chosen at
compile time (`lib/data/database/database_platform.dart`). On the web that is
`databaseFactoryFfiWeb`, which keeps the database in IndexedDB under the name
`divvy.db`.

### The two files it needs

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
`sqflite web worker initialization failed`. That error was also seen once in an
embedded browser preview whose shared workers could not fetch the wasm, while
regular Chrome worked: use regular Chrome.

## Receipt photos

A photo chosen in Chrome has no file, so it is carried as **bytes**:

1. The picker scales it to **at most 2000 pixels wide** at JPEG quality 85, the
   same limits as on Android. This was measured, not assumed: a 3000 x 4000 PNG
   was stored as a 2000 x 2666 JPEG. A photo still over 15 MB after scaling is
   refused with a plain message.
2. It is shown from its bytes (`Image` with a `MemoryImage`), never `Image.file`,
   which throws on the web.
3. When the bill is saved, the bytes go into IndexedDB under
   `receipts/<billId>.jpg`, the same relative key the database stores on Android.
4. Everywhere a saved receipt is shown (the bill's detail, the full-size viewer,
   the thumbnails in Past bills), it is read back from IndexedDB through one image
   provider, and thumbnails are decoded at thumbnail size.

A photo that is missing, corrupted or not an image shows a calm "Couldn't show
this photo" (or a small icon in a thumbnail), and the bill still saves and opens.

Because there is no ML Kit, nothing is read. The photo screen says so and offers
**Continue**, the review opens with an empty list of items and the notice
"Receipts are not read here", and the bill is entered by hand. Nothing is faked.

### Limits worth knowing

- Browsers treat IndexedDB as *best-effort* storage by default and may evict it
  under storage pressure. Divvy does not ask the browser to make it persistent.
  For a demonstration that is fine; it is not somewhere to keep bills you need.
- Only Chrome has been tried. Other browsers are untested.

## Tests

- `test/data/database_platform_test.dart` runs with the normal `flutter test`. It
  checks that the Android path is still sqflite's own global factory, that nothing
  else in `lib/` reaches for that global, and that the web package is imported by
  one file only.
- `test/data/browser_receipt_storage_test.dart` and
  `test/widget/browser_images_test.dart` run the browser's receipt storage and its
  whole photo journey on the VM against `idb_shim`'s in-memory IndexedDB. They prove
  the app's logic, not Chrome's IndexedDB.
- `test/web/web_database_test.dart` opens the real database through the web
  factory. It runs only in a browser: `flutter test --platform chrome test/web`. It
  has **never run**: Flutter's headless Chrome test runner failed to connect on the
  machine this was written on, even for a trivial test. Treat it as unverified.

## What was checked by hand in Chrome

On Windows, in Chrome, with `flutter run -d chrome --web-port=5000`: the app
started and opened its database; a 3000 x 4000 image was uploaded through the
browser's file chooser; it previewed; the bill was entered by hand and saved; after
a page reload the bill was listed with its receipt thumbnail, opened with its
receipt, and the full-size viewer showed it; and the stored photo was measured in
IndexedDB. Separately, after closing Chrome and starting it again, a bill and a
saved person from the previous session were still there. A receipt photo surviving
a full Chrome restart (as opposed to a page reload) was not separately checked.

This says nothing about Android.

## Known risk

`pubspec.lock` pins `sqlite3` 3.5.2, while the setup tool fetched `sqlite3.wasm`
from the 3.6.0 release. The shared worker and the wasm come from the same setup
run, and the app worked in Chrome with them, but a different browser has not been
tried.
