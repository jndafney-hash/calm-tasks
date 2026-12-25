/// 3D printing (build 363): prints as pieces (Idea → Model → Sliced →
/// Printing → Done) with photos and Fails & fixes, the Filament Stash,
/// and your printers with their live status read over your Wi-Fi.
/// Pure Dart: the printer link lives in `platform/bambu_lan.dart`.
library;

import 'dart:math' as math;

import 'clay.dart' show FoundLink, safeLink;

const printStages = ['idea', 'model', 'sliced', 'printing', 'done'];
const printStageEmoji = ['💡', '🧊', '🧩', '🖨️', '✅'];

/// Common filament types, in the order the stash shows them.
const filamentTypes = [
  'PLA',
  'PLA Matte',
  'PLA Silk',
  'PLA-CF',
  'PETG',
  'TPU',
  'ABS',
  'ASA',
  'Support',
];

class PrintLog {
  const PrintLog(this.at, this.text, {this.photo});
  final DateTime at;
  final String text;
  final String? photo;

  Map<String, Object?> toJson() => {
    't': at.millisecondsSinceEpoch,
    'x': text,
    if (photo != null) 'p': photo,
  };

  static PrintLog? fromJson(Object? j) {
    if (j is! Map || j['t'] is! num || j['x'] is! String) return null;
    return PrintLog(
      DateTime.fromMillisecondsSinceEpoch((j['t'] as num).toInt()),
      j['x'] as String,
      photo: j['p'] is String ? j['p'] as String : null,
    );
  }
}

/// A fail and what fixed it (or didn't yet).
class PrintFail {
  const PrintFail(this.what, {this.fix = ''});
  final String what;
  final String fix;

  Map<String, Object?> toJson() => {'w': what, if (fix.isNotEmpty) 'f': fix};

  static PrintFail? fromJson(Object? j) => j is Map && j['w'] is String
      ? PrintFail(
          j['w'] as String,
          fix: j['f'] is String ? j['f'] as String : '',
        )
      : null;
}

class PrintJob {
  const PrintJob({
    required this.id,
    required this.name,
    this.emoji = '🧩',
    this.stage = 0,
    this.link,
    this.file,
    this.printer,
    this.spools = const [],
    this.grams = 0,
    this.minutes = 0,
    this.photos = const {},
    this.log = const [],
    this.fails = const [],
    this.started,
    this.notes = '',
  });
  final String id;
  final String name;
  final String emoji;

  /// Index in [printStages].
  final int stage;

  /// Where the design came from (MakerWorld, Printables…), https only.
  final FoundLink? link;

  /// A model file on the phone (STL/3MF/OBJ).
  final String? file;

  /// Which printer it's for ([PrinterInfo.id]).
  final String? printer;

  /// Spools it uses ([Spool.id]).
  final List<String> spools;
  final int grams;
  final int minutes;

  /// Stage → photos taken at it.
  final Map<int, List<String>> photos;
  final List<PrintLog> log;
  final List<PrintFail> fails;
  final DateTime? started;
  final String notes;

  bool get done => stage >= printStages.length - 1;
  double get progress => stage / (printStages.length - 1);

  /// The newest photo, for the card.
  String? get picture {
    for (var s = printStages.length - 1; s >= 0; s--) {
      final p = photos[s];
      if (p != null && p.isNotEmpty) return p.last;
    }
    return null;
  }

  PrintJob copyWith({
    String? name,
    String? emoji,
    int? stage,
    FoundLink? Function()? link,
    String? Function()? file,
    String? Function()? printer,
    List<String>? spools,
    int? grams,
    int? minutes,
    Map<int, List<String>>? photos,
    List<PrintLog>? log,
    List<PrintFail>? fails,
    String? notes,
  }) => PrintJob(
    id: id,
    name: name ?? this.name,
    emoji: emoji ?? this.emoji,
    stage: stage ?? this.stage,
    link: link == null ? this.link : link(),
    file: file == null ? this.file : file(),
    printer: printer == null ? this.printer : printer(),
    spools: spools ?? this.spools,
    grams: grams ?? this.grams,
    minutes: minutes ?? this.minutes,
    photos: photos ?? this.photos,
    log: log ?? this.log,
    fails: fails ?? this.fails,
    started: started,
    notes: notes ?? this.notes,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'n': name,
    'e': emoji,
    if (stage != 0) 's': stage,
    if (link != null) 'lk': link!.toJson(),
    if (file != null) 'f': file,
    if (printer != null) 'pr': printer,
    if (spools.isNotEmpty) 'sp': spools,
    if (grams != 0) 'g': grams,
    if (minutes != 0) 'm': minutes,
    if (photos.isNotEmpty)
      'ph': {for (final e in photos.entries) '${e.key}': e.value},
    if (log.isNotEmpty) 'log': [for (final l in log) l.toJson()],
    if (fails.isNotEmpty) 'fx': [for (final f in fails) f.toJson()],
    if (started != null) 'st': started!.millisecondsSinceEpoch,
    if (notes.isNotEmpty) 'no': notes,
  };

