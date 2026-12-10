import 'dart:convert';
import 'dart:io';

import 'archive_store.dart';
import 'key_provider.dart';
import 'sealer.dart';

export 'sealer.dart' show ArchiveDecryptionException, ArchiveProblem;

/// Saves the archive as one file encrypted with AES-256-GCM (see [Sealer]).
class EncryptedFileStore implements ArchiveStore {
  EncryptedFileStore({required this.file, required KeyProvider keys}) : _sealer = Sealer(keys);

  final File file;
  final Sealer _sealer;

  /// The write in progress, if any: the next one waits for it, so two saves
  /// never share a file.
  Future<void>? _pending;
  int _writes = 0;

  @override
  Future<Map<String, dynamic>?> read() async {
    if (!await file.exists()) return null;
    final clear = await _sealer.open(await file.readAsBytes());
    try {
      return jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
    } on Object {
      throw const ArchiveDecryptionException('Damaged archive', ArchiveProblem.damaged);
    }
  }

  @override
  Future<void> write(Map<String, dynamic> json) {
    final done = switch (_pending) {
      final previous? => previous.then((_) => _write(json)),
      null => _write(json),
    };
    late final Future<void> tail;
    tail = done.then((_) {}, onError: (_) {}).whenComplete(() {
      if (identical(_pending, tail)) _pending = null;
    });
    _pending = tail;
    return done;
  }

  Future<void> _write(Map<String, dynamic> json) async {
    final sealed = await _sealer.seal(utf8.encode(jsonEncode(json)));
    // Write to a temporary file first so a crash never leaves half an archive.
    final tmp = File('${file.path}.${_writes++}.tmp');
    try {
      await tmp.writeAsBytes(sealed, flush: true);
      await tmp.rename(file.path);
    } catch (_) {
      if (await tmp.exists()) await tmp.delete();
      rethrow;
    }
  }

  /// Moves the archive file out of the way, keeping it on the phone, so the
  /// app can start again with an empty archive. Returns the file it went to.
  Future<File?> setAside(DateTime now) async {
    if (!await file.exists()) return null;
    final stamp = now.toIso8601String().replaceAll(RegExp(r'[^0-9]'), '').substring(0, 14);
    return file.rename('${file.parent.path}/archive-set-aside-$stamp.enc');
  }
}
