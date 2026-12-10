# Full Spectrum Audit: Medicine Archive (Flutter Android app)

**Date**: 2026-12-10
**Mode**: Repo Health
**Source**: default branch `claude/nice-darwin-sotarm` at `cac9fa6` (release 1.6.1). The working tree was clean and there was no open branch, so a repo-health audit was the only scope with something to review.
**Scope**: `medicine_archive/` (lib, Android project, tests, CI). The Python `client-recap` tool at the repo root is only covered by the Repo Maintainer lens.
**Lenses Run**: 10/10
**Lenses Skipped**: none

> The audit lenses were written for a React/Tauri stack. Here "Frontend" means the Flutter widget layer (`lib/ui`, `lib/app.dart`), "Backend" means the Dart data, crypto and platform layer (`lib/data`, `lib/security`, `lib/scan`, `MainActivity.kt`), and "design tokens" means `lib/ui/brand.dart`. Flutter and the tests were not run locally (no Flutter SDK in this environment); the last 8 CI runs of `tests` (analyze + 332 tests + builds) were green.
>
> Severity tags: **CONFIRMED** means read directly in the code; **PLAUSIBLE** means the code allows it but it was not reproduced.

---

## Master Verdict: APPROVE WITH CHANGES

The app is in good shape for a personal project: tests were written first (40 test files, ~330 tests), the privacy posture is strong (no INTERNET permission, FLAG_SECURE, AES-256-GCM at rest, Android backup off, biometric lock), and the UI has real accessibility work behind it. The gaps sit in one place: **what happens when something fails**. Saves are not serialized and can race, a failed save is invisible, a start-up error is a dead end, and nothing reminds people to export a backup even though losing the phone loses the archive. None of this needs a rework, but the first three critical issues can lose or corrupt a person's medicine list, so they should be fixed before the next release.

## Verdict by Lens

| # | Lens | Verdict | Critical | Recommendations |
|---|------|---------|----------|-----------------|
| 1 | Design Engineer | APPROVE WITH CHANGES | 0 | 4 |
| 2 | UX Engineer | APPROVE WITH CHANGES | 1 | 6 |
| 3 | Frontend Engineer | APPROVE WITH CHANGES | 1 | 5 |
| 4 | Backend Engineer | NEEDS REWORK (data layer only) | 3 | 5 |
| 5 | Structural Engineer | APPROVE WITH CHANGES | 0 | 4 |
| 6 | Repo Maintainer | APPROVE WITH CHANGES | 0 | 6 |
| 7 | Production Readiness | APPROVE WITH CHANGES | 2 | 5 |
| 8 | DX Engineer | APPROVE WITH CHANGES | 0 | 4 |
| 9 | Performance Engineer | APPROVE WITH CHANGES | 0 | 5 |
| 10 | Accessibility Engineer | APPROVE | 0 | 4 |

## All Critical Issues (Must Fix)

| # | Issue | Lens(es) | File(s) | Impact | Fix |
|---|-------|----------|---------|--------|-----|
| C1 | **Saves are not serialized.** Every change calls `_save()`, which seals the whole archive and writes it to the same `archive.enc.tmp` before renaming. Two changes in quick succession (tap two section headers, drag then Undo, toggle phone colours twice) run two writes to the same temp file at once. (PLAUSIBLE) | Backend, Prod, Perf | `lib/data/archive_repository.dart:319-328`, `lib/data/encrypted_file_store.dart:25-31` | Best case the second `rename` throws (unhandled) and an older snapshot wins. Worst case the two writes interleave in the temp file, the GCM tag no longer matches, and at the next start the whole archive "can't be opened" for good. | Chain writes through one queue (`_pending = _pending.then((_) => write(snapshot))`) or coalesce to "latest snapshot wins"; use a unique temp name per write. Add a test that fires 20 saves without awaiting and reopens the file. |
| C2 | **Start-up only handles `ArchiveDecryptionException`.** A `PlatformException` from secure storage (Keystore invalidated, OEM bugs), a `FormatException`/`TypeError` from `jsonDecode`/casts, or a file error escapes `main()`. | Backend, Prod, DX, UX | `lib/main.dart:31-37`, `lib/data/key_provider.dart:27-34` | The app opens to a blank screen with no message, and the person's likely next step (uninstall/reinstall) deletes the encrypted file for good. | Catch every exception at open; show the error screen. Wrap `main` in `runZonedGuarded` and set `FlutterError.onError` / `PlatformDispatcher.onError`. |
| C3 | **The start-up error screen is a dead end.** `_ErrorApp` shows "The archive couldn't be opened. Wrong key or damaged archive." (the detail is English even on an Italian phone) and nothing else. | UX, Prod, DX | `lib/main.dart:79-91`, `lib/data/sealer.dart:35-47`, `app_it.arb:102` | No recovery path; nothing says "don't uninstall" or "import a backup". | Offer "Import a backup" (keeping the damaged file aside as `archive.enc.broken`), "Start a new archive" behind a confirm, and keep the file. Localize the detail via an error code. |
| C4 | **Failed saves are silent and leave memory and disk out of step.** Repository methods change the in-memory lists first, then `await _save()`; if it throws, `notifyListeners()` never runs and the UI callers (`onTap: () => _repo.setSectionFolded(...)`, Undo actions, `_openForm`) neither await nor catch. Only two `catch` blocks exist in all of `lib/ui`. | Frontend, Backend, UX | `lib/data/archive_repository.dart` (all mutators), `lib/ui/profile_screen.dart:160-197, 245, 263, 430` | The person sees "Medicine saved" or nothing, believes the change was kept, and loses it at the next start (disk full, storage error). | Make mutators apply-after-save (or roll back on failure), rethrow a typed `SaveFailed`, and show one localized snackbar from a single place (e.g. a repository `errors` stream listened to by the app shell). Turn on the `unawaited_futures` / `discarded_futures` lints. |
| C5 | **No backup reminder, while losing the phone loses everything.** Backups are manual and hidden in a ⋮ menu; the app never shows when the last export was made. | UX, Prod | `lib/ui/profiles_screen.dart:84-106`, `lib/ui/backup_flow.dart` | For a family medicine list this is the most likely real-world data loss (lost, broken or reset phone). | Store `lastBackupAt` (phone-only prefs); show a gentle card on the profiles screen when there is data and no export for 30 days or after N changes, with "Export now". |
| C6 | **Import is not atomic for photos.** `importData` deletes every current photo first, then writes the new ones, then saves. A failure part way (disk full, I/O error) is not a `BackupException`, so it escapes `importBackup` unhandled. | Backend, Prod | `lib/data/archive_repository.dart:266-280`, `lib/ui/backup_flow.dart:306-315` | The archive still says `hasPhoto: true` for photos that are already deleted; the old data is half gone and the new data not in. | Write the incoming photos under new ids or to a staging folder first, save, then delete the old ones; catch all errors in the UI and say the import did not happen. |

