import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'archive_store.dart';
import 'backup.dart';
import 'models.dart';
import 'photo_store.dart';
import 'tags.dart';

export 'models.dart';

/// A change that could not be written to the phone. The repository has
/// already put everything back as it was before the change.
class SaveFailedException implements Exception {
  const SaveFailedException(this.cause);
  final Object cause;

  @override
  String toString() => 'SaveFailedException: $cause';
}

/// Waits for a change; false when it couldn't be saved. The failure has
/// already been reported through [ArchiveRepository.saveFailures].
Future<bool> saved(Future<void> change) async {
  try {
    await change;
    return true;
  } on SaveFailedException {
    return false;
  }
}

/// Days without a backup before the reminder shows, and how long "Later"
/// puts it off.
const backupReminderAfter = Duration(days: 30);
const backupReminderSnooze = Duration(days: 7);

/// Profiles and their medicines. Every change is saved to the store at once.
class ArchiveRepository extends ChangeNotifier {
  ArchiveRepository._(this._store, this._photos);

  final ArchiveStore _store;
  final PhotoStore _photos;
  final List<Profile> _profiles = [];
  final List<Medicine> _medicines = [];
  bool _onboarded = false;
  bool _phoneColours = false;

  /// When a backup was last exported from this phone, whether anything
  /// changed since, and until when the person put the reminder off. Kept on
  /// this phone, not in backups.
  DateTime? _lastBackupAt;
  bool _changedSinceBackup = false;
  DateTime? _backupSnoozedUntil;

  /// The change being saved, if any: the next one waits for it, so two are
  /// never saved at once. Null while nothing is being saved (a future kept
  /// across idle times would tie every save to the zone that made it).
  Future<void>? _pending;

  final _saveFailures = StreamController<SaveFailedException>.broadcast();

  /// Every change that couldn't be saved (and was undone), so the app can
  /// say so wherever it was made.
  Stream<SaveFailedException> get saveFailures => _saveFailures.stream;

  /// Per profile, the sections of the Taking list the person folded away.
  /// No tag is stored as '' (a real tag is never empty).
  final Map<String, Set<String>> _folded = {};

  /// Per medicine, when its last "running low" notification was shown (or
  /// is due, if that is still ahead). Kept on this phone, not in backups.
  final Map<String, DateTime> _supplyAlerts = {};

  static Future<ArchiveRepository> open(ArchiveStore store, {PhotoStore? photos}) async {
    final repo = ArchiveRepository._(store, photos ?? MemoryPhotoStore());
    final json = await store.read();
    if (json != null) {
      repo._profiles.addAll(
        (json['profiles'] as List).map((p) => Profile.fromJson(p as Map<String, dynamic>)),
      );
      repo._medicines.addAll(
        (json['medicines'] as List).map((m) => Medicine.fromJson(m as Map<String, dynamic>)),
      );
      // Archives from before the welcome screens: anyone with profiles has
      // already found their way around.
      repo._onboarded = json['onboarded'] as bool? ?? repo._profiles.isNotEmpty;
      repo._phoneColours = json['phoneColours'] as bool? ?? false;
      repo._lastBackupAt = DateTime.tryParse(json['lastBackupAt'] as String? ?? '');
      repo._backupSnoozedUntil = DateTime.tryParse(json['backupSnoozedUntil'] as String? ?? '');
      // Archives from before the reminder count as changed if they hold anything.
      repo._changedSinceBackup = json['changedSinceBackup'] as bool? ?? repo._medicines.isNotEmpty;
      for (final MapEntry(:key, :value)
          in (json['folded'] as Map<String, dynamic>? ?? const {}).entries) {
        repo._folded[key] = {for (final t in value as List) t as String};
      }
      for (final MapEntry(:key, :value)
          in (json['supplyAlerts'] as Map<String, dynamic>? ?? const {}).entries) {
        if (DateTime.tryParse(value as String? ?? '') case final at?) repo._supplyAlerts[key] = at;
      }
    }
    return repo;
  }

