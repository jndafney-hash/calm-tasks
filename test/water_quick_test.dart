import 'package:calm_tasks/core/water.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('quick amounts', () {
    expect(parseQuickAmounts(null), [16.9, 32, 64]);
    expect(parseQuickAmounts('none'), isEmpty);
    expect(parseQuickAmounts('8, 12,12 x 20 24 30'), [8, 12, 20, 24]);
    expect(encodeQuickAmounts([16.9, 32]), '16.9,32');
    expect(encodeQuickAmounts([]), 'none');
    expect(usesQuickAmounts('oz'), isTrue);
    expect(usesQuickAmounts('glasses'), isFalse);
    expect(usesQuickAmounts(''), isFalse);
  });
}