## Cross-Cutting Concerns

| Concern | Flagged By | Root Cause | Unified Fix |
|---------|-----------|------------|-------------|
| Failure paths are not designed | Backend, Frontend, Prod, UX, DX | The happy path is tested in depth, but persistence and platform calls assume success; no global error handler, no user-facing error for saves, start-up or file pickers. | One error policy: typed errors from the data layer, a single app-level reporter (snackbar + local error log), `runZonedGuarded`, and lints against dropped futures. Add failure tests with a throwing `ArchiveStore`/`PhotoStore` fake. |
| Data durability | Backend, Prod, UX, Perf | Single encrypted file, unserialized writes, no schema version, manual-only backups. | Serialized writes (C1), `"schema": 2` in the archive with explicit migrations, backup reminder (C5), keep one `archive.enc.bak` of the last good file. |
| Heavy work on the UI isolate | Perf, UX, Backend | `cryptography` runs pure-Dart PBKDF2 (120k rounds) and AES-GCM on the main isolate; export builds one giant JSON with base64 photos. | Add `cryptography_flutter` (native PBKDF2/AES on Android) or run the codec in `Isolate.run`; stream photos into the backup instead of one map. |
| Colour semantics borrowed from sections | Design, A11y | "Running low" reuses the Morning amber; section colours are fixed hex values that ignore the wallpaper scheme. | Add `Brand.warning` (tint/ink) for supply status and derive custom-tag/No-tag section colours from the active `ColorScheme`. |
| Layering leaks | Structural, Repo | `security/app_lock.dart` imports `ui/brand.dart`; `ui/profile_screen.dart` imports `../app.dart` (cycle via `profiles_screen`); the `BackupFiles` port lives in `ui/`; English labels left in `data/tags.dart`. | Move shared types (`TakePhoto`, `PhoneColours`, `BackupFiles`) to `lib/core/ports.dart`; pass the logo into `AppLock`; delete `MedicineTags.label/groupLabel`. |

## All Recommendations