  /// Whether to show the welcome screens: only at the very first start.
  bool get needsOnboarding => !_onboarded;

  Future<void> completeOnboarding() => _commit(() => _onboarded = true, data: false);

  /// Whether the app takes its colours from the phone's wallpaper (Android
  /// 12 and later) instead of the teal brand. Off unless the person asks.
  /// Belongs to this phone, so backups don't carry it.
  bool get phoneColours => _phoneColours;

  Future<void> setPhoneColours(bool on) => _commit(() => _phoneColours = on, data: false);

  /// When the last backup was exported from this phone, or null.
  DateTime? get lastBackupAt => _lastBackupAt;

  /// Whether to remind the person to export a backup on [now]: there are
  /// medicines that changed since the last backup, the last one is old or
  /// missing, and the reminder isn't put off.
  bool needsBackupReminder(DateTime now) {
    if (!_changedSinceBackup || _medicines.isEmpty) return false;
    if (_backupSnoozedUntil case final until? when now.isBefore(until)) return false;
    final last = _lastBackupAt;
    return last == null || now.difference(last) >= backupReminderAfter;
  }

  /// A backup was just exported, holding everything as it is now.
  Future<void> markBackedUp(DateTime at) => _commit(() {
    _lastBackupAt = at;
    _changedSinceBackup = false;
    _backupSnoozedUntil = null;
  }, data: false);

  /// "Later" on the reminder.
  Future<void> snoozeBackupReminder(DateTime now) =>
      _commit(() => _backupSnoozedUntil = now.add(backupReminderSnooze), data: false);

  /// The sections of [profileId]'s list that are folded: their tags, with
  /// null for No tag. Kept on this phone, not in backups.
  Set<String?> foldedSections(String profileId) => {
    for (final t in _folded[profileId] ?? const <String>{}) t.isEmpty ? null : t,
  };

  Future<void> setSectionFolded(String profileId, String? tag, bool folded) => _commit(() {
    final set = _folded.putIfAbsent(profileId, () => {});
    folded ? set.add(tag ?? '') : set.remove(tag ?? '');
    if (set.isEmpty) _folded.remove(profileId);
  }, data: false);

  /// Per medicine id, when its last running low notification was shown or
  /// is due (see `SupplyAlerts`).
  Map<String, DateTime> get supplyAlerts => Map.unmodifiable(_supplyAlerts);

  Future<void> setSupplyAlerts(Map<String, DateTime> alerts) => _commit(() {
    _supplyAlerts
      ..clear()
      ..addAll(alerts);
  }, data: false);

  /// Every medicine of every profile, archived ones too.
  List<Medicine> get allMedicines => List.unmodifiable(_medicines);

  /// All profiles, sorted by name.
  List<Profile> get profiles => List.unmodifiable(
    [..._profiles]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
  );

  /// The medicines of one profile, sorted by name: the ones being taken, or
  /// with [archived] the ones the person stopped taking.
  List<Medicine> medicinesOf(String profileId, {bool archived = false}) => List.unmodifiable(
    _medicines.where((m) => m.profileId == profileId && m.archived == archived).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
  );

  Future<Profile> createProfile(String name) async {
    final profile = Profile(id: _newId(), name: _requireName(name));
    await _commit(() => _profiles.add(profile));
    return profile;
  }

  Future<void> deleteProfile(String profileId) async {
    final gone = _medicines.where((m) => m.profileId == profileId).toList();
    await _commit(() {
      _profiles.removeWhere((p) => p.id == profileId);
      _medicines.removeWhere((m) => m.profileId == profileId);
      _folded.remove(profileId);
    });
    for (final m in gone) {
      if (m.hasPhoto) await _photos.delete(m.id);
    }
  }

