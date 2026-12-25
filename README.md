# Divvy

Split a restaurant bill fairly. Photograph a receipt, add the people, and see
exactly what each person owes, to the paisa.

Mobile App Development mini project. Flutter and Dart, Material 3. It works
entirely on the device: no backend, no accounts, nothing uploaded.

| Platform | Role |
| -------- | ---- |
| **Android** | Primary. Tested against a Samsung Galaxy Note 9. |
| **Chrome** | Secondary, for development, UI previews and demonstrations on Windows. |

> **Status:** feature complete and covered by automated tests (static analysis and
> 887 unit, data and widget tests), and checked by hand in Chrome. It has **not
> been built or run on Android**: the Android build is blocked on this machine by
> a missing JDK path and NDK, and nothing has been run on a Note 9. See
> [docs/ANDROID.md](docs/ANDROID.md).

## What it does

1. **Take a photo** of a bill, or **upload one** from the gallery. On Android,
   Divvy reads it straight away: items, prices, quantities, taxes and charges, the
   date, the merchant and the total.
2. **Check what was read.** Anything uncertain is marked. Fix a price, add or
   delete an item, correct the receipt's total, or add a missing charge. If
   nothing could be read, enter the bill by hand.
3. **Add the people**, from the saved list or new.
4. **Split it**: equally, by item (each item shared by whoever had it), or by
   custom amounts.
5. **Save it.** The bill, its receipt photo and each person's share are kept on
   the device. Past bills can be searched, sorted, filtered by date, opened, and
   marked as paid back. People, balances and settings live on their own tabs.

In Chrome there is no receipt reading (Google ML Kit is Android-only): the photo
is kept with the bill and the items are entered by hand. Everything else is the
same.

The amounts come from a calculation engine that works in integer paise and
guarantees the shares add up to the total exactly
([how](docs/CALCULATION_ENGINE.md)). How a photo becomes a bill is in
[docs/RECEIPT_OCR.md](docs/RECEIPT_OCR.md), how the app is put together is in
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), and the two platforms are covered in
[docs/ANDROID.md](docs/ANDROID.md) and [docs/WEB.md](docs/WEB.md).

## Run it

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.47 or
later, with Dart 3.13).

```bash
flutter pub get
```

### Android

Needs the Android SDK, a JDK that `JAVA_HOME` (or `flutter config --jdk-dir`)
points to, and NDK 28.2.13676358. Connect a phone with USB debugging on, or start an
emulator, then:

```bash
flutter devices
flutter run -d <ANDROID_DEVICE_ID>
```

[docs/ANDROID.md](docs/ANDROID.md) has the setup for a Galaxy Note 9 and what
currently stops a build on the development machine.

### Chrome

```bash
flutter run -d chrome --web-port=5000
```

Keep the port fixed: the browser's storage belongs to one address, so a different
port is an empty database. [docs/WEB.md](docs/WEB.md) explains how the web database
and receipt photos work and the two files in `web/` that it needs.

Divvy does not run as a Windows desktop app.

## Checks

```bash
dart format --set-exit-if-changed .
flutter analyze
flutter test
```

`flutter test` runs everything: the engine (including a 1,000-bill property
test), the receipt parser, the SQLite repositories on a real database, the browser
receipt storage, and the screens, with a full create-to-restart journey. Widget
tests save screenshots to `build/screens/` for looking at the design.

## What still needs a real device

These are covered by tests with fakes, but have not been seen working on Android:

- The camera and the photo library, and the Android build itself.
- Real ML Kit recognition: it is tested through a fake recogniser and one
  photographed sample, not on a range of real receipts.
- Reading speed, image decoding and memory on the Note 9. Nothing has been
  measured on a device.
- How the screens look and feel on the phone: they are tested at the Note 9's
  logical size (360 x 740 dp), not on it.

## Not in this version

- Only the Latin script is recognised. Receipts in other scripts are read badly
  or not at all, and are entered by hand.
- No sync, backup or export: the bills live on one device. "Delete all data" in
  Account erases them.
- No notifications and no payments: Divvy records who owes whom, and does not move
  money.

## Licence

See [LICENSE](LICENSE).
