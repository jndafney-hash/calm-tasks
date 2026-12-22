import 'dart:io';
import 'dart:math';

import 'package:calm_tasks/data/backup.dart';
import 'package:calm_tasks/data/backup_crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('lock'));
  tearDown(() => dir.deleteSync(recursive: true));

  test(
    'lock and unlock round trip; wrong password and tampering fail',
    () async {
      final r = Random(1);
      // A bit over two chunks.
      final data = List.generate((1 << 21) + 777, (_) => r.nextInt(256));
      final plain = File('${dir.path}/plain')..writeAsBytesSync(data);
      final key = await BackupKey.fromPassword(
        'correct horse',
        iterations: 2000,
      );
      expect(BackupKey.decode(key.encode())!.key, key.key);

      final locked = File('${dir.path}/locked');
      await lockBackup(plain, locked, key);
      expect(await isLockedBackup(locked), isTrue);
      expect(await isLockedBackup(plain), isFalse);
      expect(locked.readAsBytesSync().length, greaterThan(data.length));

      final out = File('${dir.path}/out');
      await unlockBackup(locked, out, 'correct horse');
      expect(out.readAsBytesSync(), data);

      await expectLater(
        unlockBackup(locked, File('${dir.path}/bad'), 'wrong'),
        throwsA(
          isA<BackupException>().having(
            (e) => e.message,
            'm',
            contains('password'),
          ),
        ),
      );
      expect(File('${dir.path}/bad').existsSync(), isFalse);

      // A flipped byte, or the end cut off, is caught.
      final bytes = locked.readAsBytesSync();
      final flipped = File('${dir.path}/flipped')
        ..writeAsBytesSync([...bytes]..[bytes.length - 100] ^= 1);
      await expectLater(
        unlockBackup(flipped, File('${dir.path}/x'), 'correct horse'),
        throwsA(isA<BackupException>()),
      );
      final cut = File('${dir.path}/cut')
        ..writeAsBytesSync(
          bytes.sublist(0, bytes.length - (bytes.length - 40) ~/ 2),
        );
      await expectLater(
        unlockBackup(cut, File('${dir.path}/y'), 'correct horse'),
        throwsA(isA<BackupException>()),
      );
    },
  );
}