| # | Recommendation | Lens | File(s) | Fix |
|---|---------------|------|---------|-----|
| R1 | Doctor page omits the dose per intake and shows pack size instead | UX | `lib/ui/doctor_screen.dart:682-694` | Show "½ tablet" / "1 compressa" from `perDose` + unit next to strength; drop pack size there. |
| R2 | A tag typed in "Add a tag" but not added with + is silently dropped on Save | UX | `lib/ui/medicine_form_screen.dart:259-275, 474-488` | In `_save`, call `_addTag()` first if `_newTag` has text. |
| R3 | Live barcode screen has no camera-error / permission-denied state | UX, A11y | `lib/ui/barcode_scan_screen.dart:52` | Pass `errorBuilder` to `MobileScanner`: explain, offer "Open settings" and "Take a photo instead". |
| R4 | GS1 Data Matrix parsing matches `712` anywhere in the raw string | Backend | `lib/scan/aic_code.dart:11, 29-33` | Parse GS1 AIs properly (fixed-length 01/17/10/21, FNC1 separators) and only read AI 712; a wrong-but-valid AIC passes the check digit 1 in 10 times and fills in the wrong medicine name. |
| R5 | Backup KDF: 120k PBKDF2-SHA256 is below current guidance (OWASP: 600k), and an untrusted file may ask for 5M rounds on the UI isolate | Backend, Perf | `lib/data/backup.dart:51, 91` | With native crypto, raise to ≥600k (or Argon2id), cap accepted rounds near 2M, run in an isolate. |
| R6 | Add a schema version to `archive.enc` JSON | Backend, Prod | `lib/data/archive_repository.dart:319-326` | `"schema": 2`, migrate in `open`, refuse newer schemas with a clear message instead of misreading. |
| R7 | Orphan photo files are never cleaned | Backend | `archive_repository.dart:142, 159-163, 221-227` | On open, delete `photos/*.enc` whose id has no medicine with `hasPhoto`, and stray `*.tmp`. |
| R8 | Whole `MaterialApp` rebuilds (and rebuilds both `ThemeData`s) on every repository change | Frontend, Perf | `lib/app.dart:64-65` | Listen only to `phoneColours`/`needsOnboarding` (e.g. `ValueListenable`s or a `Selector`), cache themes. |
| R9 | `profile_screen.dart` is 1,174 lines with 14 classes | Frontend, Structural | `lib/ui/profile_screen.dart` | Split into `medicine_card.dart`, `tag_sections.dart`, `action_bar.dart`, `medicine_sheets.dart`. |
| R10 | "Running low" uses the Morning colours | Design, A11y | `profile_screen.dart:1105, 1140` | Dedicated warning token (see cross-cutting). |
| R11 | Section colours and the custom-tag mint are fixed hex values that ignore "Use my phone's colours" | Design | `lib/ui/brand.dart:56-80` | Derive the custom-tag and No-tag pairs from the scheme (`secondaryContainer`/`onSecondaryContainer`, `surfaceContainerHighest`/`onSurfaceVariant`); keep the three day colours fixed but test them against dynamic schemes. |
| R12 | Running-low alerts are computed with `DateTime.now()` at build and do not update past midnight while the screen stays open | Frontend | `profile_screen.dart:319-324` | Rebuild on `AppLifecycleState.resumed` and on a midnight timer. |
| R13 | CI publishes the "latest test build" from every push to any branch | Prod, Repo | `.github/workflows/tests.yml` "Publish the phone build" | Add `github.ref_name == github.event.repository.default_branch` to the `if`. |
| R14 | Group header and stepper announce poorly ("Morning, 3"; value changes are silent) | A11y | `profile_screen.dart:1014`, `medicine_form_screen.dart:569-607` | Label "Morning, 3 medicines"; wrap the stepper value in `Semantics(liveRegion: true)` or announce via `SemanticsService`. |
| R15 | Opened-on date field has no button role | A11y | `medicine_form_screen.dart:500-519` | Wrap in `Semantics(button: true, label: …)`. |
| R16 | `intl: any`, exact pin `dynamic_color: 1.8.1`, default lints only | Repo | `pubspec.yaml`, `analysis_options.yaml` | Pin `intl` to Flutter's version, note why `dynamic_color` is pinned, enable `unawaited_futures`, `discarded_futures`, `always_declare_return_types`. |
| R17 | Generated l10n Dart files are committed while `generate: true` regenerates them | Repo, DX | `lib/l10n/app_localizations*.dart` | Either stop committing them or add a CI check (`flutter gen-l10n && git diff --exit-code`). |
| R18 | Local, offline error log for support | Prod, DX | new | Keep the last ~50 errors (no medicine data) in app storage with a "Copy diagnostics" item, since there is deliberately no crash reporting. |
| R19 | Backup export/import errors from the file picker escape (`PlatformException`) | Frontend, Prod | `lib/ui/backup_flow.dart:276-285`, `device_backup_files.dart` | try/catch around `files.save/pick` and the codec, with a localized message. |
| R20 | `_OpenBackupDialog` stays "busy" forever if the decrypted JSON is not a map (`TypeError`) | Frontend | `lib/data/backup.dart:102`, `backup_flow.dart:460-476` | Map any non-`BackupException` error to `damaged`. |
| R21 | Profiles cannot be renamed | UX | `profile_screen.dart:507-514` | Add "Rename" to the profile ⋮ menu. |
| R22 | Thumbnail cache keeps every decrypted full-size photo in memory for the screen's lifetime | Perf | `profile_screen.dart:57, 337` | Store a downscaled thumbnail (e.g. 192px) next to the photo, or cap the cache. |

---

# Lens Reports

---

## 1. Design Engineer

**Verdict**: APPROVE WITH CHANGES

### Plan Summary
Repo-health review of the app's visual system: `Brand` (`lib/ui/brand.dart`) defines a teal/mint light and dark `ColorScheme`, two bundled font families (Bricolage Grotesque for display, Figtree for text), shape defaults and a per-section colour pair. Every screen reads from `Theme.of(context)`.

### Files Reviewed
| File | Visual Role | Risk |
|------|-------------|------|
| `lib/ui/brand.dart` | Theme, colours, fonts, logo painter, scan animation | Medium (hex values outside the scheme) |
| `lib/ui/profile_screen.dart` | Medicine list, sections, cards, action bar, supply tag/banner | Medium |
| `lib/ui/medicine_form_screen.dart` | Form, chips, steppers, summary card | Low |
| `lib/ui/doctor_screen.dart` | Large-type read-only page | Low |
| `lib/ui/profiles_screen.dart`, `empty_state.dart`, `onboarding_screen.dart` | Home, empty states, welcome | Low |
| `lib/ui/barcode_scan_screen.dart` | Live camera overlay | Low |
| `lib/security/app_lock.dart`, `lib/main.dart` (`_ErrorApp`) | Lock and error screens | Low / Medium |

### Critical Issues (Must Fix)
None.

### Recommendations
| # | Issue | File(s) | Why | Fix |
|---|-------|---------|-----|-----|
| D1 | "Running low" tag and banner reuse the **Morning** tint/ink | `profile_screen.dart:1105, 1140` | Inside the Morning section a low-supply tag is the same amber as the section line and icon, so the warning blends in; amber also stops meaning one thing. | Add a `Brand.warning(brightness)` pair (e.g. a deeper orange) used only for supply status. |
| D2 | Section colours are raw hex and ignore the wallpaper scheme | `brand.dart:56-80` | With "Use my phone's colours" on, custom-tag sections stay teal/mint next to a purple or green scheme. | Derive custom-tag and No-tag pairs from the active scheme; keep the day colours fixed but add a contrast test against dynamic schemes. |
| D3 | `_ErrorApp` has no theme, font or dark mode | `main.dart:79-91` | The one screen people see when something is badly wrong looks like a different, broken app. | Build it with `Brand.lightTheme/darkTheme`, the logo, and recovery actions (see C3). |
| D4 | Radius values are scattered (8, 10, 12, 16, 18, 20, 24, 28) | `brand.dart`, `profile_screen.dart`, `doctor_screen.dart`, `barcode_scan_screen.dart` | Mostly deliberate (cards 24, inputs 16, dialogs 28) but the in-between values (18 on headers, 10 on icon tiles, 20 on the scan frame) are ad hoc. | Name four radii in `Brand` (`sm 10`, `md 16`, `lg 24`, `xl 28`) and use them. |

