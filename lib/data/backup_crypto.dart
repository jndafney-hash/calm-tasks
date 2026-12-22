import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'backup.dart';

/// Password-protected backups: the normal backup file, encrypted.
///
///     "CALMTASKS-LOCKED\n"   magic
///     u8                     version (1)
///     u32 big-endian         PBKDF2-HMAC-SHA256 iterations
///     16 bytes               salt
///     chunks until the end:  u32 length, 12-byte nonce, AES-256-GCM
///                            ciphertext + 16-byte tag
///
/// Each chunk's tag also covers its number and whether it is the last
/// (AAD), so chunks can't be reordered, dropped or cut off unnoticed.
const lockedMagic = 'CALMTASKS-LOCKED\n';
const defaultIterations = 310000;
const _chunk = 1 << 20;

final _gcm = AesGcm.with256bits();

/// A key made from a password (kept on the phone for automatic backups,
/// so they can be locked without asking).
class BackupKey {
  const BackupKey(this.salt, this.iterations, this.key);

  final List<int> salt;
  final int iterations;
  final List<int> key;

  static Future<BackupKey> fromPassword(
    String password, {
    List<int>? salt,
    int iterations = defaultIterations,
  }) async {
    final s = salt ?? _random(16);
    final k = await Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    ).deriveKeyFromPassword(password: password, nonce: s);
    return BackupKey(s, iterations, await k.extractBytes());
  }

  String encode() => '${base64Encode(salt)}:$iterations:${base64Encode(key)}';

  static BackupKey? decode(String? s) {
    final p = s?.split(':');
    if (p == null || p.length != 3) return null;
    try {
      return BackupKey(base64Decode(p[0]), int.parse(p[1]), base64Decode(p[2]));
    } on FormatException {
      return null;
    }
  }
}

List<int> _random(int n) {
  final r = Random.secure();
  return List.generate(n, (_) => r.nextInt(256));
}

List<int> _aad(int index, bool last) =>
    (ByteData(5)
          ..setUint32(0, index)
          ..setUint8(4, last ? 1 : 0))
        .buffer
        .asUint8List();

/// Whether [f] is a password-protected backup.
Future<bool> isLockedBackup(File f) async {
  final magic = utf8.encode(lockedMagic);
  final raf = await f.open();
  try {
    final head = await raf.read(magic.length);
    if (head.length < magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (head[i] != magic[i]) return false;
    }
    return true;
  } finally {
    await raf.close();
  }
}

/// Encrypts backup [input] into [output] with [key].
Future<void> lockBackup(File input, File output, BackupKey key) async {
  final secret = SecretKey(key.key);
  final raf = await input.open();
  final sink = output.openWrite();
  try {
    final head = ByteData(5)
      ..setUint8(0, 1)
      ..setUint32(1, key.iterations);
    sink
      ..add(utf8.encode(lockedMagic))
      ..add(head.buffer.asUint8List())
      ..add(key.salt);
    final total = await raf.length();
    var index = 0;
    var done = 0;
    do {
      final plain = await raf.read(_chunk);
      done += plain.length;
      final last = done >= total;
      final box = await _gcm.encrypt(
        plain,
        secretKey: secret,
        nonce: _random(12),
        aad: _aad(index++, last),
      );
      final body = [...box.nonce, ...box.cipherText, ...box.mac.bytes];
      sink
        ..add((ByteData(4)..setUint32(0, body.length)).buffer.asUint8List())
        ..add(body);
    } while (done < total);
  } finally {
    await raf.close();
    await sink.close();
  }
}

/// Decrypts locked backup [input] into [output]. Throws
/// [BackupException] for a wrong password or a damaged file.
Future<void> unlockBackup(File input, File output, String password) async {
  final raf = await input.open();
  final sink = output.openWrite();
  var ok = false;
  try {
    final magic = utf8.encode(lockedMagic);
    final head = await raf.read(magic.length + 5 + 16);
    if (head.length < magic.length + 21) {
      throw const BackupException('The backup file is damaged.');
    }
    final hd = ByteData.sublistView(head);
    if (hd.getUint8(magic.length) != 1) {
      throw const BackupException(
        'This backup is from a newer Calm Tasks. Update the app first.',
      );
    }
    final iterations = hd.getUint32(magic.length + 1);
    if (iterations < 1000 || iterations > 10000000) {
      throw const BackupException('The backup file is damaged.');
    }
    final salt = head.sublist(magic.length + 5);
    final key = await BackupKey.fromPassword(
      password,
      salt: salt,
      iterations: iterations,
    );
    final secret = SecretKey(key.key);
    final total = await raf.length();
    var index = 0;
    while (true) {
      final lenBytes = await raf.read(4);
      if (lenBytes.isEmpty) break;
      if (lenBytes.length < 4) {
        throw const BackupException('The backup file is cut short.');
      }
      final len = ByteData.sublistView(lenBytes).getUint32(0);
      if (len < 28 || len > _chunk + 64) {
        throw const BackupException('The backup file is damaged.');
      }
      final body = await raf.read(len);
      if (body.length < len) {
        throw const BackupException('The backup file is cut short.');
      }
      final last = await raf.position() >= total;
      try {
        final plain = await _gcm.decrypt(
          SecretBox(
            body.sublist(12, len - 16),
            nonce: body.sublist(0, 12),
            mac: Mac(body.sublist(len - 16)),
          ),
          secretKey: secret,
          aad: _aad(index, last),
        );
        sink.add(plain);
      } on SecretBoxAuthenticationError {
        throw BackupException(
          index == 0
              ? 'That password doesn’t match this backup.'
              : 'The backup file is damaged.',
        );
      }
      index++;
      if (last) {
        ok = true;
        break;
      }
    }
    if (!ok) throw const BackupException('The backup file is cut short.');
  } finally {
    await raf.close();
    await sink.close();
    if (!ok && await output.exists()) await output.delete();
  }
}
