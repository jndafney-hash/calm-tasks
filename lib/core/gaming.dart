/// The Gaming page (build 259): devices shared by two modes, Emulation
/// and Modern, games with their own pages, and a grade for how well each
/// game runs on each device. Stored as one JSON pref `gaming.<listId>`.
/// Pure Dart.
library;

/// What a device is used for.
const useEmulation = 'emu';
const useModern = 'modern';

/// The shape drawn for a device.
enum DeviceShape { handheld, wide, pc, console, phone, vertical }

DeviceShape shapeNamed(String? s) => DeviceShape.values.firstWhere(
  (v) => v.name == s,
  orElse: () => DeviceShape.handheld,
);

/// Update state: shown as a dot (green / amber / red).
enum DeviceState { ok, update, attention }

DeviceState stateNamed(String? s) => DeviceState.values.firstWhere(
  (v) => v.name == s,
  orElse: () => DeviceState.ok,
);

class SoftwareItem {
  const SoftwareItem(
    this.name, {
    this.version = '',
    this.update = false,
    this.icon = '',
    this.where = '',
  });
  final String name;
  final String version;

  /// A newer version is out.
  final bool update;

  /// Build 312: the app's own icon from cc (a small PNG, base64).
  final String icon;

  /// Build 312: where cc found it (installed, start, store, folder,
  /// steam, android).
  final String where;

  SoftwareItem copyWith({bool? update}) => SoftwareItem(
    name,
    version: version,
    update: update ?? this.update,
    icon: icon,
    where: where,
  );

  Map<String, Object?> toJson() => {
    'n': name,
    if (version.isNotEmpty) 'v': version,
    if (update) 'u': true,
    if (icon.isNotEmpty) 'ic': icon,
    if (where.isNotEmpty) 'w': where,
  };

  static SoftwareItem? fromJson(Object? j) {
    if (j is! Map || j['n'] is! String) return null;
    return SoftwareItem(
      j['n'] as String,
      version: j['v'] is String ? j['v'] as String : '',
      update: j['u'] == true,
      icon: j['ic'] is String ? j['ic'] as String : '',
      where: j['w'] is String ? j['w'] as String : '',
    );
  }
}

/// A pairing with Calm Companion on the device (see calm-companion's
/// PROTOCOL.md).
class CompanionLink {
  const CompanionLink(this.host, this.port, this.token, {this.lastSeen});
  final String host;
  final int port;
  final String token;
  final DateTime? lastSeen;

  CompanionLink seen(DateTime at) =>
      CompanionLink(host, port, token, lastSeen: at);

  Map<String, Object?> toJson() => {
    'h': host,
    'p': port,
    't': token,
    if (lastSeen != null) 's': lastSeen!.toIso8601String(),
  };

  static CompanionLink? fromJson(Object? j) {
    if (j is! Map || j['h'] is! String || j['t'] is! String) return null;
    return CompanionLink(
      j['h'] as String,
      (j['p'] as num?)?.toInt() ?? 47823,
      j['t'] as String,
      lastSeen: DateTime.tryParse('${j['s']}'),
    );
  }

  /// `calmcompanion://pair?v=1&h=…&p=…&t=…&n=…`
  static (CompanionLink, String)? parse(String text) {
    final u = Uri.tryParse(text.trim());
    if (u == null || u.scheme != 'calmcompanion' || u.host != 'pair') {
      return null;
    }
    final q = u.queryParameters;
    final port = int.tryParse(q['p'] ?? '');
    if ((q['h'] ?? '').isEmpty || port == null || (q['t'] ?? '').isEmpty) {
      return null;
    }
    return (CompanionLink(q['h']!, port, q['t']!), q['n'] ?? '');
  }
}

/// One drive on a device (from Calm Companion).
class DriveInfo {
  const DriveInfo(this.mount, this.totalMb, this.freeMb);
  final String mount;
  final int totalMb;
  final int freeMb;

  double get usedShare =>
      totalMb <= 0 ? 0 : (1 - freeMb / totalMb).clamp(0.0, 1.0);

  Map<String, Object?> toJson() => {'m': mount, 't': totalMb, 'f': freeMb};

  static DriveInfo? fromJson(Object? j) => j is Map && j['m'] is String
      ? DriveInfo(
          j['m'] as String,
          (j['t'] as num?)?.toInt() ?? 0,
          (j['f'] as num?)?.toInt() ?? 0,
        )
      : null;
}

/// Build 286: what a gaming app is, for the device page's three sections.
enum AppKind { emulator, tool, platform }

class KnownApp {
  const KnownApp(this.match, this.label, this.short, this.color, this.kind);
  final String match;
  final String label;
  final String short;
  final int color;
  final AppKind kind;
}

const knownApps = [
  KnownApp('retroarch', 'RetroArch', 'RA', 0xFF3A3A3A, AppKind.emulator),
  KnownApp('duckstation', 'DuckStation', 'DS', 0xFF2B2B6B, AppKind.emulator),
  KnownApp('pcsx2', 'PCSX2', 'P2', 0xFF1C3F94, AppKind.emulator),
  KnownApp('aethersx2', 'AetherSX2', 'AX', 0xFF3B2F7A, AppKind.emulator),
  KnownApp('nethersx2', 'NetherSX2', 'NX', 0xFF3B2F7A, AppKind.emulator),
  KnownApp('dolphin', 'Dolphin', 'D', 0xFF1F7FD1, AppKind.emulator),
  KnownApp('ryujinx', 'Ryujinx', 'Ry', 0xFFE04848, AppKind.emulator),
  KnownApp('yuzu', 'yuzu', 'yz', 0xFFE8A33A, AppKind.emulator),
  KnownApp('citron', 'Citron', 'Ci', 0xFF2EA36B, AppKind.emulator),
  KnownApp('eden', 'Eden', 'Ed', 0xFF6B4BD6, AppKind.emulator),
  KnownApp('sudachi', 'Sudachi', 'Su', 0xFF2E7BD6, AppKind.emulator),
  KnownApp('ppsspp', 'PPSSPP', 'PS', 0xFF2E7BD6, AppKind.emulator),
  KnownApp('cemu', 'Cemu', 'Ce', 0xFF2A9D8F, AppKind.emulator),
  KnownApp('xenia', 'Xenia', 'Xe', 0xFF6AA121, AppKind.emulator),
  KnownApp('rpcs3', 'RPCS3', 'R3', 0xFF2B2B2B, AppKind.emulator),
  KnownApp('lime3ds', 'Lime3DS', 'L3', 0xFF7CB342, AppKind.emulator),
  KnownApp('azahar', 'Azahar', 'Az', 0xFFE07A2E, AppKind.emulator),
  KnownApp('citra', 'Citra', 'C3', 0xFFF4B400, AppKind.emulator),
  KnownApp('vita3k', 'Vita3K', 'V3', 0xFF2B4BA0, AppKind.emulator),
  KnownApp('melonds', 'melonDS', 'mD', 0xFFE05A8A, AppKind.emulator),
  KnownApp('mgba', 'mGBA', 'mG', 0xFF6B4BD6, AppKind.emulator),
  KnownApp('flycast', 'Flycast', 'Fc', 0xFFE84A3A, AppKind.emulator),
  KnownApp('es-de', 'ES-DE', 'ES', 0xFFD8432E, AppKind.tool),
  KnownApp(
    'emulationstation',
    'EmulationStation',
    'ES',
    0xFFD8432E,
    AppKind.tool,
  ),
  KnownApp('emudeck', 'EmuDeck', 'ED', 0xFF6A3FD6, AppKind.tool),
  KnownApp(
    'steam rom manager',
    'Steam ROM Manager',
    'SR',
    0xFF30415E,
    AppKind.tool,
  ),
  KnownApp('decky', 'Decky', 'Dk', 0xFF2B2B2B, AppKind.tool),
  KnownApp(
    'handheld companion',
    'Handheld Companion',
    'HC',
    0xFF2E7BD6,
    AppKind.tool,
  ),
  KnownApp('legion space', 'Legion Space', 'L', 0xFFE23B3B, AppKind.tool),
  KnownApp('armoury crate', 'Armoury Crate', 'AC', 0xFFB0001E, AppKind.tool),
  KnownApp('rtss', 'RTSS', 'R', 0xFF5A5A5A, AppKind.tool),
  KnownApp('rivatuner', 'RivaTuner', 'R', 0xFF5A5A5A, AppKind.tool),
  KnownApp('ds4windows', 'DS4Windows', 'D4', 0xFF1E3A5F, AppKind.tool),
  KnownApp('moonlight', 'Moonlight', 'Mo', 0xFF3F51B5, AppKind.tool),
  KnownApp('sunshine', 'Sunshine', 'Sn', 0xFFF2A33A, AppKind.tool),
  KnownApp('trailersaver', 'TrailerSaver', 'TS', 0xFF8E24AA, AppKind.tool),
  KnownApp('daijisho', 'Daijishō', 'Dj', 0xFF2A2A2A, AppKind.tool),
  KnownApp('beacon', 'Beacon', 'Bc', 0xFF2E7BD6, AppKind.tool),
  KnownApp('pegasus', 'Pegasus', 'Pg', 0xFF3A3A3A, AppKind.tool),
  KnownApp('steam', 'Steam', 'S', 0xFF1B2838, AppKind.platform),
  KnownApp('winhanced', 'Winhanced', 'W', 0xFF0E7A0D, AppKind.platform),
  KnownApp('xbox', 'Xbox', 'X', 0xFF107C10, AppKind.platform),
  KnownApp('gog galaxy', 'GOG Galaxy', 'G', 0xFF7A3FC9, AppKind.platform),
  KnownApp('epic games', 'Epic Games', 'E', 0xFF2A2A2A, AppKind.platform),
  KnownApp('ea app', 'EA app', 'EA', 0xFFFF4747, AppKind.platform),
  KnownApp(
    'ubisoft connect',
    'Ubisoft Connect',
    'U',
    0xFF0070FF,
    AppKind.platform,
  ),
  KnownApp('battle.net', 'Battle.net', 'B', 0xFF148EFF, AppKind.platform),
  KnownApp('playnite', 'Playnite', 'Pn', 0xFF5C3CBF, AppKind.platform),
  KnownApp('heroic', 'Heroic', 'H', 0xFF22D3EE, AppKind.platform),
  KnownApp('lutris', 'Lutris', 'Lu', 0xFFF29D35, AppKind.platform),
  KnownApp('bottles', 'Bottles', 'Bo', 0xFFE05A3A, AppKind.platform),
];