### Nice-to-Haves
| # | Suggestion | Rationale |
|---|------------|-----------|
| 1 | Use `FontFeature.tabularFigures()` for counts and "days left" | Numbers in section headers and tags won't jitter. |
| 2 | Move the drag shadow colour `0x47000000` into `Brand` | Only hardcoded shadow in the app; in dark mode it is barely visible. |
| 3 | Doctor page `fontSize: 28/19` overrides into named text styles | Keeps the large-type page tunable in one place. |

### Design System Compliance
Strong overall: colours come from `ColorScheme` almost everywhere, fonts are bundled (no network), and the dark scheme is hand-tuned rather than auto-generated. Fragmentation is limited to `sectionColours` (fixed pairs), the supply warning borrowing them, and radii.

### Visual State Coverage
| Component/Element | Hover | Focus | Active | Disabled | Loading | Empty | Error | Dark Mode |
|-------------------|-------|-------|--------|----------|---------|-------|-------|-----------|
| Medicine card | n/a (touch) | Material default | ink ripple | n/a | thumb placeholder | ✓ empty states | thumb `errorBuilder` | ✓ |
| Section header | n/a | Material default | ripple | n/a | n/a | n/a | n/a | ✓ |
| Drop zone | n/a | n/a | ✓ highlighted | n/a | n/a | n/a | n/a | ✓ |
| Action bar buttons | n/a | ✓ | ✓ | hidden while reading | n/a | n/a | n/a | ✓ |
| Form Save | n/a | ✓ | ✓ | ✓ disabled until name | n/a | n/a | — (no save-failed state) | ✓ |
| Backup dialogs | n/a | ✓ | ✓ | ✓ | ✓ progress | n/a | ✓ inline error | ✓ |
| Barcode scanner | n/a | n/a | n/a | n/a | — | n/a | ✗ no camera-error state | camera is black by design |
| Error app (`_ErrorApp`) | n/a | n/a | n/a | n/a | n/a | n/a | ✗ unstyled | ✗ |

### Verdict Details
- Design Token Fidelity: CONCERNS (section/warning colours, radii)
- Visual State Coverage: CONCERNS (save-failed, camera error, error app)
- Dark Mode Parity: PASS (except `_ErrorApp`)
- Animation Quality: PASS (scan sweep stops under reduced motion; 150–320 ms transitions; predictive back)
- Visual Consistency: PASS

---

## 2. UX Engineer

**Verdict**: APPROVE WITH CHANGES

### User Journey Map
1. **First start** → three onboarding steps (Skip available) → empty profiles screen with "New profile" and "Import a backup". ✓
2. **Add a medicine** → profile → Scan box → live barcode (AIFA lookup) or photo → OCR → form pre-filled with a notice of where data came from → Save → snackbar. ✓ Failure: OCR or lookup error falls back to an empty form ✓; camera denied ✗ (R3); save failure ✗ silent (C4).
3. **Daily use** → list grouped by Morning/Noon/Evening/own tags, fold sections, running-low banner, "I opened a new box today" with Undo. ✓
4. **At the doctor** → Show the doctor → large type, screen stays on, rotate. ✓ but dose per intake missing (R1).
5. **Phone change / reinstall** → Export backup with password → Import. ✓ but nothing prompts it (C5) and a broken archive leads nowhere (C3).

### Critical Issues
| # | Issue | File(s) | Impact | Fix |
|---|-------|---------|--------|-----|
| U1 | No prompt to back up; last export date unknown (= C5) | `profiles_screen.dart`, `backup_flow.dart` | Most likely real data loss. | Reminder card + "Last backup: 12 Nov" in the menu. |

### Recommendations
| # | Issue | File(s) | Why | Fix |
|---|-------|---------|-----|-----|
| U2 | Start-up error is a dead end (= C3) | `main.dart` | People will reinstall and lose the file. | Recovery actions. |
| U3 | Doctor page shows pack size, not dose per intake (R1) | `doctor_screen.dart` | A doctor needs "½ tablet morning", not "20 compresse". | Show `perDose` + unit. |
| U4 | Pending tag text lost on Save (R2) | `medicine_form_screen.dart` | Typing "When needed" and pressing Save looks like it worked. | Auto-add on Save. |
| U5 | Barcode camera error/permission state (R3) | `barcode_scan_screen.dart` | Black screen with no explanation. | `errorBuilder`. |
| U6 | Undo after a move restores the old tag list wholesale, overwriting edits made meanwhile | `profile_screen.dart:263` | Edge case but surprising. | Undo the move only (swap `to` back to `from`), as `_undoNewBox` already does for the count. |
| U7 | Profiles can't be renamed (R21) | `profile_screen.dart` | Typos are permanent short of delete-and-recreate. | Rename action. |

### Nice-to-Haves
| # | Suggestion | Rationale |
|---|------------|-----------|
| 1 | Search also matches strength and tags | "500 mg" or "When needed" are natural queries. |
| 2 | Delete medicine with Undo instead of a confirm dialog | Archive already exists, so a snackbar Undo would be lighter. |
| 3 | Show "from AIFA" pack size vs strength clearly in the form notice | Helps people trust the barcode path. |

### Interaction Consistency Check
Consistent: ⋮ sheets for item actions, snackbars with Undo for reversible actions (archive, move, new box), confirm dialogs for irreversible ones (delete), predictive back with discard confirmation. Inconsistent: Undo semantics differ (new box restores only the count; move restores the whole tag list); export/import errors other than password problems are unreported.

### Verdict Details
- Mental model: PASS (profiles → medicines → when taken)
- Feedback: CONCERNS (save failures, camera errors)
- Error recovery: CONCERNS (start-up, import)
- Discoverability: CONCERNS (backup)

