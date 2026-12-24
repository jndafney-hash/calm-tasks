import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/companion_sync.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Future<TaskStore> _store() async {
  final s = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 24, 9),
  );
  await s.load(seed: false);
  return s;
}

void main() {
  test('hotspot search stays on this phone\'s own private networks', () {
    final h = companionScanHosts([
      '10.92.7.1',
      '8.8.8.8',
      '100.64.0.2',
      '192.168.1.20',
    ], skip: '192.168.1.5');
    expect(h, contains('10.92.7.44'));
    expect(h, isNot(contains('10.92.7.1')));
    expect(h, contains('192.168.1.6'));
    expect(h, isNot(contains('192.168.1.5')));
    expect(
      h.any((x) => x.startsWith('8.8.') || x.startsWith('100.64.')),
      isFalse,
    );
    expect(h.length, 253 + 252);
  });

  test(
    'a PC that moved onto the hotspot is found and its address saved',
    () async {
      final s = await _store();
      final l = await s.addList('Gaming', kind: ListKind.project);
      const link = CompanionLink('192.168.1.5', 47823, 'tok');
      await saveGaming(
        s,
        l.id,
        const GamingData(
          devices: [Device(id: 'pc', name: 'Desk PC', companion: link)],
        ),
      );
      fetchReport = (_) async => null;
      findMoved = (k) async => (
        CompanionLink('10.92.7.44', k.port, k.token),
        <String, Object?>{'protocol': 1, 'name': 'Desk PC'},
      );
      final n = await autoRefreshCompanions(
        s,
        l.id,
        () => gamingOf(s, l.id),
        (g) => saveGaming(s, l.id, g),
      );
      expect(n, 1);
      final saved = gamingOf(s, l.id).device('pc')!.companion!;
      expect(saved.host, '10.92.7.44');
      expect(saved.token, 'tok');
    },
  );
}