/// Longest match wins ("steam rom manager" before "steam").
KnownApp? knownApp(String name) {
  final n = name.toLowerCase();
  KnownApp? best;
  for (final a in knownApps) {
    if (n.contains(a.match) &&
        (best == null || a.match.length > best.match.length)) {
      best = a;
    }
  }
  return best;
}

/// Unknown apps count as tools.
AppKind appKindOf(String name) => knownApp(name)?.kind ?? AppKind.tool;

class Device {
  const Device({
    required this.id,
    required this.name,
    this.shape = DeviceShape.handheld,
    this.uses = const {useEmulation, useModern},
    this.vibe = '',
    this.vibeEmoji = '',
    this.vibeColor = 0,
    this.maker = '',
    this.year = 0,
    this.os = '',
    this.chip = '',
    this.graphics = '',
    this.ramGb = 0,
    this.screen = '',
    this.battery = '',
    this.storageGb = 0,
    this.freeGb = -1,
    this.power = 0,
    this.state = DeviceState.ok,
    this.stateNote = '',
    this.software = const [],
    this.accessories = const [],
    this.notes = '',
    this.batteryHealth = -1,
    this.companion,
    this.reportedGames = const [],
    this.romCount = 0,
    this.photo = '',
    this.photoCredit = '',
    this.drives = const [],
    this.sectionOrder = const [],
    this.era = '',
    this.health = const {},
    this.photoScale = 1.0,
    this.nickname = '',
    this.installed = const [],
    this.romSets = const [],
    this.measured = const {},
    this.typed = const {},
    this.problems = const [],
    this.setup,
  });

  /// Build 330 (cc 15): how Calm Companion itself is set up there.
  final CompanionSetup? setup;

  /// Build 308: what you call it ("Big Go"); shown instead of [name].
  final String nickname;

  /// Build 308: games cc found installed on it, with sizes.
  final List<ReportedGame> installed;

  /// Build 308: each ROM folder cc found (system, count, size).
  final List<RomSet> romSets;

  /// Build 308: spec fields cc measured on the device ('chip', 'graphics',
  /// 'ram', 'screen', 'battery', 'os', 'storage').
  final Set<String> measured;

  /// Build 308: spec fields you typed yourself; cc leaves them alone.
  final Set<String> typed;

  /// Build 308: parts of cc's last check that failed.
  final List<String> problems;

  /// The nickname if you gave one, else the name.
  String get displayName => nickname.trim().isEmpty ? name : nickname.trim();

  /// Size of the installed games cc reported, in MB.
  int get gamesMb => installed.fold(0, (n, g) => n + g.sizeMb);
  int get romsMb => romSets.fold(0, (n, r) => n + r.sizeMb);

  /// Build 294: how big the picture shows on the device page (0.7–1.8).
  final double photoScale;

  /// Build 290: the last health report from Calm Companion, as sent
  /// (cpuTempC, gpuTempC, batteryTempC, cpuLoadPercent, ramFreeMb,
  /// uptimeMin, batteryCycles, batteryPercent, charging, disks).
  final Map<String, Object?> health;

  /// Build 290: 'retro' or 'modern' as the user set it; '' = guess from
  /// the name ([retro]).
  final String era;

  /// A Retro device (pixel font, warm edge) or a Modern one.
  bool get retro => era.isEmpty ? guessRetro(name, shape) : era == 'retro';

  final String id;
  final String name;
  final DeviceShape shape;

  /// Build 286: each drive Calm Companion reported.
  final List<DriveInfo> drives;

  /// Build 286: the device page's sections in your order (ids).
  final List<String> sectionOrder;

  /// [useEmulation], [useModern] or both.
  final Set<String> uses;

  /// Your vibe for it: "My little pocket buddy".
  final String vibe;
  final String vibeEmoji;
  final int vibeColor;

  final String maker;
  final int year;
  final String os;
  final String chip;
  final String graphics;
  final int ramGb;
  final String screen;
  final String battery;
  final int storageGb;

  /// -1 = not known.
  final int freeGb;

  /// 0–100: how much it can run (from the catalog, or set by hand).
  final int power;
  final DeviceState state;
  final String stateNote;
  final List<SoftwareItem> software;
  final List<String> accessories;
  final String notes;
  final int batteryHealth;
  final CompanionLink? companion;

  /// Steam games the companion found installed (titles).
  final List<String> reportedGames;
  final int romCount;

  /// Saved picture of the device (file path), cut out of its background
  /// when the phone could. Empty = the drawing.
  final String photo;

  /// Who took a looked-up photo and its license ("Jane Doe · CC BY-SA 4.0").
  /// Empty for your own photo.
  final String photoCredit;

  bool get emulation => uses.contains(useEmulation);
  bool get modern => uses.contains(useModern);
  String get vibeLabel => vibe.isEmpty
      ? ''
      : vibeEmoji.isEmpty
      ? vibe
      : '$vibeEmoji $vibe';