---

## 3. Frontend Engineer (Flutter UI layer)

**Verdict**: APPROVE WITH CHANGES

### Render Path Analysis
- `MedicineArchiveApp.build` wraps the **whole `MaterialApp`** in `ListenableBuilder(repository)` (`app.dart:64`), and `home:` has a second one. Every save (each fold tap) rebuilds the app root, both `ThemeData`s (`Brand._theme` runs `textTheme.apply` and `copyWith` twice), and the navigator's `builder`.
- `ProfileScreen` rebuilds its list sliver on each notify: `medicinesOf` sorts twice, `_alertOf` runs `Supply.of` per medicine twice (banner and card), `groupByTag` is O(tags × medicines). Fine at family scale (tens of items).
- `SliverList.list(children: [...])` builds every card eagerly; acceptable at this size.

### Type Safety Assessment
Good: sealed `BarcodeScan`, records for colour pairs, `switch` expressions, `copyWith` with a sentinel for nullable clears. Weak spots: `Map<String, dynamic>` passed through the backup flow; `as` casts in `fromJson` turn bad data into `TypeError`, which no caller maps to a user message (R20).

### Critical Issues
| # | Issue | File(s) | Impact | Fix |
|---|-------|---------|--------|-----|
| F1 | Repository futures are dropped or awaited without handling (= C4) | `profile_screen.dart:245, 263, 430`, `profiles_screen.dart:41, 102`, `_openForm` | Unhandled async errors; UI claims success. | Await + catch in one helper (`_run(() => …)`) that shows a localized error; enable `unawaited_futures`/`discarded_futures`. |

### Recommendations
| # | Issue | File(s) | Why | Fix |
|---|-------|---------|-----|-----|
| F2 | App-root rebuild on every change (R8) | `app.dart` | Unneeded work; theme objects reallocated. | Narrow the listenable. |
| F3 | `profile_screen.dart` 1,174 lines (R9) | `profile_screen.dart` | Hard to review and test in parts. | Split files. |
| F4 | `_scan` sets `_reading = true` without `try/finally` around `lookup` | `profile_screen.dart:74-77` | If a lookup ever throws, the bar stays hidden and the spinner stays. | `try { … } finally { if (mounted) setState(() => _reading = false); }`. |
| F5 | Alerts don't refresh past midnight (R12) | `profile_screen.dart:319` | Stale "2 days left". | Lifecycle + timer. |
| F6 | `_OpenBackupDialog` stuck busy on non-`BackupException` (R20) | `backup_flow.dart` | Dialog can't be used again. | Catch all. |

### Nice-to-Haves
| # | Suggestion | Rationale |
|---|------------|-----------|
| 1 | `DoctorScreen` doesn't listen to the repository | Harmless today (read-only page), but an import on another route would leave it stale. |
| 2 | Use `toLanguageTag()` consistently for `DateFormat` | `doctor_screen.dart` uses `toString()`, the form uses `toLanguageTag()`. |

### Verdict Details
- Render efficiency: PASS at current scale, CONCERNS at root
- State management: CONCERNS (error propagation)
- Type safety: PASS
- Lifecycle/disposal: PASS (controllers disposed, `mounted` checks after awaits)

---

## 4. Backend Engineer (Dart data, crypto and platform layer)

**Verdict**: NEEDS REWORK (scoped to the persistence path; the crypto and platform code itself is sound)

### Error Path Analysis
| Operation | Failure | Handled? | Result today |
|-----------|---------|----------|--------------|
| `ArchiveRepository.open` | wrong key / tampered | ✓ `ArchiveDecryptionException` | Error screen, no recovery |
| `open` | secure-storage `PlatformException` | ✗ | Uncaught in `main`, blank app |
| `open` | malformed JSON / bad types | ✗ | Uncaught `FormatException`/`TypeError` |
| `_save` | disk full / I/O | ✗ | Memory ≠ disk, no notify, no message |
| `_save` ×2 concurrently | same temp file | ✗ | Rename failure or corrupted archive (C1) |
| `importData` | photo write fails | ✗ | Old photos gone, flags wrong (C6) |
| `BackupCodec.open` | bad password / damaged | ✓ | Inline error |
| `BackupCodec.open` | JSON not a map | ✗ | `TypeError`, dialog stuck |
| `PhotoScanner.scan` | OCR/barcode failure | ✓ | Falls back, photo deleted in `finally` ✓ |
| `AifaCatalog.lookup` | asset missing | ✓ | Text fallback |

### Resource Lifecycle Audit
| Resource | Acquired | Released | Status |
|----------|----------|----------|--------|
| Temp photo from camera | `image_picker` | `PhotoScanner.scan/readPhoto` `finally` | ✓ |
| `archive.enc.tmp` | each save | rename | ✗ shared name across concurrent saves |
| `photos/<id>.enc` | add/setPhoto | delete after save | ⚠ orphans on crash between steps (R7) |
| Archive key | secure storage | cached in memory for process life | ✓ |
| `MobileScannerController` (live) | screen | `dispose` | ✓ |
| `TextRecognizer`, photo `MobileScannerController` | app start | never (process lifetime) | acceptable |
| `FLAG_KEEP_SCREEN_ON` | doctor page `initState` | `dispose` | ✓ (not cleared if the process dies, harmless) |

### Critical Issues
| # | Issue | File(s) | Impact | Fix |
|---|-------|---------|--------|-----|
| B1 | Unserialized saves (C1) | `archive_repository.dart:319`, `encrypted_file_store.dart:25` | Corruption risk. | Write queue + unique temp names + keep last good copy. |
| B2 | Start-up exceptions (C2) | `main.dart`, `key_provider.dart` | Blank app. | Catch all; check what `flutter_secure_storage` 10 does on keystore errors (whether it resets silently) and test the "archive exists but key missing" case. |
| B3 | Non-atomic import (C6) | `archive_repository.dart:266` | Half-replaced data. | Stage, save, then clean up. |

