# TapDeck

A quick, flexible talking switch for phones, tablets and the web. Up to four big
buttons each hold up to ten phrases, either typed (spoken aloud) or recorded in
your own voice. Buttons can be pressed directly, used with switches, or scanned.

By Niall Brown, Early Childhood Vision Consultant. For informal and recreational
use only; not a primary communication device. All data stays on the device.

## Run

    flutter pub get
    flutter run

## Test

    flutter analyze
    flutter test                               # logic, and every screen at many sizes
    flutter test integration_test -d <device>  # real speech, audio and storage

The microphone test is skipped until the app may use the microphone. On Android,
grant it first:

    flutter build apk --debug
    adb install -r -g build/app/outputs/flutter-apk/app-debug.apk

`.github/workflows/test.yml` runs the tests on iPhone and iPad simulators.

## Release

The live site, https://microswitchers.github.io/touchdeckapp/, is the `gh-pages`
branch. Raise `version` in `pubspec.yaml`, run `bash tool/build_web.sh`, then
commit the contents of `build/web` to `gh-pages`. A plain `flutter build web` is
not enough: the script also adds the service worker that keeps installed apps up
to date (`tool/service_worker.js`). They notice a release by its version number.

## Code

- `lib/services/app_state.dart`: all behaviour. `app_state_io.dart` (Android, iOS)
  and `app_state_web.dart` implement the same platform functions; keep them in step.
- `lib/layout.dart`: where buttons go on any screen size.
- `web/index.html`: speech, sound and recording storage for browsers. Its comments
  explain what iOS Safari needs.