  Device copyWith({
    String? name,
    DeviceShape? shape,
    Set<String>? uses,
    String? vibe,
    String? vibeEmoji,
    int? vibeColor,
    String? maker,
    int? year,
    String? os,
    String? chip,
    String? graphics,
    int? ramGb,
    String? screen,
    String? battery,
    int? storageGb,
    int? freeGb,
    int? power,
    DeviceState? state,
    String? stateNote,
    List<SoftwareItem>? software,
    List<String>? accessories,
    String? notes,
    int? batteryHealth,
    CompanionLink? companion,
    bool clearCompanion = false,
    List<String>? reportedGames,
    int? romCount,
    List<DriveInfo>? drives,
    List<String>? sectionOrder,
    String? era,
    Map<String, Object?>? health,
    double? photoScale,
    String? photo,
    String? photoCredit,
    String? nickname,
    List<ReportedGame>? installed,
    List<RomSet>? romSets,
    Set<String>? measured,
    Set<String>? typed,
    List<String>? problems,
    CompanionSetup? setup,
  }) => Device(
    id: id,
    name: name ?? this.name,
    shape: shape ?? this.shape,
    uses: uses ?? this.uses,
    vibe: vibe ?? this.vibe,
    vibeEmoji: vibeEmoji ?? this.vibeEmoji,
    vibeColor: vibeColor ?? this.vibeColor,
    maker: maker ?? this.maker,
    year: year ?? this.year,
    os: os ?? this.os,
    chip: chip ?? this.chip,
    graphics: graphics ?? this.graphics,
    ramGb: ramGb ?? this.ramGb,
    screen: screen ?? this.screen,
    battery: battery ?? this.battery,
    storageGb: storageGb ?? this.storageGb,
    freeGb: freeGb ?? this.freeGb,
    power: power ?? this.power,
    state: state ?? this.state,
    stateNote: stateNote ?? this.stateNote,
    software: software ?? this.software,
    accessories: accessories ?? this.accessories,
    notes: notes ?? this.notes,
    batteryHealth: batteryHealth ?? this.batteryHealth,
    companion: clearCompanion ? null : companion ?? this.companion,
    reportedGames: reportedGames ?? this.reportedGames,
    romCount: romCount ?? this.romCount,
    drives: drives ?? this.drives,
    sectionOrder: sectionOrder ?? this.sectionOrder,
    era: era ?? this.era,
    health: health ?? this.health,
    photoScale: photoScale ?? this.photoScale,
    photo: photo ?? this.photo,
    photoCredit: photoCredit ?? this.photoCredit,
    nickname: nickname ?? this.nickname,
    installed: installed ?? this.installed,
    romSets: romSets ?? this.romSets,
    measured: measured ?? this.measured,
    typed: typed ?? this.typed,
    problems: problems ?? this.problems,
    setup: setup ?? this.setup,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'n': name,
    'sh': shape.name,
    'u': uses.toList()..sort(),
    if (vibe.isNotEmpty) 'vb': vibe,
    if (vibeEmoji.isNotEmpty) 've': vibeEmoji,
    if (vibeColor != 0) 'vc': vibeColor,
    if (maker.isNotEmpty) 'mk': maker,
    if (year != 0) 'yr': year,
    if (os.isNotEmpty) 'os': os,
    if (chip.isNotEmpty) 'cp': chip,
    if (graphics.isNotEmpty) 'gp': graphics,
    if (ramGb != 0) 'rm': ramGb,
    if (screen.isNotEmpty) 'sc': screen,
    if (battery.isNotEmpty) 'bt': battery,
    if (storageGb != 0) 'st': storageGb,
    if (freeGb >= 0) 'fr': freeGb,
    if (power != 0) 'pw': power,
    if (state != DeviceState.ok) 'ss': state.name,
    if (stateNote.isNotEmpty) 'sn': stateNote,
    if (software.isNotEmpty) 'sw': [for (final s in software) s.toJson()],
    if (accessories.isNotEmpty) 'ac': accessories,
    if (notes.isNotEmpty) 'nt': notes,
    if (batteryHealth >= 0) 'bh': batteryHealth,
    if (companion != null) 'cm': companion!.toJson(),
    if (reportedGames.isNotEmpty) 'rg': reportedGames,
    if (romCount != 0) 'rc': romCount,
    if (photo.isNotEmpty) 'ph': photo,
    if (photoCredit.isNotEmpty) 'pc': photoCredit,
    if (drives.isNotEmpty) 'dr': [for (final x in drives) x.toJson()],
    if (sectionOrder.isNotEmpty) 'so': sectionOrder,
    if (era.isNotEmpty) 'er': era,
    if (health.isNotEmpty) 'hl': health,
    if (photoScale != 1.0) 'pz': photoScale,
    if (nickname.isNotEmpty) 'nk': nickname,
    if (installed.isNotEmpty) 'ig': [for (final g in installed) g.toJson()],
    if (romSets.isNotEmpty) 'rs': [for (final r in romSets) r.toJson()],
    if (measured.isNotEmpty) 'ms': measured.toList()..sort(),
    if (typed.isNotEmpty) 'ty': typed.toList()..sort(),
    if (problems.isNotEmpty) 'pb': problems,
    if (setup != null) 'cs': setup!.toJson(),
  };

  static Device? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['n'] is! String) return null;
    String s(String k) => j[k] is String ? j[k] as String : '';
    int i(String k, [int d = 0]) => (j[k] as num?)?.toInt() ?? d;
    List<String> l(String k) => [
      for (final x in (j[k] as List?) ?? const [])
        if (x is String) x,
    ];
    return Device(
      id: j['id'] as String,
      name: j['n'] as String,
      shape: shapeNamed(j['sh'] as String?),
      uses: j['u'] is List ? l('u').toSet() : const {useEmulation, useModern},
      vibe: s('vb'),
      vibeEmoji: s('ve'),
      vibeColor: i('vc'),
      maker: s('mk'),
      year: i('yr'),
      os: s('os'),
      chip: s('cp'),
      graphics: s('gp'),
      ramGb: i('rm'),
      screen: s('sc'),
      battery: s('bt'),
      storageGb: i('st'),
      freeGb: i('fr', -1),
      power: i('pw'),
      state: stateNamed(j['ss'] as String?),
      stateNote: s('sn'),
      software: [
        for (final x in (j['sw'] as List?) ?? const [])
          ?SoftwareItem.fromJson(x),
      ],
      accessories: l('ac'),
      notes: s('nt'),
      batteryHealth: i('bh', -1),
      companion: CompanionLink.fromJson(j['cm']),
      reportedGames: l('rg'),
      romCount: i('rc'),
      photo: s('ph'),
      photoCredit: s('pc'),
      drives: uniqueDrives([
        for (final x in (j['dr'] as List?) ?? const []) ?DriveInfo.fromJson(x),
      ]),
      sectionOrder: l('so'),
      era: s('er'),
      photoScale: j['pz'] is num
          ? (j['pz'] as num).toDouble().clamp(0.7, 1.8)
          : 1.0,
      health: j['hl'] is Map
          ? (j['hl'] as Map).map((k, v) => MapEntry('$k', v))
          : const {},
      nickname: s('nk'),
      installed: [
        for (final x in (j['ig'] as List?) ?? const [])
          ?ReportedGame.fromJson(x),
      ],
      romSets: [
        for (final x in (j['rs'] as List?) ?? const []) ?RomSet.fromJson(x),
      ],
      measured: l('ms').toSet(),
      typed: l('ty').toSet(),
      problems: l('pb'),
      setup: CompanionSetup.fromJson(j['cs']),
    );
  }
}

/// Build 290: retro handhelds by name (Miyoo, Anbernic, Trimui, Powkiddy,
/// RG35XX…). PCs, Steam Deck, Legion Go, ROG Ally, Switch… are Modern.
bool guessRetro(String name, DeviceShape shape) {
  final n = name.toLowerCase();
  const modern = [
    'steam deck',
    'legion',
    'rog ally',
    'ally',
    'msi claw',
    'switch',
    'odin',
    'retroid pocket 5',
    'ayaneo',
    'gpd',
    'onexplayer',
    'pc',
    'xbox',
    'playstation',
    'ps5',
    'laptop',
    'desktop',
    'iphone',
    'pixel',
    'galaxy',
  ];
  if (modern.any(n.contains)) return false;
  const retro = [
    'miyoo',
    'anbernic',
    'trimui',
    'powkiddy',
    'rg35',
    'rg28',
    'rg34',
    'rg40',
    'rg353',
    'rg405',
    'rg505',
    'rg556',
    'rgb30',
    'rgb10',
    'retroid',
    'game boy',
    'gameboy',
    'analogue',
    'evercade',
    'bittboy',
    'brick',
    'snes',
    'nes',
    'genesis',
    'mega drive',
    'raspberry',
    'mister',
  ];
  return retro.any(n.contains);
}

/// Where a game is in your life.
enum GameStatus { backlog, playing, finished, shelved }

GameStatus gameStatusNamed(String? s) => GameStatus.values.firstWhere(
  (v) => v.name == s,
  orElse: () => GameStatus.backlog,
);

/// Want-to-emulate stages.
const emuStages = ['Find', 'Dumped', 'On PC', 'On device'];

/// How demanding a modern game is (sets its grades).
const demandLabels = ['Light', 'Medium', 'Heavy', 'Very heavy'];

/// Power each demand level wants (0–100 scale, same as devices).
const demandPower = [15, 40, 62, 82];

class Game {
  const Game({
    required this.id,
    required this.title,
    this.emulated = false,
    this.system = '',
    this.status = GameStatus.backlog,
    this.emuStage = 0,
    this.hours = 0,
    this.progress = 0,
    this.leftOff = '',
    this.installedOn = const {},
    this.buttons = const {},
    this.settings = const {},
    this.tiers = const {},
    this.tips = const [],
    this.demand = 1,
    this.hltb = 0,
    this.rating = 0,
    this.steamId = '',
    this.links = const [],
    this.addedAt,
    this.art = '',
    this.stores = const {},
  });

  final String id;
  final String title;
  final bool emulated;

  /// Box art picture (https), '' = the colored tile.
  final String art;

  /// Where you own it: "gog:1207658924", "xbox:…" (from Stores).
  final Set<String> stores;

  /// Emulated: the console ("SNES"). Modern: where you own it ("Steam").
  final String system;
  final GameStatus status;
  final int emuStage;
  final double hours;

  /// 0–100 story progress.
  final int progress;
  final String leftOff;

  /// Device ids it's on.
  final Set<String> installedOn;