### Recommendations
| # | Issue | File(s) | Why | Fix |
|---|-------|---------|-----|-----|
| B4 | GS1 AI 712 matched anywhere (R4) | `aic_code.dart` | Wrong medicine prefilled ~10% of false matches. | Real AI parser. |
| B5 | PBKDF2 rounds and cap (R5) | `backup.dart` | Weak-ish password KDF; DoS via crafted file. | Native crypto, ≥600k, cap ~2M. |
| B6 | No schema version (R6) | `archive_repository.dart` | Future migrations rely on defaults only. | Add version. |
| B7 | Orphan photos and temp files (R7) | `archive_repository.dart`, `photo_store.dart` | Encrypted leftovers grow silently. | Sweep on open. |
| B8 | `importData` doesn't validate references | `archive_repository.dart:245-281` | Medicines pointing at missing profiles, duplicate ids, negative counts get in. | Run `_validate`, drop medicines without a profile, dedupe ids. |

### Strengths worth keeping
AES-256-GCM with fresh nonces and a version byte; key from `Random.secure` kept in Keystore-backed storage; photo ids whitelisted against path traversal; `INTERNET` permission removed and checked in the release workflow; `FLAG_SECURE`; `allowBackup=false` plus data-extraction rules; temp-then-rename writes with `flush: true`.

### Verdict Details
- Error handling: CONCERNS
- Resource lifecycle: PASS with orphan caveat
- Concurrency: NEEDS REWORK
- Security: PASS (KDF strength a recommendation)

---

## 5. Structural Engineer

**Verdict**: APPROVE WITH CHANGES

### Dependency Map
```
main.dart ──> app.dart ──> ui/profiles_screen ──> ui/profile_screen ──┐
   │             │                                                    │ imports ../app.dart (TakePhoto)  ← cycle
   │             ├──> security/app_lock ──> ui/brand                  │  (security → ui)
   │             └──> ui/backup_flow (defines BackupFiles port)       │
   ├──> data/* (repository, stores, sealer, key_provider, backup, supply, tags, models)
   ├──> scan/* (label_parser, photo_scanner, catalog, aic_code, ML Kit adapters)
   └──> ui/barcode_scan_screen, ui/device_backup_files (platform adapters)
```

### Boundary Crossing Analysis
- Ports and adapters are mostly clean: `ArchiveStore`, `PhotoStore`, `KeyProvider`, `LabelReader`, `BarcodeReader`, `MedicineCatalog`, `Authenticate`, `BackupFiles` all have fakes in tests and real adapters wired only in `main.dart`. This is the strongest structural feature of the app.
- Leaks: `security/app_lock.dart` → `ui/brand.dart`; `ui/profile_screen.dart` → `app.dart` (cycle); `BackupFiles` port declared in `ui/backup_flow.dart`; `data/tags.dart` keeps English UI labels (`label`, `groupLabel`) used only by a test.
- `ArchiveRepository` mixes archive data (profiles, medicines, photos, backup) with phone-only preferences (onboarding, phone colours, folded sections). They share one file and one save path, which is why a fold tap rewrites and re-encrypts the whole archive.

### Critical Issues
None.

### Recommendations
| # | Issue | File(s) | Why | Fix |
|---|-------|---------|-----|-----|
| S1 | Import cycle via `app.dart` | `app.dart`, `ui/profile_screen.dart` | Cycles make splitting files harder. | `lib/core/ports.dart` for `TakePhoto`, `PhoneColours`, `BackupFiles`, `maxContentWidth`. |
| S2 | Security imports UI | `security/app_lock.dart` | Inverted layering. | Pass the locked screen or logo in from `app.dart`. |
| S3 | Phone prefs inside the archive repository | `archive_repository.dart` | Each UI preference costs a full encrypt + write and mixes concerns. | `DevicePrefs` (small, can be plain or separately sealed) apart from `ArchiveRepository`. |
| S4 | Two projects in one repo | repo root | The Python `client-recap` tool and the app share CI, README and issues. | Move one to its own repo, or put each under its own folder with its own README and workflow `paths:` filters. |

### Verdict Details
- Module boundaries: PASS (ports) / CONCERNS (leaks)
- Coupling: PASS
- Cohesion: CONCERNS (`ArchiveRepository`, `profile_screen.dart`)

---

## 6. Repo Maintainer

**Verdict**: APPROVE WITH CHANGES