  static PrintJob? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['n'] is! String) return null;
    final ph = j['ph'];
    return PrintJob(
      id: j['id'] as String,
      name: j['n'] as String,
      emoji: j['e'] is String ? j['e'] as String : '🧩',
      stage: ((j['s'] as num?)?.toInt() ?? 0).clamp(0, printStages.length - 1),
      link: FoundLink.fromJson(j['lk']),
      file: j['f'] is String ? j['f'] as String : null,
      printer: j['pr'] is String ? j['pr'] as String : null,
      spools: [
        if (j['sp'] is List)
          for (final s in j['sp'] as List)
            if (s is String) s,
      ],
      grams: (j['g'] as num?)?.toInt() ?? 0,
      minutes: (j['m'] as num?)?.toInt() ?? 0,
      photos: {
        if (ph is Map)
          for (final e in ph.entries)
            if (int.tryParse('${e.key}') case final k? when e.value is List)
              k: [
                for (final p in e.value as List)
                  if (p is String) p,
              ],
      },
      log: [
        if (j['log'] is List)
          for (final l in j['log'] as List) ?PrintLog.fromJson(l),
      ],
      fails: [
        if (j['fx'] is List)
          for (final f in j['fx'] as List) ?PrintFail.fromJson(f),
      ],
      started: j['st'] is num
          ? DateTime.fromMillisecondsSinceEpoch((j['st'] as num).toInt())
          : null,
      notes: j['no'] is String ? j['no'] as String : '',
    );
  }
}

/// A spool of filament in the stash.
class Spool {
  const Spool({
    required this.id,
    required this.name,
    required this.color,
    this.brand = 'Bambu',
    this.type = 'PLA',
    this.grams = 1000,
    this.full = 1000,
    this.lowAt = 150,
    this.wish = false,
  });
  final String id;
  final String name;
  final int color;
  final String brand;
  final String type;

  /// Grams left on the spool.
  final int grams;

  /// A full spool's grams.
  final int full;

  /// At or under this many grams it's low.
  final int lowAt;
  final bool wish;

  bool get low => grams > 0 && grams <= lowAt;
  bool get empty => grams <= 0;
  double get left => full <= 0 ? 0 : (grams / full).clamp(0, 1);

  Spool copyWith({
    String? name,
    int? color,
    String? brand,
    String? type,
    int? grams,
    int? full,
    int? lowAt,
    bool? wish,
  }) => Spool(
    id: id,
    name: name ?? this.name,
    color: color ?? this.color,
    brand: brand ?? this.brand,
    type: type ?? this.type,
    grams: grams ?? this.grams,
    full: full ?? this.full,
    lowAt: lowAt ?? this.lowAt,
    wish: wish ?? this.wish,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'n': name,
    'c': color,
    'b': brand,
    't': type,
    'g': grams,
    if (full != 1000) 'fu': full,
    if (lowAt != 150) 'lo': lowAt,
    if (wish) 'w': true,
  };

  static Spool? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['n'] is! String) return null;
    return Spool(
      id: j['id'] as String,
      name: j['n'] as String,
      color: (j['c'] as num?)?.toInt() ?? 0xFF9E9E9E,
      brand: j['b'] is String ? j['b'] as String : 'Bambu',
      type: j['t'] is String ? j['t'] as String : 'PLA',
      grams: (j['g'] as num?)?.toInt() ?? 1000,
      full: (j['fu'] as num?)?.toInt() ?? 1000,
      lowAt: (j['lo'] as num?)?.toInt() ?? 150,
      wish: j['w'] == true,
    );
  }
}

