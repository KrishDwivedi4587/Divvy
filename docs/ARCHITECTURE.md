# Architecture

Divvy is a Flutter app that works entirely on the device: no backend, no
accounts, nothing uploaded. It targets **Android** (the primary platform, tested
against a Samsung Galaxy Note 9) and **Chrome** (for development, previews and
demonstrations). This document describes how it is put together and why. It
describes what exists in the repository; the calculation rules are in
[CALCULATION_ENGINE.md](CALCULATION_ENGINE.md), the receipt pipeline in
[RECEIPT_OCR.md](RECEIPT_OCR.md), the browser build in [WEB.md](WEB.md) and
running on a phone in [ANDROID.md](ANDROID.md).

## Principles

1. **The money rules are pure Dart.** Everything that decides what a person owes
   lives in `domain/` folders with no Flutter, database or UI imports. A test
   (`test/unit/architecture/layering_test.dart`) fails if that changes. It means
   the part that must be provably right can be proven on a laptop with no phone.
2. **Dependencies point inward.** Screens depend on state, state on repositories,
   repositories on the domain. The domain depends on nothing.
3. **Platform code is behind an interface.** The camera, the text recogniser and
   receipt storage are each an interface in the domain. Where Android and Chrome
   differ, each has its own implementation in `data/`, chosen at compile time by
   a conditional import (see [Platforms](#platforms)). Tests supply fakes, so no
   test needs a device.
4. **Nothing is faked.** There is no demo data in the product. An empty database
   shows empty states.

## Technology

| Concern             | Choice                                                         |
| ------------------- | -------------------------------------------------------------- |
| Framework           | Flutter 3.47 / Dart 3.13, Material 3 with a custom theme       |
| Navigation          | `go_router` 18 (`StatefulShellRoute` for the tabs)             |
| State management    | `flutter_riverpod` 3 (`Notifier`, `AsyncNotifier`, families)   |
| Camera and gallery  | `image_picker` 1.2 (Android and browser)                       |
| OCR                 | `google_mlkit_text_recognition` 0.17 (Android only, on-device) |
| Database            | SQLite: `sqflite` 2.4 (Android), `sqflite_common_ffi_web` (Chrome) |
| Receipt photos      | files via `path_provider` (Android), IndexedDB via `idb_shim` (Chrome) |
| Formatting, ids     | `intl`, `uuid`, `path`                                         |
| Tests               | `flutter_test`, `sqflite_common_ffi` (dev)                     |

`sqflite_common_ffi` is a dev dependency only: it lets the real SQLite run on a
development machine so the repositories are tested for real rather than mocked.
Exact versions are pinned by `pubspec.lock`. No code generation is used, so there
is no `build_runner` step.

## Directory structure

```
lib/
  main.dart                 opens the database, runs the app
  app/
    app.dart                MaterialApp.router, theme mode, status bar style
    router/                 route table, route constants, navigation helpers
    shell/                  the tab frame and bottom bar
    theme/                  colour roles and the Material 3 theme
  core/
    constants/              spacing and radii, app info
    errors/                 DomainError
    utils/                  currency formatting, dates, decimal input, ids
    widgets/                shared widgets (button, card, avatar, notice, ...)
  data/
    database/               schema, migrations, AppDatabase, platform factory
    repositories/           SQLite repositories, receipt storage (file, browser)
  features/
    bills/                  the engine, the draft, saving, detail, the create flow
      domain/engine/        money, split, apportion, settle (pure Dart)
      domain/models/        Bill, Settlement, BillRecord (pure Dart)
      application/          draft notifier, BillService
      presentation/         create/ (5 steps) and detail/
    receipt_scanning/       recognition, the parser, photo capture, image widgets
    people/                 saved people and the rules for names
    history/                bill list rows, search and filters
    home/                   the home screen
    account/                settings, privacy, about
  shared/providers/         wiring: repositories, services, data providers
test/                       unit, data, widget tests and fixtures
test/web/                   browser-only tests (flutter test --platform chrome)
tool/                       generate_app_icons.dart (Android launcher icons)
android/                    the Android project
web/                        index.html, manifest, sqlite3.wasm, sqflite_sw.js
```

Each feature that has logic is split into `domain` (pure), `application` (state
and use cases), `data` (plugins) and `presentation` (screens), but only where a
layer has something in it. No empty folders exist for symmetry.

## Navigation

`lib/app/router/app_router.dart` defines every route; `routes.dart` holds the
paths as constants so no screen writes a path string.

- Four tabs, **Home, Bills, People, Account**, sit in a
  `StatefulShellRoute.indexedStack`. Each tab keeps its own navigation history,
  and tapping the active tab returns it to its first screen.
- The centre **New** button is an action, not a tab: it starts a bill and opens
  `/create` on the root navigator, covering the tab bar.
- The Create Bill flow is five nested routes (`/create`, `preview`, `review`,
  `people`, `split`, `summary`). State lives in a provider, not in the route, so
  going back never loses what was entered.
- A bill (`/bills/:billId`) and a person (`/people/:personId`) are root routes,
  reachable from Home, the lists and each other.
- After saving, the app goes to Bills and pushes the saved bill on top, so Back
  returns to the list. An unknown address shows a "Page not found" screen with a
  way home.

## State management

Riverpod, without code generation. Three kinds of provider:

- **Infrastructure** (`shared/providers/app_providers.dart`): the database, the
  receipt storage, the clock and id generator, the repositories, `BillService`, the
  photo source, the text recogniser and the parser. `main` overrides the database
  and the receipt storage with the real ones for the platform; tests override
  everything.
- **Data** (`shared/providers/data_providers.dart`): the people, bills, balances,
  settings, recent activity and per-bill/per-person lookups. Every one of them
  watches a single **data revision** counter. Any write (`BillActions`,
  `PeopleActions`) bumps it, so one save refreshes Home, History, the balances and
  every open page. No screen refreshes anything by hand.
- **Flow state**: `billDraftProvider` is the bill being built (a `BillDraft`),
  `scanProvider` is the state of reading a photo, and `photoCaptureProvider` is
  camera/gallery busy and problem state.

`ProviderScope` is created with `retry` disabled. Riverpod 3 retries a failed
provider by default, which for a local database error would hide the problem
behind endless re-reads.

## The Create Bill flow

```
Source ──► Preview ──► Review ──► People ──► Split ──► Summary ──► save
(camera,   (read       (check    (add,       (equal,   (final       (BillService)
 gallery,   automatic-  items,    saved       by item,  numbers)
 manual)    ally)       totals)   people)     amounts)
```

A chosen photo is **read automatically**: the Preview screen shows it with a
scanning sweep and moves to Review when the text has been read and parsed, so
the usual path needs no tap and no typed total. The Account preference "Read
receipts automatically" turns this off, and retake, replace and "Read again"
stay available. [RECEIPT_OCR.md](RECEIPT_OCR.md) has the details, including how
the receipt's printed total is chosen, compared with the items, and corrected.

Every step edits the same `BillDraft` through `BillDraftNotifier`. The draft is
pure data that can convert itself to the engine's `Bill`
(`toEngineBill`), compute live totals, and list exactly what stops it being saved
(`problems`): no items, fewer than two people, an unassigned item, no payer,
custom amounts that do not add up. The screens only show what the draft says.

**Saving** (`BillService.save`): refuse an incomplete draft; store the photo;
write the whole bill in one SQLite transaction; if that fails, remove the stored
photo. The database and the photo store cannot share a transaction, so the order
is chosen to fail safe.

## Platforms

Android and Chrome share every screen, the engine, the parser and the schema.
Three seams differ, each chosen at compile time by a conditional import on
`dart.library.js_interop`, so a build includes only its own platform's code:

| Seam | Android | Chrome |
| ---- | ------- | ------ |
| Database factory (`data/database/database_platform*.dart`) | the sqflite plugin, unchanged | `sqflite_common_ffi_web`: SQLite as WebAssembly in a shared worker, stored in IndexedDB |
| Receipt storage (`data/repositories/receipt_storage_platform*.dart`) | `LocalReceiptStorage`: files under the app documents folder | `BrowserReceiptStorage`: bytes in IndexedDB |
| Text recogniser (`textRecognizerProvider`) | `MlKitTextRecognizer` | `UnavailableTextRecognizer`: says so, reads nothing |

Nothing sets sqflite's global `databaseFactory`: it is initialised only on
Android, iOS and macOS, so using it elsewhere throws. The database is opened
with an explicitly chosen factory instead, and a test fails if any other file
reaches for the global.

### Receipt photos

A photo is a `ReceiptPhoto`: on Android a **path** to the file the picker wrote
(never loaded into memory just to be shown or saved), in Chrome the **bytes**
(there is no file). Both are scaled by the picker to at most 2000 pixels wide at
JPEG quality 85, and a photo still over 15 MB after that is refused.

- **Saving** copies the file (Android) or stores the bytes (Chrome) under the
  same relative key, `receipts/<billId>.jpg`. Only that relative key is in the
  database, so it means the same thing on both platforms.
- **Showing** goes through one `ImageProvider`, `StoredReceiptProvider`, which
  reads bytes from whichever `ReceiptStorage` is in use. It is keyed by storage
  and path, so Flutter's image cache keeps a decoded receipt across rebuilds and
  scrolling. Lists wrap it in `ResizeImage` to decode at thumbnail size rather
  than full size. A photo that is missing, corrupted or not an image becomes a
  calm placeholder, never an exception.
- **No widget calls `Image.file`** (it throws on the web). A photo just picked is
  shown from its bytes in Chrome and from its file on Android through
  `draftPhotoProvider`, and `dart:io` stays behind the conditional import
  `file_image_platform.dart`.

## Database

SQLite, schema version 1, in `lib/data/database/schema.dart`. Money columns are
`INTEGER` minor units; dates are text; foreign keys are on.

```
people(id, name, color_index, is_self, created_at, archived_at)
bills(id, title, merchant, bill_date, created_at, currency, split_mode,
      receipt_path, ocr_text, payer_participant_id,
      items_subtotal, grand_total, unassigned_total)
bill_participants(id, bill_id, person_id, name, initials, color_index,
                  position, subtotal, total, settled_at)
bill_items(id, bill_id, name, quantity, unit_price, line_total, source,
           ocr_confidence, raw_text, position)
item_allocations(item_id, participant_id)
bill_adjustments(id, bill_id, label, kind, mode, value, position, base,
                 is_negative)
settings(key, value)
```

Design decisions that protect data:

- **Participants are per-bill snapshots.** A bill stores each person's name,
  initials and totals itself; `person_id` is only a link back (set to NULL if the
  person is hard-deleted). Renaming a person never changes a past bill.
- **People with history are archived, not deleted.** A person on any bill is
  hidden from pickers but kept, so history and balances stay intact. A person on
  no bills is deleted outright. The account holder (`is_self`, enforced unique by
  a partial index) cannot be removed.
- **A bill is written atomically.** A failure part-way leaves zero rows in all
  five bill tables (tested).
- **Receipt paths are relative** (`receipts/<billId>.jpg`), resolved against the
  storage at read time. An absolute path goes stale when an app folder moves and
  means nothing in a browser; a relative one does not orphan a stored receipt.
  Paths are validated before use (`isSafeReceiptPath`) and cannot climb out of the
  receipts folder, on either platform.
- **Shares are snapshotted, and also recomputed.** Totals are stored when a bill
  is saved (for lists and balances). The detail screen recomputes from the stored
  inputs and shows a warning if they ever disagree.
- **Migrations are ordered and transactional.** `AppDatabase.runMigrations` runs
  each version in turn inside the upgrade transaction and throws if a step is
  missing, so an upgrade can never be half-applied. Version 1 is the first
  schema, so there are no migrations yet; the mechanism is tested with synthetic
  migrations, including one that fails part-way and must roll back.

### Past bills list

`BillRepository.list` takes the search text (title, merchant, participant
names), a settled/unsettled status, a sort (newest, oldest, highest amount) and a
`since` date. Dates are stored as `yyyy-MM-dd`, so `bill_date >= ?` is a plain
calendar comparison. The screen offers search, the status pills, and one sheet
for sort and date range (30 days, 90 days, this year). A row shows the receipt
as a thumbnail (`ReceiptThumb`, decoded at thumbnail size) and falls back to a
quiet placeholder if the bill has no photo or the photo is missing.

### Outstanding balances

Each bill records who paid. Everyone else on it owes the payer their total until
marked paid. A person's balance is the net, from the account holder's side, of
what they owe the holder minus what the holder owes them, **kept per currency and
never added across currencies**. Only people saved in the People list appear in
balances.

## Design system

`lib/app/theme/` holds the single source of visual truth; `lib/core/widgets/`
holds the components built on it. Screens do not style themselves.

- **Monochrome.** Ink on near-white, or the inverse in dark mode, separated by
  hairline borders instead of shadows. The only hues are a muted red for errors
  and destructive actions and an amber for things to double-check, and neither
  carries meaning alone: warnings always have an icon and words.
- **Type.** Inter (bundled, SIL Open Font Licence, shown in the About screen's
  licences) with tabular figures for every amount so digits stay aligned.
- **Avatars** are initials on one of eight neutral tones, so identity never
  depends on colour.
- **Large text and small screens.** Layouts reflow rather than clip: list rows
  stack at large text sizes, the tab bar caps its own label scale, and chips
  shrink with an ellipsis. A test lays out 13 screens at 5 sizes and 3 text
  scales to keep it that way.