### Convention Compliance Checklist
| Convention | Status |
|------------|--------|
| Tests written first, per area (`test/data`, `test/scan`, `test/ui`, `test/security`) | ✓ |
| All user text in ARB files, EN/IT key parity (166 keys each) | ✓ (two English `dialogTitle`s in `device_backup_files.dart`, mostly ignored by Android's picker) |
| `flutter analyze` + `flutter test` in CI | ✓ |
| Doc comments on public types | ✓ (consistent, plain-language) |
| Lints beyond defaults | ✗ default `flutter_lints` only |
| Dependency pinning | ⚠ `intl: any`; `dynamic_color: 1.8.1` exact with no reason given |
| Generated code policy | ⚠ l10n Dart committed and also generated |
| Boilerplate removed | ⚠ pubspec template comments, `TODO: Specify your own unique Application ID` in `build.gradle.kts` |
| Changelog | ✗ releases described only in commit messages and README |
| CI action pinning | ⚠ tags (`@v6`), not SHAs; bundletool downloaded without checksum |

### Reuse Opportunities
- Four copies of "find medicine index or throw" in `ArchiveRepository` → one `_indexOf(id)`.
- `_safeId` regex duplicated in `archive_repository.dart` and `photo_store.dart`.
- Three dialogs repeat `FilledButton.styleFrom(minimumSize: Size(64, 48))` → put it in `dialogTheme`/a `Brand` style.
- The "show snackbar with Undo" block appears three times in `profile_screen.dart` → `_snackWithUndo(text, onUndo)`.

### Recommendations
| # | Issue | File(s) | Fix |
|---|-------|---------|-----|
| M1 | Stricter lints (R16) | `analysis_options.yaml` | `unawaited_futures`, `discarded_futures`, `prefer_final_locals`, `use_build_context_synchronously` already default, keep. |
| M2 | Pin deps (R16) | `pubspec.yaml` | As above. |
| M3 | l10n generation check (R17) | CI | `flutter gen-l10n && git diff --exit-code`. |
| M4 | `CHANGELOG.md` for the app | `medicine_archive/` | Releases 1.4–1.6.1 already have good commit messages to seed it. |
| M5 | Remove dead `MedicineTags.label/groupLabel` | `data/tags.dart`, `test/data/tags_test.dart` | English strings in the data layer. |
| M6 | `.claude/settings.json` enables a third-party plugin marketplace | `.claude/settings.json` | Fine if intended; it runs in any Claude session on a repo whose CI holds the release keystore secret, so keep it reviewed. |

### Verdict Details
- Conventions: PASS
- Hygiene: CONCERNS (lints, pins, boilerplate)
- Tests: PASS (strong)

---

## 7. Production Readiness

**Verdict**: APPROVE WITH CHANGES

### Failure Mode Analysis
| Failure | Likelihood | Detection | Impact | Mitigation today |
|---------|-----------|-----------|--------|------------------|
| Lost/reset phone | Medium | none | All data lost | Manual backup only |
| Concurrent save corrupts archive | Low–Medium | next start | All data unreadable | None (C1) |
| Keystore/secure-storage failure | Low | crash at start | App unusable; reinstall wipes data | None (C2) |
| Disk full on save | Low | none | Silent loss of recent edits | None (C4) |
| Import fails part way | Low | unhandled error | Mixed old/new data | None (C6) |
| AIFA source down during release | Low | release job fails | No release | Release requires catalog ✓ (test build continues without) |
| Wrong medicine from barcode | Low | person checks form | Wrong name saved | Form review step ✓, GS1 parser (R4) |
| Old APK installed over new | — | — | — | Version code = minutes since epoch ✓ |

### Environment Checklist
| Item | Status |
|------|--------|
| Release signing from secrets, refuses debug key | ✓ release.yml |
| Target SDK ≥ 36 checked | ✓ |
| No INTERNET permission checked in bundle | ✓ |
| minSdk 23 matches secure storage needs | ✓ |
| ProGuard rules for ML Kit | ✓ |
| Crash/error visibility | ✗ none (by design no network; add a local log, R18) |
| "Latest test build" from default branch only | ✗ any branch (R13) |
| Backup/restore documented | ✓ README |
| Upgrade-path tests (old archive JSON → new app) | ⚠ defaults tested per field; no schema version (R6) |

### Critical Issues
| # | Issue | File(s) | Impact | Fix |
|---|-------|---------|--------|-----|
| P1 | Archive corruption path (C1) | data layer | Total loss | Serialize writes, keep `archive.enc.bak`. |
| P2 | Start-up failure is unrecoverable (C2 + C3) | `main.dart` | Total loss on reinstall | Catch-all + recovery screen. |

### Recommendations
| # | Issue | Fix |
|---|-------|-----|
| P3 | Backup reminder (C5) | Card + last-backup date. |
| P4 | Atomic import (C6) | Stage then swap. |
| P5 | Local error log (R18) | Ring buffer, "Copy diagnostics". |
| P6 | Publish latest build from default branch only (R13) | Workflow `if`. |
| P7 | Pin actions to SHAs and verify bundletool checksum | Supply-chain hygiene for a workflow that decodes the release keystore. |

### Verdict Details
- Data safety: NEEDS WORK
- Release pipeline: PASS (well checked)
- Observability: CONCERNS
- Privacy/security posture: PASS

---

## 8. DX Engineer

**Verdict**: APPROVE WITH CHANGES

For this app the "developer" is both the person maintaining it and the end user reading its error messages, so this lens covers both.

### Error Message Audit
| Message | Where | Clear? | Actionable? | Localized? |
|---------|-------|--------|-------------|------------|
| "The archive couldn't be opened. Wrong key or damaged archive." | `main.dart` / `sealer.dart` | Partly | ✗ | ✗ detail is English in Italian UI |
| "Wrong password, or the file is damaged." | backup dialog | ✓ | ✓ retry | ✓ |
| "This file isn't a Medicine Archive backup." | backup dialog | ✓ | ✓ | ✓ |
| (nothing) on save failure | everywhere | ✗ | ✗ | — |
| (nothing) on file-picker failure | export/import | ✗ | ✗ | — |
| (default plugin widget) on camera error | barcode screen | ✗ | ✗ | ✗ |
| `ArgumentError('No such medicine')` | repository | dev-only | — | — |

### Developer Journey
1. Clone → `cd medicine_archive && flutter pub get && flutter test` ✓ (documented).
2. Try without a phone → `flutter run -d chrome -t lib/demo/demo_main.dart` ✓ (nice: real parser, fake camera).
3. Add a string → edit both ARB files; generated files are committed, so a forgotten `pub get` shows up as a stale diff (R17).
4. Release → push a `v*` tag; secrets documented in project files (`signing/README.md`) rather than the repo — add a pointer in `medicine_archive/README.md`.
5. Find code → README "Code map" ✓, but `profile_screen.dart` size slows orientation (R9).

### Recommendations
| # | Issue | Fix |
|---|-------|-----|
| X1 | Error codes instead of English detail strings (C3) | `ArchiveDecryptionException.kind` enum → ARB text. |
| X2 | Failure-path test fakes | `ThrowingArchiveStore`, `ThrowingPhotoStore`, `FlakyBackupFiles` in `test/ui/fakes.dart`. |
| X3 | Release how-to in the repo | Short "Releasing" section (secrets names, tag format, what CI checks). |
| X4 | Repo root README leads with the Python tool | Lead with a two-line index of both projects. |

### Verdict Details
- Error messages: CONCERNS
- Onboarding for contributors: PASS
- Tooling: PASS

---

## 9. Performance Engineer

**Verdict**: APPROVE WITH CHANGES

### Resource Budget
| Resource | Cost | When | Notes |
|----------|------|------|-------|
| Archive save | JSON encode + AES-GCM of whole archive + fsync | every change incl. fold taps | Pure-Dart AES on the UI isolate; fine for small archives, grows with medicines. |
| Backup export | all photos base64 in one map → JSON string → UTF-8 → encrypt → copy | export | ~5× photo bytes in memory at peak (30 photos × 400 KB ≈ 60 MB). |
| PBKDF2 | 120k rounds pure Dart | export/import | Likely 1–3 s UI freeze on mid-range phones; spinner stops animating. |
| AIFA catalog | gunzip in `compute`, then whole TSV kept as a Dart `String` | first lookup, then process lifetime | Several MB of UTF-16 resident; lookup is linear `indexOf` (fast enough). |
| Thumbnails | decrypted full photo bytes cached per medicine | profile screen lifetime | Unbounded within a profile (R22). |
| Theme rebuild | two `ThemeData` per notify | every change | R8. |

### Hot Path Analysis
- **Fold/unfold a section**: tap → `setSectionFolded` → full archive encrypt + write → `notifyListeners` → app root + profile list rebuild. The UI waits for disk before it updates the arrow. Move phone prefs out (S3) and update UI before persisting.
- **Scroll the list**: no per-frame work beyond Flutter defaults; `cacheWidth` on thumbnails ✓.
- **Scan**: OCR and barcode run natively (ML Kit) ✓; catalog unpack off-isolate ✓.

### Recommendations
| # | Issue | Fix |
|---|-------|-----|
| PF1 | Crypto on the UI isolate | `cryptography_flutter` (uses Android's native implementations) or `Isolate.run`. |
| PF2 | Backup memory peak | Stream: write header, then each photo sealed separately, or zip entries. |
| PF3 | Root rebuilds (R8) | Narrow listeners. |
| PF4 | Thumbnail cache (R22) | Small stored thumbnails. |
| PF5 | Optimistic UI for prefs | Update in memory + notify, then persist via the queue from C1. |

### Verdict Details
- Memory: PASS at family scale, CONCERNS for export
- Main-thread work: CONCERNS (KDF, AES)
- Long sessions: PASS (no leaks found; controllers disposed)

---

## 10. Accessibility Engineer

**Verdict**: APPROVE

### Keyboard / Switch / TalkBack Walkthrough
1. **Lock screen**: logo hidden, title, message, "Unlock" button ✓.
2. **Onboarding**: "Step 1 of 3" announced via `Semantics(label)` ✓, page dots excluded ✓, Skip and Next reachable ✓.
3. **Profiles**: avatar letter excluded, card reads name + count ✓; ⋮ has tooltip "More options" ✓.
4. **Profile list**: section headers are `header + button + expanded` with tap action ✓ (label "Morning, 3" lacks a noun, R14). Cards: name, details, alert text; options button labelled "Options for X" ✓. Dragging has a TalkBack alternative: custom actions "Move to …" ✓ and a "Move to…" sheet ✓.
5. **Action bar**: icon-only buttons with `semanticLabel` and long-press tooltips, 72×48 dp ✓.
6. **Reading state**: live region "Reading the label…" ✓.
7. **Form**: section labels are headers ✓; Required helper under Name ✓; steppers have tooltips "Fewer/More" ✓ but value changes are silent (R14); date field lacks a button role (R15).
8. **Barcode screen**: instruction text and "No barcode? Take a photo" ✓; camera-error state missing (R3).
9. **Doctor page**: large type, headers per section ✓.

### ARIA (Flutter Semantics) Checklist
| Check | Status |
|-------|--------|
| Decorative images excluded (logo, scan frame, thumbnails) | ✓ |
| Meaningful images labelled (box photo, help images) | ✓ |
| Headers marked | ✓ |
| Expanded/collapsed state on foldable sections | ✓ |
| Live regions for async status | ✓ reading; ✗ stepper values, save failures |
| Tap targets ≥ 48 dp | ✓ (guideline tests) |
| Text contrast ≥ 4.5:1 light/dark and with wallpaper colours | ✓ (tests) |
| Reduced motion respected | ✓ scan sweep |
| 200% text size without overflow | ✓ (per the 2026-10-28 review) |
| Real-device TalkBack pass | ✗ still "to do" per `design/accessibility-review-2026-10-28.md` |

### Recommendations
| # | Issue | File(s) | Fix |
|---|-------|---------|-----|
| A1 | Header label "Morning, 3" (R14) | `profile_screen.dart:1014` | Use the `medicineCount` plural. |
| A2 | Stepper value not announced (R14) | `medicine_form_screen.dart:569` | Live region. |
| A3 | Date field role (R15) | `medicine_form_screen.dart:500` | `Semantics(button: true)`. |
| A4 | Supply warning colour shared with Morning (D1) | `profile_screen.dart` | Text and icon already carry meaning ✓; the separate colour helps low-vision users scanning by colour. |

### Verdict Details
- Screen reader support: PASS
- Touch/target size: PASS
- Contrast: PASS
- Motion: PASS
- Real-device verification: OUTSTANDING