/// One of your printers on the Wi-Fi. The access code is kept sealed in
/// the phone's keystore under [codePref], never in this JSON.
class PrinterInfo {
  const PrinterInfo({
    required this.id,
    required this.name,
    this.model = 'P1S',
    this.host = '',
    this.serial = '',
  });
  final String id;
  final String name;
  final String model;

  /// Its address on your Wi-Fi (a private IP).
  final String host;
  final String serial;

  String get codePref => 'print.code.$id';
  bool get linked => host.isNotEmpty && serial.isNotEmpty;

  PrinterInfo copyWith({
    String? name,
    String? model,
    String? host,
    String? serial,
  }) => PrinterInfo(
    id: id,
    name: name ?? this.name,
    model: model ?? this.model,
    host: host ?? this.host,
    serial: serial ?? this.serial,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'n': name,
    'm': model,
    if (host.isNotEmpty) 'h': host,
    if (serial.isNotEmpty) 's': serial,
  };

  static PrinterInfo? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['n'] is! String) return null;
    return PrinterInfo(
      id: j['id'] as String,
      name: j['n'] as String,
      model: j['m'] is String ? j['m'] as String : 'P1S',
      host: j['h'] is String && isLanHost(j['h'] as String)
          ? j['h'] as String
          : '',
      serial: j['s'] is String ? j['s'] as String : '',
    );
  }
}

/// Only addresses on your own network: 10.x, 172.16–31.x, 192.168.x.
bool isLanHost(String h) {
  final m = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$')
      .firstMatch(h.trim());
  if (m == null) return false;
  final p = [for (var i = 1; i <= 4; i++) int.parse(m.group(i)!)];
  if (p.any((x) => x > 255)) return false;
  return p[0] == 10 ||
      (p[0] == 172 && p[1] >= 16 && p[1] <= 31) ||
      (p[0] == 192 && p[1] == 168);
}

/// A printer serial: letters and digits only (it goes in a topic name).
bool isSerial(String s) => RegExp(r'^[A-Z0-9]{8,20}$').hasMatch(s.trim());

class PrintData {
  const PrintData({
    this.prints = const [],
    this.spools = const [],
    this.printers = const [],
    this.barcodes = const {},
  });
  final List<PrintJob> prints;
  final List<Spool> spools;
  final List<PrinterInfo> printers;

  /// Spool barcodes you scanned → [Spool.id].
  final Map<String, String> barcodes;

  PrintData copyWith({
    List<PrintJob>? prints,
    List<Spool>? spools,
    List<PrinterInfo>? printers,
    Map<String, String>? barcodes,
  }) => PrintData(
    prints: prints ?? this.prints,
    spools: spools ?? this.spools,
    printers: printers ?? this.printers,
    barcodes: barcodes ?? this.barcodes,
  );

  Map<String, Object?> toJson() => {
    'prints': [for (final p in prints) p.toJson()],
    'spools': [for (final s in spools) s.toJson()],
    'printers': [for (final p in printers) p.toJson()],
    if (barcodes.isNotEmpty) 'bc': barcodes,
  };

  static PrintData fromJson(Object? j) {
    if (j is! Map) return const PrintData();
    List<T> list<T>(Object? v, T? Function(Object?) f) => [
      if (v is List)
        for (final e in v) ?f(e),
    ];
    return PrintData(
      prints: list(j['prints'], PrintJob.fromJson),
      spools: list(j['spools'], Spool.fromJson),
      printers: list(j['printers'], PrinterInfo.fromJson),
      barcodes: {
        if (j['bc'] is Map)
          for (final e in (j['bc'] as Map).entries)
            if (e.key is String && e.value is String)
              e.key as String: e.value as String,
      },
    );
  }

  PrintJob? print(String id) => prints.where((p) => p.id == id).firstOrNull;
  Spool? spool(String id) => spools.where((s) => s.id == id).firstOrNull;
  PrinterInfo? printer(String id) =>
      printers.where((p) => p.id == id).firstOrNull;

  PrintData putPrint(PrintJob p) => copyWith(
    prints: [
      for (final x in prints)
        if (x.id == p.id) p else x,
      if (!prints.any((x) => x.id == p.id)) p,
    ],
  );

