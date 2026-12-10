import 'package:cryptography/cryptography.dart';

import 'key_provider.dart';

/// Why the archive couldn't be opened, so the app can say it in its own words.
enum ArchiveProblem {
  /// The phone didn't hand over the key (secure storage failed).
  keyUnavailable,

  /// The file was written by a newer or unknown version of the app.
  unknownFormat,

  /// The key doesn't open the file, or the file is damaged.
  damaged,

  /// Anything else.
  other,
}

class ArchiveDecryptionException implements Exception {
  const ArchiveDecryptionException(this.message, [this.problem = ArchiveProblem.damaged]);

  /// The problem in English, for logs.
  final String message;
  final ArchiveProblem problem;

  @override
  String toString() => 'ArchiveDecryptionException: $message';
}

/// Encrypts and decrypts bytes with AES-256-GCM.
///
/// Sealed layout: a version byte, then nonce (12 bytes), ciphertext and MAC
/// (16 bytes). Every seal uses a fresh nonce, and the MAC makes any change
/// to the bytes fail on open.
class Sealer {
  const Sealer(this.keys);

  final KeyProvider keys;

  static const _version = 1;
  static final _cipher = AesGcm.with256bits();

  Future<SecretKey> _secretKey() async {
    final List<int> key;
    try {
      key = await keys.key();
    } catch (e) {
      throw ArchiveDecryptionException('Key unavailable: $e', ArchiveProblem.keyUnavailable);
    }
    return SecretKey(key);
  }

  Future<List<int>> seal(List<int> clear) async {
    final box = await _cipher.encrypt(clear, secretKey: await _secretKey());
    return [_version, ...box.concatenation()];
  }

  Future<List<int>> open(List<int> sealed) async {
    if (sealed.isEmpty || sealed.first != _version) {
      throw const ArchiveDecryptionException(
        'Unknown archive format',
        ArchiveProblem.unknownFormat,
      );
    }
    try {
      final box = SecretBox.fromConcatenation(
        sealed.sublist(1),
        nonceLength: _cipher.nonceLength,
        macLength: _cipher.macAlgorithm.macLength,
      );
      return await _cipher.decrypt(box, secretKey: await _secretKey());
    } on SecretBoxAuthenticationError {
      throw const ArchiveDecryptionException('Wrong key or damaged archive');
    } on ArgumentError {
      throw const ArchiveDecryptionException('Damaged archive');
    }
  }
}
