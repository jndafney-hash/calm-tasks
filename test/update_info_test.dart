import 'package:calm_tasks/core/update_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sha =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
  const apk = '$releaseBase/CalmTasks.apk';

  test('parses what CI writes', () {
    final i = UpdateInfo.parse(
      '{"build": 7, "apk": "$apk", "commit": "abc1234", "sha256": "$sha"}',
    )!;
    expect(i.build, 7);
    expect(i.commit, 'abc1234');
    expect(i.sha256, sha);
    expect(i.isNewerThan(6), isTrue);
    expect(i.isNewerThan(7), isFalse);
    expect(i.isNewerThan(0), isFalse, reason: 'local builds never nag');
  });

  test('rejects anything else', () {
    expect(UpdateInfo.parse('not json'), isNull);
    expect(UpdateInfo.parse('[]'), isNull);
    expect(
      UpdateInfo.parse('{"build": "7", "apk": "$apk", "sha256": "$sha"}'),
      isNull,
    );
    // Not this app's own release.
    expect(
      UpdateInfo.parse(
        '{"build": 7, "apk": "https://evil.example/a.apk", "sha256": "$sha"}',
      ),
      isNull,
    );
    expect(
      UpdateInfo.parse(
        '{"build": 7, "apk": "$releaseBase/../../x.apk", "sha256": "$sha"}',
      ),
      isNull,
    );
    // No or bad checksum.
    expect(UpdateInfo.parse('{"build": 7, "apk": "$apk"}'), isNull);
    expect(
      UpdateInfo.parse('{"build": 7, "apk": "$apk", "sha256": "abc"}'),
      isNull,
    );
  });
}