  PrintData putSpool(Spool s) => copyWith(
    spools: [
      for (final x in spools)
        if (x.id == s.id) s else x,
      if (!spools.any((x) => x.id == s.id)) s,
    ],
  );

  PrintData putPrinter(PrinterInfo p) => copyWith(
    printers: [
      for (final x in printers)
        if (x.id == p.id) p else x,
      if (!printers.any((x) => x.id == p.id)) p,
    ],
  );

  List<PrintJob> get going => [
    for (final p in prints)
      if (!p.done) p,
  ];

  List<Spool> get lowSpools => [
    for (final s in spools)
      if (s.low || s.empty) s,
  ];

  int get gramsLeft => spools.fold(0, (a, s) => a + math.max(0, s.grams));
}

/// Moves [p] to [stage], noting it in its log.
PrintJob moveStage(PrintJob p, int stage, DateTime now, {String? photo}) {
  final s = stage.clamp(0, printStages.length - 1);
  return p.copyWith(
    stage: s,
    photos: photo == null
        ? null
        : {
            ...p.photos,
            s: [...?p.photos[s], photo],
          },
    log: [
      ...p.log,
      PrintLog(
        now,
        '${printStageEmoji[s]} ${_cap(printStages[s])}',
        photo: photo,
      ),
    ],
  );
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// A print finished: its grams come off the spools it used (split evenly).
PrintData useFilament(PrintData d, PrintJob p) {
  if (p.grams <= 0 || p.spools.isEmpty) return d;
  final each = (p.grams / p.spools.length).ceil();
  var out = d;
  for (final id in p.spools) {
    final s = d.spool(id);
    if (s != null) {
      out = out.putSpool(s.copyWith(grams: math.max(0, s.grams - each)));
    }
  }
  return out;
}

/// A link to a design, cleaned (https only), with a name from its URL.
FoundLink? designLink(String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null) return null;
  final seg = u.pathSegments.where((s) => s.isNotEmpty).toList();
  var title = seg.isEmpty ? u.host : seg.last;
  title = title
      .replaceAll(RegExp(r'^\d+[-_]?'), '')
      .replaceAll(RegExp(r'[-_]+'), ' ')
      .trim();
  if (title.isEmpty) title = u.host;
  return safeLink(title, url.trim());
}

// ── Live printer status ───────────────────────────────────────────────

/// One AMS slot as the printer reports it.
class AmsSlot {
  const AmsSlot({
    required this.unit,
    required this.slot,
    this.type = '',
    this.color,
    this.remain = -1,
  });
  final int unit;
  final int slot;
  final String type;
  final int? color;

  /// Percent left (−1 = unknown, e.g. not a Bambu spool).
  final int remain;

  bool get empty => type.isEmpty && color == null;
}

class PrinterStatus {
  const PrinterStatus({
    this.state = 'OFFLINE',
    this.job = '',
    this.percent = 0,
    this.minutesLeft = 0,
    this.layer = 0,
    this.layers = 0,
    this.nozzle = 0,
    this.nozzleTarget = 0,
    this.bed = 0,
    this.bedTarget = 0,
    this.chamber = 0,
    this.error = 0,
    this.ams = const [],
    this.trayNow = -1,
    this.updated,
  });

  /// IDLE, PREPARE, RUNNING, PAUSE, FINISH, FAILED or OFFLINE.
  final String state;
  final String job;
  final int percent;
  final int minutesLeft;
  final int layer;
  final int layers;
  final double nozzle;
  final double nozzleTarget;
  final double bed;
  final double bedTarget;
  final double chamber;

  /// The printer's error code (0 = none).
  final int error;
  final List<AmsSlot> ams;

  /// The AMS slot feeding now (unit × 4 + slot), −1 = none.
  final int trayNow;
  final DateTime? updated;

  bool get printing => state == 'RUNNING' || state == 'PREPARE';
  bool get online => state != 'OFFLINE';

  String get label => switch (state) {
    'RUNNING' => 'Printing',
    'PREPARE' => 'Getting ready',
    'PAUSE' => 'Paused',
    'FINISH' => 'Done',
    'FAILED' => 'Failed',
    'IDLE' => 'Ready',
    _ => 'Offline',
  };
}