  Future<Medicine> addMedicine(
    String profileId, {
    required String name,
    int? quantity,
    String unit = '',
    String strength = '',
    List<String> tags = const [],
    Uint8List? photo,
    double perDose = 1,
    DateTime? openedOn,
    int spareBoxes = 0,
  }) async {
    if (!_profiles.any((p) => p.id == profileId)) {
      throw ArgumentError.value(profileId, 'profileId', 'No such profile');
    }
    final medicine = _validate(
      Medicine(
        id: _newId(),
        profileId: profileId,
        name: name,
        quantity: quantity,
        unit: unit,
        strength: strength,
        tags: tags,
        hasPhoto: photo != null,
        perDose: perDose,
        openedOn: openedOn,
        spareBoxes: spareBoxes,
      ),
    );
    if (photo != null) await _photos.write(medicine.id, photo);
    try {
      await _commit(() => _medicines.add(medicine));
    } on SaveFailedException {
      if (photo != null) await _ignoreErrors(() => _photos.delete(medicine.id));
      rethrow;
    }
    return medicine;
  }

  Future<void> updateMedicine(Medicine medicine) async {
    final index = _medicines.indexWhere((m) => m.id == medicine.id);
    if (index < 0) throw ArgumentError.value(medicine.id, 'id', 'No such medicine');
    // The photo and the archive are changed only through their own methods.
    final current = _medicines[index];
    final updated = _validate(
      medicine.copyWith(hasPhoto: current.hasPhoto, archived: current.archived),
    );
    await _commit(() => _replace(updated));
  }

  Future<void> deleteMedicine(String medicineId) async {
    await _commit(() => _medicines.removeWhere((m) => m.id == medicineId));
    await _ignoreErrors(() => _photos.delete(medicineId));
  }

  /// The kept photo of [medicine]'s box, or null.
  Future<Uint8List?> photoOf(Medicine medicine) async =>
      medicine.hasPhoto ? _photos.read(medicine.id) : null;

  /// Moves a medicine to the archive (stopped taking it), or back.
  Future<void> setArchived(String medicineId, bool archived) async {
    final medicine = _find(medicineId);
    await _commit(() => _replace(medicine.copyWith(archived: archived)));
  }

  /// Replaces the tags of a medicine.
  Future<void> setTags(String medicineId, List<String> tags) async {
    final medicine = _find(medicineId);
    await _commit(() => _replace(medicine.copyWith(tags: MedicineTags.normalize(tags))));
  }

  /// Moves a medicine from the group of tag [from] to the group of tag [to]
  /// (null is the "No tag" group): [from] is swapped for [to], and its other
  /// tags are kept. Returns the tags it had, for Undo.
  Future<List<String>> moveToTag(
    String medicineId, {
    required String? from,
    required String? to,
  }) async {
    final before = _find(medicineId).tags;
    await setTags(medicineId, [...before.where((t) => t != from), ?to]);
    return before;
  }

  /// The custom tags used by a profile's medicines, archived ones too, A–Z.
  List<String> customTagsOf(String profileId) {
    final tags = <String>[];
    for (final m in _medicines.where((m) => m.profileId == profileId)) {
      for (final t in m.tags.where((t) => !MedicineTags.isFixed(t))) {
        if (!tags.any((c) => c.toLowerCase() == t.toLowerCase())) tags.add(t);
      }
    }
    return tags..sort(MedicineTags.compareCustom);
  }

  /// Keeps [bytes] as the photo of a medicine's box, encrypted.
  Future<void> setPhoto(String medicineId, Uint8List bytes) async {
    final medicine = _find(medicineId);
    await _photos.write(medicineId, bytes);
    await _commit(() => _replace(medicine.copyWith(hasPhoto: true)));
  }

  /// Deletes the kept photo and keeps the medicine.
  Future<void> removePhoto(String medicineId) async {
    final medicine = _medicines.where((m) => m.id == medicineId).firstOrNull;
    if (medicine == null) return;
    await _commit(() => _replace(medicine.copyWith(hasPhoto: false)));
    await _ignoreErrors(() => _photos.delete(medicineId));
  }