  /// Your button setup per device id.
  final Map<String, String> buttons;

  /// Your own best settings per device id (overrides the suggestion).
  final Map<String, String> settings;

  /// Your own grade per device id (overrides the estimate).
  final Map<String, String> tiers;
  final List<String> tips;

  /// Index into [demandLabels] (modern games).
  final int demand;

  /// How long to beat, hours (0 = not known).
  final double hltb;

  /// 0–5 stars when finished.
  final int rating;
  final String steamId;

  /// Manual, controls guide, wiki… as "label|url".
  final List<String> links;
  final DateTime? addedAt;

  Game copyWith({
    bool? emulated,
    String? title,
    String? system,
    GameStatus? status,
    int? emuStage,
    double? hours,
    int? progress,
    String? leftOff,
    Set<String>? installedOn,
    Map<String, String>? buttons,
    Map<String, String>? settings,
    Map<String, String>? tiers,
    List<String>? tips,
    int? demand,
    double? hltb,
    int? rating,
    String? steamId,
    List<String>? links,
    String? art,
    Set<String>? stores,
  }) => Game(
    id: id,
    title: title ?? this.title,
    emulated: emulated ?? this.emulated,
    system: system ?? this.system,
    status: status ?? this.status,
    emuStage: emuStage ?? this.emuStage,
    hours: hours ?? this.hours,
    progress: progress ?? this.progress,
    leftOff: leftOff ?? this.leftOff,
    installedOn: installedOn ?? this.installedOn,
    buttons: buttons ?? this.buttons,
    settings: settings ?? this.settings,
    tiers: tiers ?? this.tiers,
    tips: tips ?? this.tips,
    demand: demand ?? this.demand,
    hltb: hltb ?? this.hltb,
    rating: rating ?? this.rating,
    steamId: steamId ?? this.steamId,
    links: links ?? this.links,
    addedAt: addedAt,
    art: art ?? this.art,
    stores: stores ?? this.stores,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    't': title,
    if (emulated) 'em': true,
    if (system.isNotEmpty) 'sy': system,
    'st': status.name,
    if (emuStage != 0) 'es': emuStage,
    if (hours != 0) 'h': hours,
    if (progress != 0) 'p': progress,
    if (leftOff.isNotEmpty) 'lo': leftOff,
    if (installedOn.isNotEmpty) 'on': installedOn.toList()..sort(),
    if (buttons.isNotEmpty) 'b': buttons,
    if (settings.isNotEmpty) 's': settings,
    if (tiers.isNotEmpty) 'tr': tiers,
    if (tips.isNotEmpty) 'tp': tips,
    if (demand != 1) 'd': demand,
    if (hltb != 0) 'hl': hltb,
    if (rating != 0) 'r': rating,
    if (steamId.isNotEmpty) 'sid': steamId,
    if (links.isNotEmpty) 'ln': links,
    if (addedAt != null) 'at': addedAt!.toIso8601String(),
    if (art.isNotEmpty) 'art': art,
    if (stores.isNotEmpty) 'so': stores.toList()..sort(),
  };

  static Game? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['t'] is! String) return null;
    Map<String, String> m(String k) => {
      if (j[k] case final Map x)
        for (final e in x.entries)
          if (e.value is String) '${e.key}': e.value as String,
    };
    List<String> l(String k) => [
      for (final x in (j[k] as List?) ?? const [])
        if (x is String) x,
    ];
    return Game(
      id: j['id'] as String,
      title: j['t'] as String,
      emulated: j['em'] == true,
      system: j['sy'] is String ? j['sy'] as String : '',
      status: gameStatusNamed(j['st'] as String?),
      emuStage: (j['es'] as num?)?.toInt() ?? 0,
      hours: (j['h'] as num?)?.toDouble() ?? 0,
      progress: (j['p'] as num?)?.toInt() ?? 0,
      leftOff: j['lo'] is String ? j['lo'] as String : '',
      installedOn: l('on').toSet(),
      buttons: m('b'),
      settings: m('s'),
      tiers: m('tr'),
      tips: l('tp'),
      demand: ((j['d'] as num?)?.toInt() ?? 1).clamp(0, 3),
      hltb: (j['hl'] as num?)?.toDouble() ?? 0,
      rating: (j['r'] as num?)?.toInt() ?? 0,
      steamId: j['sid'] is String ? j['sid'] as String : '',
      links: l('ln'),
      art: j['art'] is String ? j['art'] as String : '',
      stores: l('so').toSet(),
      addedAt: DateTime.tryParse('${j['at']}'),
    );
  }
}

/// A copy to make: a game (or folder) → a device or drive.
class Transfer {
  const Transfer(
    this.id,
    this.what,
    this.to, {
    this.size = '',
    this.done = false,
  });
  final String id;
  final String what;
  final String to;
  final String size;
  final bool done;

  Transfer toggled() => Transfer(id, what, to, size: size, done: !done);

  Map<String, Object?> toJson() => {
    'id': id,
    'w': what,
    'to': to,
    if (size.isNotEmpty) 'sz': size,
    if (done) 'd': true,
  };

  static Transfer? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['w'] is! String) return null;
    return Transfer(
      j['id'] as String,
      j['w'] as String,
      j['to'] is String ? j['to'] as String : '',
      size: j['sz'] is String ? j['sz'] as String : '',
      done: j['d'] == true,
    );
  }
}

class GamingData {
  const GamingData({
    this.devices = const [],
    this.games = const [],
    this.transfers = const [],
  });
  final List<Device> devices;
  final List<Game> games;
  final List<Transfer> transfers;

  Device? device(String id) => devices.where((d) => d.id == id).firstOrNull;
  Game? game(String id) => games.where((g) => g.id == id).firstOrNull;

  List<Game> playing({required bool emulated}) => [
    for (final g in games)
      if (g.emulated == emulated && g.status == GameStatus.playing) g,
  ];

  /// Both modes' playing games (Today card).
  List<Game> get allPlaying => [
    for (final g in games)
      if (g.status == GameStatus.playing) g,
  ];

  GamingData withDevice(Device d) => GamingData(
    devices: devices.any((x) => x.id == d.id)
        ? [for (final x in devices) x.id == d.id ? d : x]
        : [...devices, d],
    games: games,
    transfers: transfers,
  );

  GamingData withoutDevice(String id) => GamingData(
    devices: [
      for (final d in devices)
        if (d.id != id) d,
    ],
    games: [
      for (final g in games)
        g.copyWith(installedOn: {...g.installedOn}..remove(id)),
    ],
    transfers: transfers,
  );

  GamingData withGame(Game g) => GamingData(
    devices: devices,
    games: games.any((x) => x.id == g.id)
        ? [for (final x in games) x.id == g.id ? g : x]
        : [...games, g],
    transfers: transfers,
  );

  GamingData withoutGame(String id) => GamingData(
    devices: devices,
    games: [
      for (final g in games)
        if (g.id != id) g,
    ],
    transfers: transfers,
  );

  GamingData withTransfers(List<Transfer> t) =>
      GamingData(devices: devices, games: games, transfers: t);

  Map<String, Object?> toJson() => {
    'd': [for (final d in devices) d.toJson()],
    'g': [for (final g in games) g.toJson()],
    if (transfers.isNotEmpty) 't': [for (final t in transfers) t.toJson()],
  };

  static GamingData fromJson(Object? j) {
    if (j is! Map) return const GamingData();
    List<Object?> l(String k) => (j[k] as List?) ?? const [];
    return GamingData(
      devices: [for (final x in l('d')) ?Device.fromJson(x)],
      games: [for (final x in l('g')) ?Game.fromJson(x)],
      transfers: [for (final x in l('t')) ?Transfer.fromJson(x)],
    );
  }
}

// ------------------------------------------------------------- catalog

/// Specs for devices people often have, so adding one fills them in.
/// power: a rough 0–100 for how much it can run.
class DeviceSpec {
  const DeviceSpec(
    this.name,
    this.maker,
    this.year,
    this.shape, {
    required this.chip,
    required this.graphics,
    required this.ramGb,
    required this.screen,
    required this.battery,
    required this.storageGb,
    required this.os,
    required this.power,
    this.aliases = const [],
  });
  final String name;
  final String maker;
  final int year;
  final DeviceShape shape;
  final String chip;
  final String graphics;
  final int ramGb;
  final String screen;
  final String battery;
  final int storageGb;
  final String os;
  final int power;
  final List<String> aliases;

  Device toDevice(String id, {String? name}) => Device(
    id: id,
    name: name ?? this.name,
    shape: shape,
    uses: power >= 30 ? const {useEmulation, useModern} : const {useEmulation},
    maker: maker,
    year: year,
    os: os,
    chip: chip,
    graphics: graphics,
    ramGb: ramGb,
    screen: screen,
    battery: battery,
    storageGb: storageGb,
    power: power,
  );
}

