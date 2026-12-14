# Medicine Archive review, December 2026

Review of `medicine_archive/` (code, Android project, tests, CI) at release
1.6.1, commit `cac9fa6`, done on 2026-12-10. Flutter was not run for the
review; the CI test runs at that point were green. Each point says whether
it was read in the code or only looks possible from it.

Overall the app was in good shape: tests come first, there is no internet
permission, data is encrypted at rest, Android backup is off and the
accessibility work is real. The weak spot was what happens when something
fails.

## Must fix

1. Saves were not serialized. Two quick changes could write the same temp
   file at once, and in the worst case leave an archive that no longer
   decrypts. (possible, not reproduced; `archive_repository.dart`,
   `encrypted_file_store.dart`)
2. Start-up only caught `ArchiveDecryptionException`. Any other error from
   secure storage, JSON parsing or the file system left a blank screen.
   (`main.dart`, `key_provider.dart`)
3. The start-up error screen had no way out and its detail text was always
   English. It should warn against uninstalling and offer to import a
   backup or start again while keeping the old file. (`main.dart`)
4. A failed save was silent: memory changed first, the write failed, and the
   user was told it was saved. Changes should apply after the write, or
   roll back, with one localized message. (`archive_repository.dart`,
   `profile_screen.dart`)
5. Nothing reminded people to export a backup, although losing the phone
   loses the archive. (`profiles_screen.dart`, `backup_flow.dart`)
6. Importing a backup deleted the current photos before writing the new
   ones, so a failure halfway left the archive pointing at missing photos.
   (`archive_repository.dart`, `backup_flow.dart`)

## Shared causes

Failure paths had not been designed: the happy path is well tested, but
storage and platform calls assumed success. Durability rested on a single
file with unserialized writes, no schema version and manual backups.
PBKDF2 and AES-GCM run in pure Dart on the UI isolate. "Running low" borrows
the Morning colour, and section colours ignore the phone's colours. A few
imports cross layers (`security` importing `ui`, `ui/profile_screen.dart`
importing `app.dart`).

## Smaller suggestions

- Doctor page: show the dose per intake instead of the pack size.
- A tag typed but not added with + is lost on Save.
- Live barcode screen: handle camera errors and denied permission.
- Parse GS1 Data Matrix fields properly instead of matching `712` anywhere.
- Backup KDF: 120k PBKDF2 rounds is below current guidance, and an imported
  file can ask for millions of rounds on the UI isolate.
- Add a schema version to `archive.enc`.
- Clean up orphan photo files and stray `.tmp` files on open.
- Rebuild `MaterialApp` only when theme settings change.
- Split `profile_screen.dart` (about 1,200 lines).
- Give "Running low" its own warning colour, and derive the custom tag and
  No tag colours from the active scheme.
- Refresh running-low alerts after midnight.
- Publish the "latest test build" only from the default branch.
- Better TalkBack labels for group headers, the dose stepper and the
  opened-on date.
- Pin `intl`, explain the `dynamic_color` pin, enable stricter lints.
- Either stop committing generated l10n files or check them in CI.
- Keep a small local error log (no medicine data) for support.
- Catch file picker errors during export and import.
- Don't leave the open-backup dialog busy when the file is not a map.
- Allow renaming a profile.
- Keep small thumbnails in memory instead of full photos.