double _d(Object? v, double or) =>
    v is num ? v.toDouble() : double.tryParse('$v') ?? or;
int _i(Object? v, int or) => v is num ? v.toInt() : int.tryParse('$v') ?? or;

/// "FF0000FF" (RRGGBBAA) → ARGB.
int? trayColor(Object? v) {
  if (v is! String || !RegExp(r'^[0-9A-Fa-f]{6,8}$').hasMatch(v)) return null;
  final rgb = int.parse(v.substring(0, 6), radix: 16);
  return 0xFF000000 | rgb;
}

/// Folds one report message from the printer into [prev]. The printer
/// sends a full report on request and small changes after that, so
/// anything missing keeps its last value.
PrinterStatus applyReport(PrinterStatus prev, Object? msg, DateTime now) {
  if (msg is! Map || msg['print'] is! Map) return prev;
  final p = msg['print'] as Map;
  var ams = prev.ams;
  var trayNow = prev.trayNow;
  final a = p['ams'];
  if (a is Map) {
    if (a['ams'] is List) {
      ams = [
        for (final u in a['ams'] as List)
          if (u is Map && u['tray'] is List)
            for (final t in u['tray'] as List)
              if (t is Map)
                AmsSlot(
                  unit: _i(u['id'], 0),
                  slot: _i(t['id'], 0),
                  type: t['tray_type'] is String
                      ? t['tray_type'] as String
                      : '',
                  color: trayColor(t['tray_color']),
                  remain: _i(t['remain'], -1),
                ),
      ];
    }
    if (a['tray_now'] != null) trayNow = _i(a['tray_now'], -1);
  }
  // 255 = nothing loaded; 254 = the external spool.
  if (trayNow >= 254) trayNow = -1;
  final st = p['gcode_state'];
  return PrinterStatus(
    state: st is String && st.isNotEmpty
        ? st.toUpperCase()
        : prev.state == 'OFFLINE'
        ? 'IDLE'
        : prev.state,
    job: p['subtask_name'] is String ? p['subtask_name'] as String : prev.job,
    percent: _i(p['mc_percent'], prev.percent).clamp(0, 100),
    minutesLeft: math.max(0, _i(p['mc_remaining_time'], prev.minutesLeft)),
    layer: _i(p['layer_num'], prev.layer),
    layers: _i(p['total_layer_num'], prev.layers),
    nozzle: _d(p['nozzle_temper'], prev.nozzle),
    nozzleTarget: _d(p['nozzle_target_temper'], prev.nozzleTarget),
    bed: _d(p['bed_temper'], prev.bed),
    bedTarget: _d(p['bed_target_temper'], prev.bedTarget),
    chamber: _d(p['chamber_temper'], prev.chamber),
    error: _i(p['print_error'], prev.error),
    ams: ams,
    trayNow: trayNow,
    updated: now,
  );
}

/// "1 h 12 m" / "42 m".
String timeLeft(int minutes) {
  if (minutes <= 0) return '—';
  final h = minutes ~/ 60, m = minutes % 60;
  return h > 0 ? '$h h ${m.toString().padLeft(2, '0')} m' : '$m m';
}

/// Prints still to come whose spool won't have enough left:
/// (print, spool, grams it needs from that spool).
List<(PrintJob, Spool, int)> shortSpools(PrintData d) => [
  for (final p in d.prints)
    if (!p.done && p.grams > 0 && p.spools.isNotEmpty)
      for (final id in p.spools)
        if (d.spool(id) case final s?
            when s.grams < (p.grams / p.spools.length).ceil())
          (p, s, (p.grams / p.spools.length).ceil()),
];

/// Bambu's own colors, to add a spool in two taps.
const spoolPresets = <(String, int)>[
  ('Black', 0xFF1F1F1F),
  ('White', 0xFFF4F4F2),
  ('Gray', 0xFF8E9399),
  ('Red', 0xFFD3262E),
  ('Orange', 0xFFFF7A1A),
  ('Yellow', 0xFFF5C518),
  ('Green', 0xFF22A35A),
  ('Blue', 0xFF1F5BD8),
  ('Purple', 0xFF7A4FD0),
  ('Pink', 0xFFF27BB0),
  ('Brown', 0xFF7A4B2A),
  ('Silk gold', 0xFFD8A94A),
];
