import 'package:calm_tasks/core/palette.dart';
import 'package:calm_tasks/ui/habits/habit_style.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('icons: no repeats, every grouped icon can be stored', () {
    expect(habitIcons.toSet(), hasLength(habitIcons.length));
    final grouped = {for (final (_, g) in habitIconGroups) ...g};
    expect(grouped.difference(habitIcons.toSet()), isEmpty);
    // Every stored icon appears in some group, so it can be picked again.
    expect(habitIcons.toSet().difference(grouped), isEmpty);
    // Old indexes keep their icons (stored on habits since build 7).
    expect(habitIcons.length, greaterThan(90));
  });

  test('colour grid is full and has no repeats', () {
    final all = [for (final f in colorFamilies) ...f];
    expect(all.toSet(), hasLength(all.length));
    expect(colorFamilies.every((f) => f.length == 5), isTrue);
  });
}
