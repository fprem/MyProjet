# Medicine Archive

Android app (Flutter) to keep track of the medicines each person in the
family has at home. You photograph the box, check the name and quantity the
app read, and save it under that person's profile.

## Features

- One profile per person.
- Scan a box: the barcode is looked up in AIFA's list when the app was built
  with it, otherwise the label text is read on the phone with ML Kit. The
  photo is deleted right after, and nothing is sent online. You always check
  the result in a form before saving, and can type it in if the label can't
  be read.
- Running low: for medicines taken at fixed times, the app counts from the
  day the box was opened and warns in the last week and when it should be
  empty. It assumes every dose is taken. Medicines taken when needed and
  liquids are not counted.
- Running low notification: one phone notification per box, at 9 in the
  morning a week before it should run out (or at once if that is already
  past), read or not. Medicines due the same day share one notification.
  It is scheduled on the phone, so it arrives even if the app isn't opened,
  and it is sent again only for new supply (a new box or more spare boxes).
  It is marked private, so a lock screen set to hide sensitive content
  hides the medicine names.
- Tags: Morning, Noon, Evening and your own. The list is grouped by tag, and
  you can drag a medicine to another group (TalkBack has a Move to action
  for the same thing).
- Show the doctor: a read-only page in large type with today's medicines,
  grouped by time of day, that keeps the screen on.
- Backup: export everything to one file encrypted with a password of your
  choice, and import it on a new phone. The profiles screen reminds you when
  there is no recent backup.
- Italian and English, following the phone's language. On Android 12+ the
  app can use the wallpaper colours.

All data is kept in one file encrypted with AES-256-GCM. The key lives in
Android's Keystore-backed secure storage and Android backups are off, so
uninstalling without an exported backup loses the data. If the file can't
be opened, the app explains why and lets you start again without deleting
the old file.

## Run

```bash
cd medicine_archive
flutter pub get
flutter run            # with an Android phone or emulator connected
```

Needs Android 6.0 (API 23) or newer. CI also builds a debug APK, available
in each run's artifacts (`medicine-archive-debug-apk`).

To try the screens in a browser, with the camera, ML Kit and the encrypted
file replaced by in-memory stand-ins:

```bash
flutter run -d chrome -t lib/demo/demo_main.dart
```

Strings are in `lib/l10n/app_en.arb` and `lib/l10n/app_it.arb`;
`flutter pub get` regenerates the Dart code.

## Tests

```bash
flutter analyze
flutter test
```

`test/data/` covers the repository and the encrypted file, `test/scan/` the
label parser and scanner, `test/ui/` the screens with a fake camera.

## Code map

- `lib/data/`: models, `ArchiveRepository`, `EncryptedFileStore`, key storage
- `lib/scan/`: `LabelParser`, `PhotoScanner`, ML Kit reader
- `lib/notify/`: `SupplyNotifier` (running low notifications) and the Android side
- `lib/ui/`: screens; `brand.dart` has colours, fonts and the logo
- `design/`: design notes, accessibility review, logo and screenshots