const deviceCatalog = <DeviceSpec>[
  DeviceSpec(
    'Steam Deck OLED',
    'Valve',
    2023,
    DeviceShape.wide,
    chip: 'AMD APU (Zen 2, 4 cores)',
    graphics: 'RDNA 2 · 1.6 TFLOPS',
    ramGb: 16,
    screen: '7.4" OLED · 90 Hz',
    battery: '50 Wh · 3–12 h',
    storageGb: 1024,
    os: 'SteamOS',
    power: 55,
    aliases: ['deck oled'],
  ),
  DeviceSpec(
    'Steam Deck',
    'Valve',
    2022,
    DeviceShape.wide,
    chip: 'AMD APU (Zen 2, 4 cores)',
    graphics: 'RDNA 2 · 1.6 TFLOPS',
    ramGb: 16,
    screen: '7" LCD · 60 Hz',
    battery: '40 Wh · 2–8 h',
    storageGb: 512,
    os: 'SteamOS',
    power: 52,
    aliases: ['deck', 'steam deck lcd'],
  ),
  DeviceSpec(
    'Lenovo Legion Go 2',
    'Lenovo',
    2025,
    DeviceShape.wide,
    chip: 'AMD Ryzen Z2 Extreme',
    graphics: 'RDNA 3.5 · 16 CUs',
    ramGb: 32,
    screen: '8.8" OLED · 144 Hz',
    battery: '74 Wh',
    storageGb: 1024,
    os: 'Windows 11',
    power: 75,
    aliases: ['legion go 2', 'go 2'],
  ),
  DeviceSpec(
    'Lenovo Legion Go',
    'Lenovo',
    2023,
    DeviceShape.wide,
    chip: 'AMD Ryzen Z1 Extreme',
    graphics: 'RDNA 3 · 12 CUs',
    ramGb: 16,
    screen: '8.8" LCD · 144 Hz',
    battery: '49 Wh',
    storageGb: 512,
    os: 'Windows 11',
    power: 66,
    aliases: ['legion go'],
  ),
  DeviceSpec(
    'ROG Ally X',
    'ASUS',
    2024,
    DeviceShape.wide,
    chip: 'AMD Ryzen Z1 Extreme',
    graphics: 'RDNA 3 · 12 CUs',
    ramGb: 24,
    screen: '7" LCD · 120 Hz',
    battery: '80 Wh',
    storageGb: 1024,
    os: 'Windows 11',
    power: 68,
    aliases: ['ally x'],
  ),
  DeviceSpec(
    'ROG Ally',
    'ASUS',
    2023,
    DeviceShape.wide,
    chip: 'AMD Ryzen Z1 Extreme',
    graphics: 'RDNA 3 · 12 CUs',
    ramGb: 16,
    screen: '7" LCD · 120 Hz',
    battery: '40 Wh',
    storageGb: 512,
    os: 'Windows 11',
    power: 65,
    aliases: ['ally', 'rog ally'],
  ),
  DeviceSpec(
    'MSI Claw',
    'MSI',
    2024,
    DeviceShape.wide,
    chip: 'Intel Core Ultra 7',
    graphics: 'Intel Arc · 8 Xe cores',
    ramGb: 16,
    screen: '7" LCD · 120 Hz',
    battery: '53 Wh',
    storageGb: 1024,
    os: 'Windows 11',
    power: 60,
    aliases: ['claw'],
  ),
  DeviceSpec(
    'Retroid Pocket 5',
    'Retroid',
    2024,
    DeviceShape.wide,
    chip: 'Snapdragon 865',
    graphics: 'Adreno 650',
    ramGb: 8,
    screen: '5.5" OLED · 1080p',
    battery: '5000 mAh',
    storageGb: 128,
    os: 'Android 13',
    power: 32,
    aliases: ['rp5', 'retroid 5'],
  ),
  DeviceSpec(
    'Retroid Pocket Mini',
    'Retroid',
    2024,
    DeviceShape.wide,
    chip: 'Snapdragon 865',
    graphics: 'Adreno 650',
    ramGb: 6,
    screen: '3.92" AMOLED',
    battery: '4000 mAh',
    storageGb: 128,
    os: 'Android 13',
    power: 31,
    aliases: ['rp mini'],
  ),
  DeviceSpec(
    'AYN Odin 2',
    'AYN',
    2023,
    DeviceShape.wide,
    chip: 'Snapdragon 8 Gen 2',
    graphics: 'Adreno 740',
    ramGb: 12,
    screen: '6" LCD · 1080p',
    battery: '8000 mAh',
    storageGb: 256,
    os: 'Android 13',
    power: 42,
    aliases: ['odin 2', 'odin'],
  ),
  DeviceSpec(
    'AYN Thor',
    'AYN',
    2025,
    DeviceShape.vertical,
    chip: 'Snapdragon 8 Gen 2',
    graphics: 'Adreno 740',
    ramGb: 12,
    screen: '6" + 3.9" OLED',
    battery: '6000 mAh',
    storageGb: 256,
    os: 'Android 13',
    power: 42,
    aliases: ['thor'],
  ),
  DeviceSpec(
    'Trimui Brick',
    'Trimui',
    2024,
    DeviceShape.vertical,
    chip: 'Allwinner A133P',
    graphics: 'PowerVR GE8300',
    ramGb: 1,
    screen: '3.2" IPS · 1024×768',
    battery: '3000 mAh',
    storageGb: 8,
    os: 'Linux (stock / CrossMix)',
    power: 8,
    aliases: ['brick'],
  ),
  DeviceSpec(
    'Trimui Smart Pro',
    'Trimui',
    2023,
    DeviceShape.wide,
    chip: 'Allwinner A133P',
    graphics: 'PowerVR GE8300',
    ramGb: 1,
    screen: '4.96" IPS · 720p',
    battery: '5000 mAh',
    storageGb: 8,
    os: 'Linux (stock / CrossMix)',
    power: 8,
    aliases: ['smart pro', 'tsp'],
  ),
  DeviceSpec(
    'Anbernic RG35XX',
    'Anbernic',
    2023,
    DeviceShape.vertical,
    chip: 'Allwinner H700',
    graphics: 'Mali-G31',
    ramGb: 1,
    screen: '3.5" IPS · 640×480',
    battery: '3300 mAh',
    storageGb: 64,
    os: 'Linux (muOS / Knulli)',
    power: 7,
    aliases: ['rg35xx', 'rg35xx plus', 'rg35xx h'],
  ),
  DeviceSpec(
    'Anbernic RG406V',
    'Anbernic',
    2024,
    DeviceShape.vertical,
    chip: 'Unisoc T820',
    graphics: 'Mali-G57',
    ramGb: 8,
    screen: '4" IPS · 960×720',
    battery: '5500 mAh',
    storageGb: 128,
    os: 'Android 13',
    power: 20,
    aliases: ['rg406v'],
  ),
  DeviceSpec(
    'Miyoo Mini Plus',
    'Miyoo',
    2023,
    DeviceShape.vertical,
    chip: 'SigmaStar SSD202D',
    graphics: '—',
    ramGb: 0,
    screen: '3.5" IPS · 640×480',
    battery: '3000 mAh',
    storageGb: 0,
    os: 'OnionOS',
    power: 4,
    aliases: ['miyoo', 'miyoo mini'],
  ),
  DeviceSpec(
    'Nintendo Switch 2',
    'Nintendo',
    2025,
    DeviceShape.wide,
    chip: 'NVIDIA T239',
    graphics: 'Ampere · 1536 CUDA cores',
    ramGb: 12,
    screen: '7.9" LCD · 120 Hz',
    battery: '5220 mAh',
    storageGb: 256,
    os: 'Switch 2 system',
    power: 50,
    aliases: ['switch 2'],
  ),
  DeviceSpec(
    'Nintendo Switch OLED',
    'Nintendo',
    2021,
    DeviceShape.wide,
    chip: 'NVIDIA Tegra X1',
    graphics: 'Maxwell · 256 CUDA cores',
    ramGb: 4,
    screen: '7" OLED · 720p',
    battery: '4310 mAh',
    storageGb: 64,
    os: 'Switch system',
    power: 22,
    aliases: ['switch', 'switch oled'],
  ),
  DeviceSpec(
    'PlayStation 5',
    'Sony',
    2020,
    DeviceShape.console,
    chip: 'AMD Zen 2 (8 cores)',
    graphics: 'RDNA 2 · 10.3 TFLOPS',
    ramGb: 16,
    screen: 'TV',
    battery: '—',
    storageGb: 825,
    os: 'PS5 system',
    power: 85,
    aliases: ['ps5'],
  ),
  DeviceSpec(
    'Xbox Series X',
    'Microsoft',
    2020,
    DeviceShape.console,
    chip: 'AMD Zen 2 (8 cores)',
    graphics: 'RDNA 2 · 12 TFLOPS',
    ramGb: 16,
    screen: 'TV',
    battery: '—',
    storageGb: 1024,
    os: 'Xbox system',
    power: 87,
    aliases: ['series x', 'xbox'],
  ),
  DeviceSpec(
    'Gaming PC',
    '',
    0,
    DeviceShape.pc,
    chip: '',
    graphics: '',
    ramGb: 0,
    screen: 'Monitor',
    battery: '—',
    storageGb: 0,
    os: 'Windows',
    power: 80,
    aliases: ['pc', 'desktop'],
  ),
];

