import 'dart:io';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'l10n/l10n.dart';
import 'data/archive_repository.dart';
import 'data/encrypted_file_store.dart';
import 'data/key_provider.dart';
import 'data/photo_store.dart';
import 'notify/local_notifications.dart';
import 'notify/supply_notifier.dart';
import 'scan/aifa_asset_catalog.dart';
import 'scan/photo_barcode_reader.dart';
import 'scan/mlkit_label_reader.dart';
import 'scan/photo_scanner.dart';
import 'security/device_lock.dart';
import 'ui/barcode_scan_screen.dart';
import 'ui/device_backup_files.dart';
import 'ui/recovery_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _start();
}

/// Opens the archive and shows the app, or the recovery screen when the
/// archive can't be opened, whatever the reason.
Future<void> _start({bool startedAgain = false}) async {
  final dir = await getApplicationSupportDirectory();
  final keys = SecureStorageKeyProvider();
  final store = EncryptedFileStore(file: File('${dir.path}/archive.enc'), keys: keys);
  final photos = EncryptedPhotoStore(directory: Directory('${dir.path}/photos'), keys: keys);

  final ArchiveRepository repository;
  try {
    repository = await ArchiveRepository.open(store, photos: photos);
  } catch (e) {
    final problem = e is ArchiveDecryptionException ? e.problem : ArchiveProblem.other;
    runApp(
      RecoveryApp(
        problem: problem,
        onTryAgain: _start,
        onStartAgain: () async {
          // The old file is kept, renamed, in case it can be opened later.
          await store.setAside(DateTime.now());
          if (problem == ArchiveProblem.keyUnavailable) {
            try {
              await keys.reset();
            } catch (_) {
              // Opening again shows the recovery screen if the key is still stuck.
            }
          }
          await _start(startedAgain: true);
        },
      ),
    );
    return;
  }
  // After starting again, go straight to the empty screen with Import a backup.
  if (startedAgain) await saved(repository.completeOnboarding());

  final picker = ImagePicker();
  final phoneColours = await _wallpaperColours();
  runApp(
    MedicineArchiveApp(
      repository: repository,
      scanner: PhotoScanner(
        reader: MlKitLabelReader(),
        barcodes: PhotoBarcodeReader(),
        catalog: bundledAifaCatalog(),
      ),
      scanBarcode: scanBarcodeLive,
      authenticate: deviceLock(reason: () => systemL10n().unlockReason),
      backupFiles: const DeviceBackupFiles(),
      phoneColours: phoneColours,
      takePhoto: () async {
        final photo = await picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 2000,
          imageQuality: 85,
        );
        return photo?.path;
      },
    ),
  );
  await _startSupplyNotifications(repository);
}

/// Running low notifications. Without them the app works as before.
Future<void> _startSupplyNotifications(ArchiveRepository repository) async {
  try {
    final notifications = await LocalNotifications.start();
    SupplyNotifier(repository: repository, notifications: notifications).start();
  } catch (_) {
    // The list still shows what is running low.
  }
}

/// The wallpaper's colours on Android 12 and later; null on older phones.
Future<PhoneColours?> _wallpaperColours() async {
  try {
    final palette = await DynamicColorPlugin.getCorePalette();
    if (palette == null) return null;
    return (
      light: palette.toColorScheme(),
      dark: palette.toColorScheme(brightness: Brightness.dark),
    );
  } on PlatformException {
    return null;
  }
}
