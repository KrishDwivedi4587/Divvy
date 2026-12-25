# Running Divvy on Android

Android is Divvy's primary platform. The test device is a Samsung Galaxy Note 9,
and Android Studio is the IDE.

**Status: not built and not run on Android.** Everything in the app has been
tested on a development machine (analysis, 887 unit, data and widget tests) and by
hand in Chrome, but the Android build itself has not succeeded on this machine, and
nothing has been run on a Note 9. The reasons are below. Nothing in this file has
been checked on a phone.

## What the Android project declares

Read from `android/`, which is untouched by the Chrome and iOS clean-up:

| Setting | Value |
| ------- | ----- |
| Application id | `com.divvyapp.divvy` |
| App label | Divvy |
| `compileSdk`, `minSdk`, `targetSdk` | the Flutter SDK's defaults (`flutter.compileSdkVersion` and so on) |
| NDK | `flutter.ndkVersion`, which is **28.2.13676358** with the Flutter in use |
| Permissions declared | none in the main manifest |

No `CAMERA` permission is declared. `image_picker` then takes a photo by handing
off to the system camera app, which needs no permission from Divvy. If a `CAMERA`
permission were ever added to the manifest, the app would have to ask for it at
runtime.

## What stops a build on this machine

Found with `flutter doctor -v` and a build attempt. Neither was changed, because
installing an SDK component or editing environment variables is for you to decide.

1. **`JAVA_HOME` points at a folder that does not exist**:
   `C:\Program Files\Android\Android Studio\jbr`. `flutter doctor` reports it cannot
   run that Java, and `flutter run` stops with "JAVA_HOME is set to an invalid
   directory". The Android SDK itself is present (platform android-36, build-tools
   36.1.0, the emulator).
   Pointing `JAVA_HOME` at a real JDK fixes it. A build attempt that set it for one
   command only, to the JDK 25 already installed under
   `C:\Program Files\Eclipse Adoptium`, got past this point: Gradle 9.3.1 started
   with it. Either set `JAVA_HOME` to a JDK, or tell Flutter which one with
   `flutter config --jdk-dir="<path>"`. If Android Studio is installed, its bundled
   JDK ("jbr") is the usual choice: reinstalling or repairing Android Studio
   restores it.
2. **The NDK is not installed.** The build then fails with "Android sdkmanager did
   not install NDK 28.2.13676358". Install it in Android Studio under
   *Settings → Languages & Frameworks → Android SDK → SDK Tools → NDK (Side by side)*
   (tick *Show Package Details* and choose 28.2.13676358), or with the SDK's own
   `sdkmanager "ndk;28.2.13676358"`. It is a large download.

## Running it on a Galaxy Note 9

1. On the phone: *Settings → About phone → Software information*, tap *Build number*
   seven times, then *Settings → Developer options → USB debugging* on.
2. Connect it by USB and accept the "Allow USB debugging?" prompt on the phone.
3. On the PC, check it is seen, then run the app:

   ```bash
   flutter devices
   flutter run -d <ANDROID_DEVICE_ID>
   ```

   The device id is the second column of `flutter devices`. `flutter doctor` should
   show the Android toolchain without a red cross first.
4. For an installable file: `flutter build apk --debug`, or `--release`. A release
   build needs a signing key. `.gitignore` already keeps `*.jks`, `*.keystore` and
   `*.apk` out of the repository.

The Note 9 is 360 x 740 dp at its default display scale, which is also the
narrowest common phone width. The layout tests run every main screen at that size
(and at 1.5x and 2x text), but that is a test, not the phone.

## What to check on the phone

Not yet done. These are the things only a real device can show:

- **Camera and gallery**: the system camera opens and returns a photo; the gallery
  picker returns one. Each photo is scaled by the picker to at most 2000 px wide.
- **Reading receipts with Google ML Kit**: that it runs at all, how long it takes,
  whether the first run needs a network connection, and how well it reads real
  receipts. Reading has been tested only through a fake and one photographed sample.
- **Saving and reopening**: a bill with a photo survives closing the app, and its
  receipt shows in Past bills (as a thumbnail) and in the bill's detail.
- **Large text and display size**: Samsung's *Font size and style* and *Screen zoom*
  settings.
- **Performance and memory**: scrolling a list with many receipts, and memory with
  the Flutter DevTools profiler. Nothing has been measured on a device, and no
  performance claim is made here.
- **Back gesture and the keyboard**: screens use the Cupertino page transition on
  Android; check it feels right with the system back gesture.
