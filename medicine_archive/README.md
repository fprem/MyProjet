# Medicine Archive

An Android app (Flutter) that keeps a list of medicines for each person in
the family. Photograph a medicine box, check the name and quantity the app
read, and save it under the right profile.

## What it does

- **Profiles:** create one per person (just a name).
- **Scan box:** takes a photo with the camera, reads the text on the phone
  with Google ML Kit (nothing is sent online), and guesses the name (the
  biggest text, plus the dosage such as "500 mg") and the pack size ("20
  compresse", "24 tablets", "100 ml").
- **Expiry dates:** each medicine can keep the month and year printed on
  its box (boxes give no day, so it is good until the end of that month).
  Scan box fills it in when it can: from the GS1 Data Matrix on newer boxes
  (application identifier 17), or from the text after SCAD., SCADENZA, EXP
  or "Use by" (other dates on a box are ignored). Otherwise it is picked in
  the form: choose the year, tap the month. In the Taking tab a medicine
  within 30 days of its date gets an amber "Expires soon" tag with the date,
  one past it a red "Expired" tag, and a line under the name counts them.
  Dates further off stay off the card, to keep the list calm. Archived
  medicines and the doctor page never warn.
- **Tags:** give each medicine Morning, Noon or Evening (any of them) and
  your own tags, such as "When needed". The list is grouped by tag, and
  holding a medicine lets you drag it to another group to change its tag
  (with Undo).
- **Show the doctor:** the medical-card button at the right of the
  bottom bar opens a read-only
  page to hand across a desk: the name, today's date and every medicine
  being taken, in large type, grouped by Morning, Noon, Evening and the
  other tags. The screen stays on while it is open (FLAG_KEEP_SCREEN_ON
  through the `medicine_archive/screen` channel), and the rotate button
  turns it sideways. Nothing leaves the phone.
- **Sections:** in the Taking tab each group (Morning, Noon, Evening, your
  own tags, No tag) starts with a header row showing its icon, name and
  count. Tapping it folds the group away or opens it again, and the app
  remembers this per profile on this phone (not in backups). Each time of
  day has its own colour (amber, yellow, indigo) on the icon and on the line
  its medicines hang from. A medicine can still be dropped on a folded
  header.
- **The list:** each medicine shows its name at full size and one line with
  strength, pack size and its other groups, plus the box photo if it was
  kept. Its ⋮ button holds Edit, Move to…, Archive and, last, Delete. A
  search field appears once a tab has more than 8 medicines. A compact bar
  fixed at the bottom holds three icon buttons, centred: Scan box and Type
  it in (add by hand) joined as a pair, and Show the doctor apart and
  outlined. They are icons only (48 dp tall), so the bar is the same in
  every language and at every text size; a long press shows each name and
  screen readers read it. There is no line or band: the list scrolls under
  the bar and fades out, and ends with enough room that the last card
  scrolls clear.
- **Backup:** Export backup (menu on the profiles screen) saves every
  profile, medicine, tag and kept photo in one file, encrypted with a
  password you choose (PBKDF2 + AES-256-GCM). Import backup puts it back,
  for example after reinstalling or on a new phone. Without a backup,
  uninstalling the app deletes its data for good.
- **Italian and English:** the app follows the phone's language (Italian,
  otherwise English). On Android 13 and later it can also be set per app in
  Settings > Apps > Medicine Archive > Language. The text lives in
  `lib/l10n/app_en.arb` and `lib/l10n/app_it.arb`; `flutter pub get`
  regenerates the Dart code from them.
- **Phone colours:** on Android 12 and later, "Use my phone's colours" in
  the profiles screen's ⋮ menu swaps the teal for the wallpaper's colours
  (Material You). It is off by default, is kept on this phone only (not in
  backups), and fonts and shapes stay the same. Tests check text contrast
  and tap sizes with several wallpaper colours.
- **Back swipe:** pages follow Android's predictive back gesture, and going
  back from a filled form asks before throwing it away.
- **TalkBack:** each grouped medicine has "Move to …" actions in the
  TalkBack actions menu, the same move as dragging it.
- **Check before saving:** the guess always opens in a form to fix. If the
  label can't be read, the same form lets you type it.
- **Photo deleted:** the photo file is deleted right after reading, whether
  reading worked or not. Only the name and quantity you save are kept.
- **Encrypted:** everything is saved in one file encrypted with AES-256-GCM.
  The key is created on first launch and kept in Android's Keystore-backed
  secure storage, so it never leaves the phone. Android backups are off.

## Run

```bash
cd medicine_archive
flutter pub get
flutter run            # with an Android phone or emulator connected
```

Needs Android 6.0 (API 23) or newer. Each CI run also builds a debug APK
you can download from the run's artifacts (`medicine-archive-debug-apk`).

## Browser preview

`lib/demo/demo_main.dart` runs the same screens in a browser, with the
camera, ML Kit and the encrypted file stood in for (sample boxes go through
the real `LabelParser`; data stays in memory):

```bash
flutter run -d chrome -t lib/demo/demo_main.dart
```

## Develop (TDD)

Tests were written before the code, in `test/`:

- `data/`: the repository and the encrypted file (wrong key and tampered
  file are rejected, nothing readable on disk)
- `scan/`: the label parser and the photo scanner (photo deleted)
- `ui/`: the screens, with a fake camera and scanner

```bash
flutter test
flutter analyze
```

## Code map

- `lib/data/`: models, `ArchiveRepository`, `EncryptedFileStore`, key storage
- `lib/scan/`: `LabelParser`, `PhotoScanner`, ML Kit reader
- `lib/ui/`: profiles list, profile (medicines) screen, medicine form
- `lib/ui/brand.dart`: colours, fonts, logo, quantity pill and scan animation
- `design/`: the design brief, accessibility review, logo (`design/logo/logo.svg`)
  and screenshots of the screens