  static const _backupFormat = 'medicine-archive-backup';

  /// Everything, kept photos included, for a backup file (see [BackupCodec]).
  Future<Map<String, dynamic>> exportData() async => {
    'format': _backupFormat,
    'version': 1,
    'profiles': _profiles.map((p) => p.toJson()).toList(),
    'medicines': _medicines.map((m) => m.toJson()).toList(),
    'photos': {
      for (final m in _medicines.where((m) => m.hasPhoto))
        if (await _photos.read(m.id) case final bytes?) m.id: base64Encode(bytes),
    },
  };

  /// Replaces everything on this phone with a backup from [exportData].
  /// Throws [BackupException], changing nothing, when it isn't one, and
  /// [SaveFailedException], also changing nothing, when it can't be saved.
  ///
  /// The new photos are written before anything is replaced, and the old
  /// ones deleted only once the new archive is saved, so a failure part way
  /// leaves this phone as it was.
  Future<void> importData(Map<String, dynamic> backup) async {
    final List<Profile> profiles;
    final List<Medicine> medicines;
    final Map<String, Uint8List> photos;
    try {
      if (backup['format'] != _backupFormat) throw const FormatException();
      profiles = [
        for (final p in backup['profiles'] as List) Profile.fromJson(p as Map<String, dynamic>),
      ];
      final profileIds = {for (final p in profiles) p.id};
      final incoming = [
        for (final m in backup['medicines'] as List)
          if (Medicine.fromJson(m as Map<String, dynamic>) case final m
              when profileIds.contains(m.profileId))
            _validate(m),
      ];
      final photoData = backup['photos'] as Map<String, dynamic>? ?? const {};
      // A medicine whose id is already used on this phone (or twice in the
      // backup) gets a new one, so its photo never overwrites a kept one.
      final taken = {for (final m in _medicines) m.id};
      medicines = [];
      photos = {};
      for (final m in incoming) {
        final id = taken.contains(m.id) || !_safeId.hasMatch(m.id) ? _newId() : m.id;
        taken.add(id);
        final photo = switch (photoData[m.id]) {
          final String b64 when _safeId.hasMatch(m.id) => base64Decode(b64),
          _ => null,
        };
        if (photo != null) photos[id] = photo;
        medicines.add(m.withId(id).copyWith(hasPhoto: photo != null));
      }
    } catch (_) {
      throw const BackupException.notBackup();
    }

    final written = <String>[];
    try {
      for (final MapEntry(:key, :value) in photos.entries) {
        await _photos.write(key, value);
        written.add(key);
      }
    } catch (e) {
      for (final id in written) {
        await _ignoreErrors(() => _photos.delete(id));
      }
      throw SaveFailedException(e);
    }

    final gone = _medicines.where((m) => m.hasPhoto).map((m) => m.id).toList();
    try {
      await _commit(() {
        _profiles
          ..clear()
          ..addAll(profiles);
        _medicines
          ..clear()
          ..addAll(medicines);
        _onboarded = true;
        // What is on the phone now is exactly what the backup holds.
        _changedSinceBackup = false;
      }, data: false);
    } on SaveFailedException {
      for (final id in written) {
        await _ignoreErrors(() => _photos.delete(id));
      }
      rethrow;
    }
    for (final id in gone) {
      await _ignoreErrors(() => _photos.delete(id));
    }
  }

  Medicine _validate(Medicine m) {
    if (m.quantity case final q? when q < 0) {
      throw ArgumentError.value(m.quantity, 'quantity', 'Must not be negative');
    }
    return Medicine(
      id: m.id,
      profileId: m.profileId,
      name: _requireName(m.name),
      quantity: m.quantity,
      unit: m.unit.trim(),
      strength: m.strength.trim(),
      hasPhoto: m.hasPhoto,
      archived: m.archived,
      tags: MedicineTags.normalize(m.tags),
      perDose: m.perDose,
      openedOn: switch (m.openedOn) {
        final d? => DateTime(d.year, d.month, d.day),
        null => null,
      },
      spareBoxes: m.spareBoxes < 0 ? 0 : m.spareBoxes,
    );
  }