String _norm(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

/// The catalog entry a typed name means, if any ("rp5", "Legion Go 2").
DeviceSpec? lookupDevice(String name) {
  final n = _norm(name);
  if (n.isEmpty) return null;
  for (final d in deviceCatalog) {
    if (_norm(d.name) == n) return d;
  }
  for (final d in deviceCatalog) {
    if (d.aliases.any((a) => _norm(a) == n)) return d;
  }
  // Longest name or alias contained in what was typed.
  DeviceSpec? best;
  var len = 0;
  for (final d in deviceCatalog) {
    for (final a in [d.name, ...d.aliases]) {
      final x = _norm(a);
      if (x.length > len && (' $n ').contains(' $x ')) {
        best = d;
        len = x.length;
      }
    }
  }
  return best;
}

// --------------------------------------------------------------- tiers

/// Power each emulated system needs, by common short names.
const _systemPower = <String, int>{
  'atari': 2,
  'nes': 2,
  'famicom': 2,
  'gb': 2,
  'gbc': 2,
  'game boy': 2,
  'sms': 2,
  'master system': 2,
  'game gear': 2,
  'pce': 3,
  'tg16': 3,
  'genesis': 3,
  'mega drive': 3,
  'md': 3,
  'snes': 4,
  'sfc': 4,
  'neo geo': 5,
  'arcade': 6,
  'mame': 6,
  'gba': 5,
  'game boy advance': 5,
  'ps1': 9,
  'psx': 9,
  'playstation': 9,
  'n64': 14,
  'nintendo 64': 14,
  'ds': 14,
  'nds': 14,
  'saturn': 16,
  'psp': 18,
  'dreamcast': 18,
  'dc': 18,
  'gamecube': 26,
  'gc': 26,
  'ps2': 28,
  'playstation 2': 28,
  'wii': 28,
  '3ds': 30,
  'xbox': 40,
  'wii u': 40,
  'wiiu': 40,
  'vita': 36,
  'switch': 50,
  'ps3': 62,
  'playstation 3': 62,
  'xbox 360': 60,
};

/// How much power [system] needs (unknown systems: like PS1).
int systemPower(String system) {
  final s = _norm(system);
  return _systemPower[s] ??
      _systemPower.entries
          .where((e) => s.contains(e.key))
          .fold<int?>(null, (m, e) => m == null || e.value > m ? e.value : m) ??
      10;
}

/// The systems that suit a device best (for "its sweet spot").
List<String> sweetSpot(Device d) {
  final p = d.power;
  if (p <= 0) return const [];
  if (p < 10) return const ['GBA', 'SNES', 'PS1'];
  if (p < 25) return const ['PS1', 'N64', 'DS', 'PSP'];
  if (p < 45) return const ['PS2', 'GameCube', '3DS'];
  if (p < 60) return const ['Switch', 'Wii U', 'PS2 upscaled'];
  return const ['Switch', 'PS3', 'Modern PC games'];
}

enum Tier { s, a, b, c, x }

String tierLabel(Tier t) => t == Tier.x ? '✕' : t.name.toUpperCase();

String tierMeaning(Tier t) => switch (t) {
  Tier.s => 'Runs great',
  Tier.a => 'Runs well',
  Tier.b => 'Playable with tweaks',
  Tier.c => 'Struggles / stream it',
  Tier.x => "Won't run",
};

Tier tierNamed(String s) => Tier.values.firstWhere(
  (t) => t.name == s.toLowerCase() || tierLabel(t) == s,
  orElse: () => Tier.b,
);

/// The grade for [g] on [d]: your own if set, else an estimate from the
/// device's power vs what the game (or its system) needs. null = can't
/// tell (device power not known).
Tier? tierFor(Game g, Device d) {
  if (g.tiers[d.id] case final t?) return tierNamed(t);
  if (d.power <= 0) return null;
  // Consoles only run their own games; emulators don't run on them.
  if (d.shape == DeviceShape.console && g.emulated) return Tier.x;
  final need = g.emulated ? systemPower(g.system) : demandPower[g.demand];
  final ratio = d.power / need;
  if (ratio >= 1.6) return Tier.s;
  if (ratio >= 1.15) return Tier.a;
  if (ratio >= 0.9) return Tier.b;
  if (ratio >= 0.6) return Tier.c;
  return Tier.x;
}

/// Starting-point settings for [g] on [d] at [t] (your own win).
String suggestedSettings(Game g, Device d, Tier t) {
  if (g.settings[d.id] case final s? when s.isNotEmpty) return s;
  final handheld = d.shape != DeviceShape.pc && d.shape != DeviceShape.console;
  if (g.emulated) {
    return switch (t) {
      Tier.s => '3× resolution · Vulkan · widescreen patch if there is one',
      Tier.a => '2× resolution · Vulkan',
      Tier.b => 'Native resolution · frame skip 1 · Vulkan',
      Tier.c => 'Native · speed hacks on · expect slowdowns',
      Tier.x =>
        sweetSpot(d).isEmpty
            ? 'Too much for this device'
            : '${g.system} is too much · ${sweetSpot(d).join('/')} are its sweet spot',
    };
  }
  return switch (t) {
    Tier.s =>
      handheld
          ? 'High · 60 fps · FSR Quality · plugged in'
          : 'High / Ultra · 60+ fps',
    Tier.a => handheld ? 'Medium · 40 fps (40 Hz) · FSR off' : 'High · 60 fps',
    Tier.b => handheld ? 'Low · 30 fps · FSR Balanced' : 'Medium · 60 fps',
    Tier.c => 'Stream it from a stronger device (Moonlight / Steam Link)',
    Tier.x => "Won't run on it",
  };
}

/// A stable two-color gradient for a game with no art.
(int, int) artColors(String title) {
  var h = 0;
  for (final c in title.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  const pairs = [
    (0xFF3B2A14, 0xFFC08A35),
    (0xFF1D2B4F, 0xFF5D7BD5),
    (0xFF2A2A2A, 0xFF7D8B8F),
    (0xFF16324F, 0xFFD9822B),
    (0xFF1F5130, 0xFF5AC18E),
    (0xFF4A1D3F, 0xFFD25A8C),
    (0xFF3A1414, 0xFFC05A35),
    (0xFF2A1F6E, 0xFF8C7CF0),
  ];
  return pairs[h % pairs.length];
}

/// Vibes to pick from (or write your own).
const vibePresets = <(String, String, int)>[
  ('🐣', 'My little pocket buddy', 0xFFB0306A),
  ('🐴', 'My work horse', 0xFF2A4FA0),
  ('🛋️', 'Couch comfy', 0xFF9A5A10),
  ('✈️', 'Travel buddy', 0xFF2F7D4A),
  ('🛏️', 'Bedtime', 0xFF7A3FB5),
  ('📺', 'Big screen', 0xFF0F6E7A),
];

// ----------------------------------------------------- companion report

/// Apps worth showing in a device's Software (the full list is long).
const _gamingApps = [
  'retroarch',
  'dolphin',
  'pcsx2',
  'aethersx2',
  'nethersx2',
  'duckstation',
  'ppsspp',
  'cemu',
  'ryujinx',
  'yuzu',
  'citron',
  'eden',
  'sudachi',
  'xenia',
  'rpcs3',
  'lime3ds',
  'azahar',
  'citra',
  'vita3k',
  'melonds',
  'mgba',
  'flycast',
  'es-de',
  'emulationstation',
  'emudeck',
  'decky',
  'steam',
  'playnite',
  'moonlight',
  'sunshine',
  'epic games',
  'gog galaxy',
  'ea app',
  'ubisoft connect',
  'battle.net',
  'xbox',
  'winhanced',
  'heroic',
  'lutris',
  'bottles',
  'handheld companion',
  'legion space',
  'armoury crate',
  'trailersaver',
  'daijisho',
  'beacon',
  'pegasus',
];

bool isGamingApp(String name) {
  final n = name.toLowerCase();
  return _gamingApps.any(n.contains) || knownApp(name) != null;
}

/// Build 308: one game cc found installed on a device.
class ReportedGame {
  const ReportedGame(
    this.title, {
    this.source = '',
    this.id = '',
    this.sizeMb = 0,
    this.drive = '',
  });
  final String title;
  final String source;
  final String id;
  final int sizeMb;

  /// Build 312: the drive it's installed on ("C:", "D:", "/sdcard").
  final String drive;

  Map<String, Object?> toJson() => {
    't': title,
    if (source.isNotEmpty) 's': source,
    if (id.isNotEmpty) 'i': id,
    if (sizeMb > 0) 'mb': sizeMb,
    if (drive.isNotEmpty) 'dv': drive,
  };

  static ReportedGame? fromJson(Object? j) => j is Map && j['t'] is String
      ? ReportedGame(
          j['t'] as String,
          source: j['s'] is String ? j['s'] as String : '',
          id: j['i'] is String ? j['i'] as String : '',
          sizeMb: (j['mb'] as num?)?.toInt() ?? 0,
          drive: j['dv'] is String ? j['dv'] as String : '',
        )
      : null;
}

/// Build 312: which of [mounts] holds [path] (the longest match), else ''.
String driveOf(String path, Iterable<String> mounts) {
  if (path.isEmpty) return '';
  final p = path.replaceAll('\\', '/').toLowerCase();
  var best = '';
  for (final m in mounts) {
    final k = m.replaceAll('\\', '/').toLowerCase();
    if (k.isEmpty) continue;
    final hit = k.endsWith(':') || k.endsWith('/')
        ? p.startsWith(k)
        : p == k || p.startsWith('$k/');
    if (hit && k.length > best.length) best = m;
  }
  if (best.isEmpty && RegExp(r'^[a-z]:').hasMatch(p)) {
    return path.substring(0, 2).toUpperCase();
  }
  return best;
}

/// Build 312: a drive as people say it: "C:", "SD card", "Phone".
String driveLabel(String mount) {
  final m = mount.toLowerCase();
  if (m.isEmpty) return '';
  if (RegExp(r'^[a-z]:\\?$').hasMatch(m)) {
    return mount.substring(0, 2).toUpperCase();
  }
  if (m.contains('emulated') || m == '/data' || m == '/sdcard') return 'Phone';
  if (m.startsWith('/storage/') ||
      m.contains('sdcard') ||
      m.contains('media/')) {
    return 'SD card';
  }
  if (m == '/') return 'System';
  final parts = mount.split(RegExp(r'[\\/]')).where((x) => x.isNotEmpty);
  return parts.isEmpty ? mount : parts.last;
}

/// Build 330: Android shows its own storage at /data and at
/// /storage/emulated/0: the same disk, so "Phone" was listed twice and
/// counted twice. Keeps the first of each label for phone storage, and
/// drops any drive that's the same size and free space as one kept.
List<DriveInfo> uniqueDrives(List<DriveInfo> l) {
  final kept = <DriveInfo>[];
  for (final d in l) {
    final label = driveLabel(d.mount);
    if (kept.any(
      (k) =>
          (label == 'Phone' && driveLabel(k.mount) == 'Phone') ||
          (k.totalMb == d.totalMb && (k.freeMb - d.freeMb).abs() < 64),
    )) {
      continue;
    }
    kept.add(d);
  }
  return kept;
}

/// [uniqueDrives] for a report's raw `storage` list.
List<Map<dynamic, dynamic>> uniqueStorage(List<Map<dynamic, dynamic>> l) {
  final keep = uniqueDrives([
    for (final x in l)
      DriveInfo(
        '${x['mount'] ?? ''}',
        ((x['totalMb'] as num?) ?? 0).toInt(),
        ((x['freeMb'] as num?) ?? 0).toInt(),
      ),
  ]).map((d) => d.mount).toSet();
  final seen = <String>{};
  return [
    for (final x in l)
      if (keep.contains('${x['mount'] ?? ''}') &&
          seen.add('${x['mount'] ?? ''}'))
        x,
  ];
}

/// Build 308: one ROM folder cc found.
class RomSet {
  const RomSet(this.system, {this.count = 0, this.sizeMb = 0});
  final String system;
  final int count;
  final int sizeMb;

  Map<String, Object?> toJson() => {
    'sy': system,
    if (count > 0) 'n': count,
    if (sizeMb > 0) 'mb': sizeMb,
  };

  static RomSet? fromJson(Object? j) => j is Map && j['sy'] is String
      ? RomSet(
          j['sy'] as String,
          count: (j['n'] as num?)?.toInt() ?? 0,
          sizeMb: (j['mb'] as num?)?.toInt() ?? 0,
        )
      : null;
}

/// Build 308: which catalog device a cc report is, from what the device
/// says about itself: the maker's model name ("Legion Go 2 8AHP2"), then
/// maker + model, then the CPU. Null when it can't tell.
DeviceSpec? specFromReport(Map<String, Object?> r, {String current = ''}) {
  String s(String k) => r[k] is String ? (r[k] as String).trim() : '';
  for (final n in [s('family'), '${s('maker')} ${s('model')}'.trim()]) {
    if (n.isEmpty) continue;
    final hit = lookupDevice(n);
    if (hit != null) return hit;
  }
  final cpu = _norm(s('cpu'));
  if (cpu.isEmpty) return null;
  final byChip = [
    for (final d in deviceCatalog)
      if (d.chip.isNotEmpty && (' $cpu ').contains(' ${_norm(d.chip)} ')) d,
  ];
  if (byChip.length == 1) return byChip.single;
  // Several share the chip: keep the one it's already called, if any.
  final now = lookupDevice(current);
  return byChip.contains(now) ? now : null;
}

/// "AMD Ryzen Z2 Extreme w/ Radeon 890M Graphics" → "AMD Ryzen Z2 Extreme".
String cleanCpu(String cpu) => cpu
    .replaceAll(RegExp(r'\s+(w/|with)\s.*$', caseSensitive: false), '')
    .replaceAll(RegExp(r'\((R|TM)\)', caseSensitive: false), '')
    .replaceAll(RegExp(r'\s+\d+-Core Processor$', caseSensitive: false), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// "AMD Radeon(TM) 890M Graphics" → "AMD Radeon 890M".
String cleanGpu(String gpu) => gpu
    .replaceAll(RegExp(r'\((R|TM)\)', caseSensitive: false), '')
    .replaceAll(RegExp(r'\s+Graphics$', caseSensitive: false), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Windows reports a little less memory than is fitted (31.3 GB for 32).
int ramGbFromMb(num mb) {
  const sizes = [1, 2, 3, 4, 6, 8, 12, 16, 24, 32, 48, 64, 96, 128, 192, 256];
  final gb = mb / 1024;
  for (final x in sizes) {
    if (x >= gb * 0.97) return x;
  }
  return gb.round();
}

/// [d] updated from a Calm Companion report (PROTOCOL.md v1). Fields the
/// report doesn't have keep what you typed.
Device applyCompanionReport(Device d, Map<String, Object?> r, DateTime at) {
  String? s(String k) => r[k] is String && (r[k] as String).trim().isNotEmpty
      ? (r[k] as String).trim()
      : null;
  final storage = uniqueStorage([
    for (final x in (r['storage'] as List?) ?? const [])
      if (x is Map) x,
  ]);
  final totalMb = storage.fold<num>(
    0,
    (n, x) => n + ((x['totalMb'] as num?) ?? 0),
  );
  final freeMb = storage.fold<num>(
    0,
    (n, x) => n + ((x['freeMb'] as num?) ?? 0),
  );
  final bat = r['battery'] is Map ? r['battery'] as Map : null;
  final apps = [
    for (final a in (r['apps'] as List?) ?? const [])
      if (a is Map && a['name'] is String && isGamingApp(a['name'] as String))
        SoftwareItem(
          a['name'] as String,
          version: a['version'] is String ? a['version'] as String : '',
          // Build 312 (cc 12): the app's own icon; big ones are left out
          // so the saved device stays small.
          icon: a['icon'] is String && (a['icon'] as String).length < 60000
              ? a['icon'] as String
              : '',
          where: a['source'] is String ? a['source'] as String : '',
        ),
  ];
  // Keep your update flags on apps you already had.
  final had = {for (final x in d.software) x.name.toLowerCase(): x};
  final software = [
    for (final a in apps)
      SoftwareItem(
        a.name,
        version: a.version,
        update: had[a.name.toLowerCase()]?.update ?? false,
        icon: a.icon.isNotEmpty
            ? a.icon
            : had[a.name.toLowerCase()]?.icon ?? '',
        where: a.where,
      ),
    for (final x in d.software)
      if (!apps.any((a) => a.name.toLowerCase() == x.name.toLowerCase())) x,
  ];
  final games = [
    for (final g in (r['games'] as List?) ?? const [])
      if (g is Map && g['title'] is String && g['installed'] != false)
        g['title'] as String,
  ];
  final roms = ((r['roms'] as List?) ?? const []).fold<int>(
    0,
    (n, x) => n + (x is Map ? (x['count'] as num?)?.toInt() ?? 0 : 0),
  );
  final os = [s('os'), s('osVersion')].whereType<String>().join(' · ');
  // Build 308: the catalog entry is chosen from what the device says it is,
  // so a Legion Go 2 named "Legion Go" gets the Go 2's specs.
  final spec = specFromReport(r, current: d.name);
  if (spec != null && lookupDevice(d.name) != spec) {
    final c = spec.toDevice(d.id);
    final t = d.typed;
    d = d.copyWith(
      name: lookupDevice(d.name) != null ? spec.name : null,
      maker: c.maker,
      year: c.year,
      shape: c.shape,
      graphics: t.contains('graphics') ? null : c.graphics,
      screen: t.contains('screen') ? null : c.screen,
      battery: t.contains('battery') ? null : c.battery,
      ramGb: t.contains('ram') ? null : c.ramGb,
      power: c.power,
    );
  }
  final t = d.typed;
  final display = r['display'] is Map ? r['display'] as Map : null;
  final hz = (display?['refreshHz'] as num?)?.toInt() ?? 0;
  final screenBase = d.screen.split(' · ').first;
  final screen = hz > 1 && screenBase.isNotEmpty
      ? '$screenBase · $hz Hz'
      : null;
  final designWh = (bat?['designWh'] as num?)?.toInt() ?? 0;
  final gpu = s('gpu');
  final cpu = s('cpu');
  final measured = <String>{
    if (cpu != null && !t.contains('chip')) 'chip',
    if (gpu != null && !t.contains('graphics')) 'graphics',
    if (r['ramMb'] is num && !t.contains('ram')) 'ram',
    if (screen != null && !t.contains('screen')) 'screen',
    if (designWh > 0 && !t.contains('battery')) 'battery',
    if (os.isNotEmpty && !t.contains('os')) 'os',
    if (totalMb > 0) 'storage',
  };
  return d.copyWith(
    os: os.isEmpty || t.contains('os') ? null : os,
    maker: d.maker.isEmpty ? s('maker') : null,
    chip: cpu == null || t.contains('chip') ? null : cleanCpu(cpu),
    graphics: gpu == null || t.contains('graphics') ? null : cleanGpu(gpu),
    screen: t.contains('screen') ? null : screen,
    battery: designWh > 0 && !t.contains('battery') ? '$designWh Wh' : null,
    measured: measured,
    problems: [
      for (final p in (r['problems'] as List?) ?? const [])
        if (p is String) p,
    ],
    setup: CompanionSetup.fromJson(r['companion']),
    installed: [
      for (final g in (r['games'] as List?) ?? const [])
        if (g is Map && g['title'] is String && g['installed'] != false)
          ReportedGame(
            (g['title'] as String).trim(),
            source: '${g['source'] ?? 'steam'}',
            id: '${g['id'] ?? ''}',
            sizeMb: (g['sizeMb'] as num?)?.toInt() ?? 0,
            drive: driveOf('${g['path'] ?? ''}', [
              for (final x in storage) '${x['mount'] ?? ''}',
            ]),
          ),
    ],
    romSets: [
      for (final x in (r['roms'] as List?) ?? const [])
        if (x is Map && ((x['count'] as num?) ?? 0) > 0)
          RomSet(
            '${x['system'] ?? ''}',
            count: (x['count'] as num).toInt(),
            sizeMb: ((x['sizeMb'] as num?) ?? 0).toInt(),
          ),
    ],
    ramGb: r['ramMb'] is num && !t.contains('ram')
        ? ramGbFromMb(r['ramMb'] as num)
        : null,
    storageGb: totalMb > 0 ? (totalMb / 1024).round() : null,
    freeGb: totalMb > 0 ? (freeMb / 1024).round() : null,
    batteryHealth: (bat?['healthPercent'] as num?)?.toInt(),
    software: software,
    reportedGames: games,
    romCount: roms,
    drives: [
      for (final x in storage)
        if (((x['totalMb'] as num?) ?? 0) > 0)
          DriveInfo(
            '${x['mount'] ?? ''}',
            (x['totalMb'] as num).toInt(),
            ((x['freeMb'] as num?) ?? 0).toInt(),
          ),
    ],
    health: {
      if (r['health'] case final Map h)
        for (final e in h.entries)
          if (e.value is num || e.value is List) '${e.key}': e.value,
      if (bat?['percent'] case final num p) 'batteryPercent': p,
      if (bat?['charging'] case final bool c) 'charging': c,
    },
    companion: d.companion?.seen(at),
  );
}

/// Build 279: addresses to look for a paired PC on when its saved one
/// doesn't answer (it moved networks, e.g. onto this phone's hotspot).
/// Only this phone's own private /24 networks: never the internet.
List<String> companionScanHosts(List<String> ownIps, {String? skip}) {
  bool private(List<int> o) =>
      o[0] == 10 ||
      (o[0] == 192 && o[1] == 168) ||
      (o[0] == 172 && o[1] >= 16 && o[1] <= 31);
  final out = <String>[];
  final seen = <String>{};
  for (final ip in ownIps) {
    final o = ip.split('.').map(int.tryParse).toList();
    if (o.length != 4 || o.any((x) => x == null || x < 0 || x > 255)) {
      continue;
    }
    final n = o.cast<int>();
    if (!private(n)) continue;
    final net = '${n[0]}.${n[1]}.${n[2]}';
    if (!seen.add(net)) continue;
    for (var h = 1; h <= 254; h++) {
      final c = '$net.$h';
      if (c != ip && c != skip) out.add(c);
    }
  }
  return out;
}

/// Build 330: cc 15's `companion` block, for the device's "All set?"
/// checklist. Older cc sends none (no checklist).
class CompanionSetup {
  const CompanionSetup({
    required this.build,
    this.autoUpdate,
    this.background,
    this.romFolders = 0,
    this.appFolders = 0,
    this.canSelfUpdate = false,
    this.updateReady,
  });

  final int build;
  final bool? autoUpdate;

  /// Start with Windows / keep running in the background; null where cc
  /// can't do that.
  final bool? background;
  final int romFolders;
  final int appFolders;
  final bool canSelfUpdate;

  /// A downloaded update waiting to install.
  final int? updateReady;

  static CompanionSetup? fromJson(Object? j) {
    if (j is! Map || j['build'] is! num) return null;
    bool? b(String k) => j[k] is bool ? j[k] as bool : null;
    int n(String k) => (j[k] as num?)?.toInt() ?? 0;
    return CompanionSetup(
      build: (j['build'] as num).toInt(),
      autoUpdate: b('autoUpdate'),
      background: b('background'),
      romFolders: n('romFolders'),
      appFolders: n('appFolders'),
      canSelfUpdate: b('canSelfUpdate') ?? false,
      updateReady: (j['updateReady'] as num?)?.toInt(),
    );
  }

  Map<String, Object?> toJson() => {
    'build': build,
    'autoUpdate': ?autoUpdate,
    'background': ?background,
    'romFolders': romFolders,
    'appFolders': appFolders,
    'canSelfUpdate': canSelfUpdate,
    'updateReady': ?updateReady,
  };

  /// The checklist: (label, ok, how to fix). `ok` null = not offered.
  List<(String, bool?, String)> checks({int? latest, bool emulates = true}) => [
    (
      latest == null || build >= latest
          ? 'Calm Companion up to date (build $build)'
          : 'Calm Companion build $build · $latest is out',
      updateReady != null ? false : (latest == null || build >= latest),
      updateReady != null
          ? 'Build $updateReady is downloaded: open Calm Companion to install it'
          : 'Open Calm Companion › Check for updates',
    ),
    (
      'Updates itself',
      canSelfUpdate ? autoUpdate : null,
      'Calm Companion › Settings › Update by itself',
    ),
    (
      'Runs in the background',
      background,
      'Calm Companion › Settings › Start with the device',
    ),
    if (emulates)
      (
        romFolders == 0
            ? 'No ROM folders'
            : '$romFolders ROM folder${romFolders == 1 ? '' : 's'}',
        romFolders > 0,
        'Calm Companion › Folders › Add ROM folder',
      ),
  ];
}
