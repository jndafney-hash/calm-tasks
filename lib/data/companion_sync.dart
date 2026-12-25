import '../core/gaming.dart';
import '../core/library.dart';
import '../platform/companion_client.dart';
import 'battery_store.dart';
import 'library_store.dart';
import 'task_store.dart';

/// Applies one companion report (build 267): device details, owned games
/// into your library, and transfers marked done once the game shows up
/// installed there.
Future<GamingData> applyReport(
  TaskStore s,
  int listId,
  GamingData data,
  Device d,
  Map<String, Object?> r,
  DateTime at,
) async {
  final n = applyCompanionReport(d, r, at);
  await LibraryStore.fromReport(s, listId, d.id, r);
  // Build 340: battery history + the background alert check's address.
  await recordBattery(s, n, at);
  await syncBatteryWatch(s, n);
  return data
      .withDevice(n)
      .withTransfers(settleTransfers(data.transfers, n.name, n.reportedGames));
}

/// Swappable in tests.
Future<Map<String, Object?>?> Function(CompanionLink) fetchReport =
    fetchCompanionReport;

/// Swappable in tests.
Future<(CompanionLink, Map<String, Object?>)?> Function(CompanionLink)
findMoved = findCompanion;

/// The saved address first; if it doesn't answer, look for the PC on
/// this phone's networks (build 279: hotspot). The link that worked is
/// returned so a moved address is saved.
Future<(CompanionLink, Map<String, Object?>)?> reachCompanion(
  CompanionLink link,
) async {
  final r = await fetchReport(link);
  if (r != null) return (link, r);
  return findMoved(link);
}

final _running = <int>{};

/// Quietly refreshes paired devices not heard from in [every] (when the
/// Gaming page opens). Unreachable ones are skipped.
Future<int> autoRefreshCompanions(
  TaskStore s,
  int listId,
  GamingData Function() read,
  Future<void> Function(GamingData) save, {
  Duration every = const Duration(minutes: 30),
}) async {
  if (!_running.add(listId)) return 0;
  var n = 0;
  try {
    for (final d in read().devices) {
      final link = d.companion;
      if (link == null) continue;
      final seen = link.lastSeen;
      if (seen != null && s.now.difference(seen) < every) continue;
      final got = await reachCompanion(link);
      if (got == null) continue;
      final (used, r) = got;
      final cur = read();
      var dev = cur.device(d.id);
      if (dev == null) continue;
      if (used.host != link.host) dev = dev.copyWith(companion: used);
      await save(await applyReport(s, listId, cur, dev, r, s.now));
      n++;
    }
  } finally {
    _running.remove(listId);
  }
  return n;
}