  static String _requireName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError.value(name, 'name', 'Must not be empty');
    return trimmed;
  }

  static final _safeId = RegExp(r'^[A-Za-z0-9_-]+$');

  static final _random = Random.secure();

  static String _newId() =>
      List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();

  Medicine _find(String medicineId) =>
      _medicines.where((m) => m.id == medicineId).firstOrNull ??
      (throw ArgumentError.value(medicineId, 'id', 'No such medicine'));

  /// Puts [medicine] in place of the one with its id, if it is still there.
  void _replace(Medicine medicine) {
    final index = _medicines.indexWhere((m) => m.id == medicine.id);
    if (index >= 0) _medicines[index] = medicine;
  }

  static Future<void> _ignoreErrors(Future<void> Function() work) async {
    try {
      await work();
    } catch (_) {
      // A photo file left behind is harmless; the archive is what counts.
    }
  }

  /// Makes [change] and saves it, after any change still being saved. If
  /// the save fails, everything is put back as it was, the failure goes to
  /// [saveFailures], and [SaveFailedException] is thrown. [data] is false
  /// for this phone's own settings, which don't call for a new backup.
  Future<void> _commit(void Function() change, {bool data = true}) {
    final done = switch (_pending) {
      final previous? => previous.then((_) => _apply(change, data)),
      null => _apply(change, data),
    };
    late final Future<void> tail;
    tail = done.then((_) {}, onError: (_) {}).whenComplete(() {
      if (identical(_pending, tail)) _pending = null;
    });
    _pending = tail;
    return done;
  }

  Future<void> _apply(void Function() change, bool data) async {
    final profiles = [..._profiles];
    final medicines = [..._medicines];
    final folded = {
      for (final MapEntry(:key, :value) in _folded.entries) key: {...value},
    };
    final supplyAlerts = {..._supplyAlerts};
    final (onboarded, phoneColours, lastBackupAt, changed, snoozed) = (
      _onboarded,
      _phoneColours,
      _lastBackupAt,
      _changedSinceBackup,
      _backupSnoozedUntil,
    );
    change();
    if (data) _changedSinceBackup = true;
    try {
      await _store.write(_toJson());
    } catch (e) {
      _profiles
        ..clear()
        ..addAll(profiles);
      _medicines
        ..clear()
        ..addAll(medicines);
      _folded
        ..clear()
        ..addAll(folded);
      _supplyAlerts
        ..clear()
        ..addAll(supplyAlerts);
      _onboarded = onboarded;
      _phoneColours = phoneColours;
      _lastBackupAt = lastBackupAt;
      _changedSinceBackup = changed;
      _backupSnoozedUntil = snoozed;
      notifyListeners();
      final failure = SaveFailedException(e);
      _saveFailures.add(failure);
      throw failure;
    }
    notifyListeners();
  }

  Map<String, dynamic> _toJson() => {
    'profiles': _profiles.map((p) => p.toJson()).toList(),
    'medicines': _medicines.map((m) => m.toJson()).toList(),
    'onboarded': _onboarded,
    'phoneColours': _phoneColours,
    'folded': {for (final MapEntry(:key, :value) in _folded.entries) key: value.toList()},
    'supplyAlerts': {
      for (final MapEntry(:key, :value) in _supplyAlerts.entries) key: value.toIso8601String(),
    },
    if (_lastBackupAt case final d?) 'lastBackupAt': d.toIso8601String(),
    'changedSinceBackup': _changedSinceBackup,
    if (_backupSnoozedUntil case final d?) 'backupSnoozedUntil': d.toIso8601String(),
  };

  @override
  void dispose() {
    _saveFailures.close();
    super.dispose();
  }
}
