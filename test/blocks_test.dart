import 'package:calm_tasks/core/blocks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('default blocks, then saved ones kept in sync with sections', () {
    final d = resolveBlocks(null, sectionIds: [5, 6], hasLooseTasks: false);
    expect(d.map((b) => b.key), [
      'tasks:',
      'tasks:5',
      'tasks:6',
      'notes:',
      'files:',
    ]);

    final saved = [
      const ProjectBlock(BlockKind.notes),
      const ProjectBlock(BlockKind.shopping, sectionId: 6),
      const ProjectBlock(BlockKind.tasks, sectionId: 9), // deleted section
    ];
    final r = resolveBlocks(
      parseBlocks(encodeBlocks(saved)),
      sectionIds: [5, 6],
      hasLooseTasks: true,
    );
    expect(r.map((b) => b.key), ['tasks:', 'notes:', 'shopping:6', 'tasks:5']);
    expect(parseBlocks(''), isNull);
    expect(parseBlocks('[]'), isEmpty);
  });
}
