import 'package:calm_tasks/core/update_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses what CI writes', () {
    final i = UpdateInfo.parse(
      '{"build": 7, "apk": "https://github.com/x/y/releases/download/latest/CalmTasks.apk", "commit": "abc1234"}',
    )!;
    expect(i.build, 7);
    expect(i.commit, 'abc1234');
    expect(i.isNewerThan(6), isTrue);
    expect(i.isNewerThan(7), isFalse);
    expect(i.isNewerThan(0), isFalse, reason: 'local builds never nag');
  });

  test('rejects anything else', () {
    expect(UpdateInfo.parse('not json'), isNull);
    expect(UpdateInfo.parse('[]'), isNull);
    expect(UpdateInfo.parse('{"build": "7", "apk": "https://a"}'), isNull);
    expect(UpdateInfo.parse('{"build": 7, "apk": "http://insecure"}'), isNull);
  });
}
