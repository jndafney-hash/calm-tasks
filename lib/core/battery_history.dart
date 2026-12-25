/// Build 340: a device's recent battery readings (from Calm Companion
/// reports, in the app and from the background alert check) and the time
/// left / time to full worked out from them. Pure Dart.
library;

typedef BatterySample = ({DateTime at, int percent, bool charging});

const batteryKeep = Duration(hours: 6);

/// Adds [s], keeping the last [batteryKeep] (at most [max]); a reading
/// within a minute of the newest one replaces it.
List<BatterySample> addBatterySample(
  List<BatterySample> list,
  BatterySample s, {
  int max = 96,
}) {
  final out = [
    for (final x in list)
      if (s.at.difference(x.at) < batteryKeep &&
          (x.at.difference(s.at).inSeconds.abs() >= 60))
        x,
    s,
  ]..sort((a, b) => a.at.compareTo(b.at));
  return out.length > max ? out.sublist(out.length - max) : out;
}

/// Minutes until empty (or full when [toFull]); null until two readings
/// at least 5 min apart, in the same charging state, show the % moving.
({int minutes, bool toFull})? batteryEta(
  List<BatterySample> h, {
  DateTime? now,
}) {
  if (h.length < 2) return null;
  final last = h.last;
  if (now != null && now.difference(last.at) > const Duration(hours: 1)) {
    return null;
  }
  // The newest stretch in the same state, within 3 h.
  var i = h.length - 1;
  while (i > 0 &&
      h[i - 1].charging == last.charging &&
      last.at.difference(h[i - 1].at) <= const Duration(hours: 3)) {
    i--;
  }
  final first = h[i];
  final mins = last.at.difference(first.at).inSeconds / 60;
  final moved = last.percent - first.percent;
  if (mins < 5 || moved.abs() < 1) return null;
  final rate = moved / mins; // % per minute
  if (last.charging) {
    if (rate <= 0 || last.percent >= 100) return null;
    return (
      minutes: ((100 - last.percent) / rate).round().clamp(1, 2880),
      toFull: true,
    );
  }
  if (rate >= 0) return null;
  return (
    minutes: (last.percent / -rate).round().clamp(1, 2880),
    toFull: false,
  );
}

/// "1 h 50 min", "48 min".
String etaText(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return '$m min';
  if (m == 0) return '$h h';
  return '$h h $m min';
}

/// [[epochSeconds, percent, charging 0/1], ...]
List<List<int>> encodeBattery(List<BatterySample> h) => [
  for (final s in h)
    [s.at.millisecondsSinceEpoch ~/ 1000, s.percent, s.charging ? 1 : 0],
];

List<BatterySample> decodeBattery(Object? j) => [
  if (j is List)
    for (final e in j)
      if (e is List && e.length >= 2 && e[0] is num && e[1] is num)
        (
          at: DateTime.fromMillisecondsSinceEpoch((e[0] as num).toInt() * 1000),
          percent: (e[1] as num).round().clamp(0, 100),
          charging: e.length > 2 && e[2] == 1,
        ),
]..sort((a, b) => a.at.compareTo(b.at));

/// Low/full alert choices for one device.
class BatteryAlert {
  const BatteryAlert({this.low = false, this.level = 20, this.full = false});
  final bool low;
  final int level;
  final bool full;

  bool get any => low || full;

  static const levels = [10, 15, 20, 30];

  BatteryAlert copyWith({bool? low, int? level, bool? full}) => BatteryAlert(
    low: low ?? this.low,
    level: level ?? this.level,
    full: full ?? this.full,
  );

  Map<String, Object> toJson() => {'low': low, 'level': level, 'full': full};

  factory BatteryAlert.fromJson(Object? j) => j is Map
      ? BatteryAlert(
          low: j['low'] == true,
          level: j['level'] is num ? (j['level'] as num).toInt() : 20,
          full: j['full'] == true,
        )
      : const BatteryAlert();
}
