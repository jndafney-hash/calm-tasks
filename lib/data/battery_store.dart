import 'dart:async';
import 'dart:convert';

import '../core/battery_history.dart';
import '../core/gaming.dart';
import '../platform/notifications.dart';
import 'task_store.dart';

/// Build 340: battery readings and alert choices per device (prefs), and
/// the background check (BatteryWatch.kt) kept in step with them.
String _histKey(String id) => 'battery.hist.$id';
String _alertKey(String id) => 'battery.alert.$id';

List<BatterySample> batteryHistory(TaskStore s, String deviceId) =>
    decodeBattery(s.prefJson(_histKey(deviceId)));

Future<void> saveBatteryHistory(
  TaskStore s,
  String deviceId,
  List<BatterySample> h,
) => s.setQuietPref(_histKey(deviceId), jsonEncode(encodeBattery(h)));

/// Keeps the device's current reading (from its health report).
Future<List<BatterySample>> recordBattery(
  TaskStore s,
  Device d,
  DateTime at,
) async {
  final p = d.health['batteryPercent'];
  final h = batteryHistory(s, d.id);
  if (p is! num) return h;
  final next = addBatterySample(h, (
    at: at,
    percent: p.round().clamp(0, 100),
    charging: d.health['charging'] == true,
  ));
  await saveBatteryHistory(s, d.id, next);
  return next;
}

/// Adds the readings the background check took.
Future<List<BatterySample>> mergeBackgroundBattery(
  TaskStore s,
  String deviceId,
) async {
  var h = batteryHistory(s, deviceId);
  final got = await Notifications.batterySamples(deviceId);
  if (got.isEmpty) return h;
  for (final x in decodeBattery(got)) {
    h = addBatterySample(h, x);
  }
  await saveBatteryHistory(s, deviceId, h);
  return h;
}

BatteryAlert batteryAlertOf(TaskStore s, String deviceId) =>
    BatteryAlert.fromJson(s.prefJson(_alertKey(deviceId)));

Future<void> setBatteryAlert(TaskStore s, Device d, BatteryAlert a) async {
  await s.setPref(_alertKey(d.id), jsonEncode(a.toJson()));
  await syncBatteryWatch(s, d);
}

/// Tells the background check about [d] (its address can change), or
/// stops checking it. The pairing token stays on this phone.
Future<void> syncBatteryWatch(TaskStore s, Device d) async {
  final a = batteryAlertOf(s, d.id);
  final link = d.companion;
  if (!a.any || link == null) {
    unawaited(Notifications.setBatteryWatch(d.id, null));
    return;
  }
  unawaited(
    Notifications.setBatteryWatch(
      d.id,
      jsonEncode({
        'i': d.id,
        'n': d.displayName,
        'h': link.host,
        'p': link.port,
        't': link.token,
        'low': a.low ? a.level : -1,
        'full': a.full,
      }),
    ),
  );
}
