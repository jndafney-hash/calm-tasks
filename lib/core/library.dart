import 'gaming.dart';

/// Your store libraries (build 267): what you own on each store, gathered
/// from Steam (Web API key), Xbox (OpenXBL key) and Calm Companion reports
/// (GOG Galaxy, Epic, Heroic, plus stores linked in Galaxy). Pure Dart.

const storeNames = {
  'steam': 'Steam',
  'gog': 'GOG',
  'epic': 'Epic',
  'xbox': 'Xbox',
  'playstation': 'PlayStation',
  'ubisoft': 'Ubisoft',
  'ea': 'EA',
  'battlenet': 'Battle.net',
  'amazon': 'Amazon',
};

String storeName(String source) => storeNames[source] ?? source;

class OwnedGame {
  const OwnedGame({
    required this.source,
    required this.id,
    required this.title,
    this.art = '',
    this.from = '',
  });
  final String source;
  final String id;
  final String title;
  final String art;

  /// Which device's companion (or 'steam' / 'xbox' for the online ones).
  final String from;

  String get key => '$source:$id';

  Map<String, Object?> toJson() => {
    's': source,
    'id': id,
    't': title,
    if (art.isNotEmpty) 'a': art,
    if (from.isNotEmpty) 'f': from,
  };

  static OwnedGame? fromJson(Object? j) {
    if (j is! Map || j['s'] is! String || j['t'] is! String) return null;
    return OwnedGame(
      source: j['s'] as String,
      id: '${j['id'] ?? ''}',
      title: j['t'] as String,
      art: j['a'] is String ? j['a'] as String : '',
      from: j['f'] is String ? j['f'] as String : '',
    );
  }
}

/// Every game a companion report lists, installed or not.
List<OwnedGame> ownedFromReport(Map<String, Object?> r, String deviceId) => [
  for (final g in (r['games'] as List?) ?? const [])
    if (g is Map &&
        g['title'] is String &&
        g['source'] is String &&
        (g['title'] as String).trim().isNotEmpty)
      OwnedGame(
        source: g['source'] as String,
        id: '${g['id'] ?? ''}',
        title: (g['title'] as String).trim(),
        from: deviceId,
      ),
];

/// Steam `IPlayerService/GetOwnedGames` (include_appinfo=1).
List<OwnedGame> parseSteamOwned(Object? j) {
  final r = j is Map ? j['response'] : null;
  final games = r is Map && r['games'] is List ? r['games'] as List : const [];
  return [
    for (final g in games)
      if (g is Map && g['appid'] != null && g['name'] is String)
        OwnedGame(
          source: 'steam',
          id: '${g['appid']}',
          title: g['name'] as String,
          art: steamArt('${g['appid']}'),
          from: 'steam',
        ),
  ];
}

/// OpenXBL `player/titleHistory`: games (not apps) you've played or own.
List<OwnedGame> parseXboxTitles(Object? j) {
  final titles = j is Map && j['titles'] is List ? j['titles'] as List : [];
  return [
    for (final t in titles)
      if (t is Map &&
          t['name'] is String &&
          t['titleId'] != null &&
          '${t['type'] ?? 'Game'}' == 'Game')
        OwnedGame(
          source: 'xbox',
          id: '${t['titleId']}',
          title: t['name'] as String,
          art: t['displayImage'] is String
              ? (t['displayImage'] as String).replaceFirst(
                  'http://',
                  'https://',
                )
              : '',
          from: 'xbox',
        ),
  ];
}

/// Steam's portrait box art for an app.
String steamArt(String appId) =>
    'https://cdn.cloudflare.steamstatic.com/steam/apps/$appId/library_600x900.jpg';

/// For matching the same game across stores ("DOOM™ (2016)" ≈ "Doom 2016").
String normTitle(String t) => t
    .toLowerCase()
    .replaceAll(RegExp(r'[™®©]'), '')
    .replaceAll(RegExp(r'\b(game of the year|goty|definitive|edition)\b'), '')
    .replaceAll(RegExp(r'[^a-z0-9]+'), '');

/// Replaces what one source sent before with its new list.
List<OwnedGame> mergeLibrary(
  List<OwnedGame> had,
  String from,
  List<OwnedGame> fresh,
) {
  final seen = <String>{};
  return [
    for (final g in had)
      if (g.from != from) g,
    for (final g in fresh)
      if (seen.add(g.key)) g,
  ];
}

/// One row per game across stores: the stores you own it on.
class LibraryRow {
  LibraryRow(this.title, this.owned);
  final String title;
  final List<OwnedGame> owned;
  String get art =>
      owned.map((o) => o.art).firstWhere((a) => a.isNotEmpty, orElse: () => '');
  String get steamId =>
      owned.where((o) => o.source == 'steam').firstOrNull?.id ?? '';
  Set<String> get keys => {for (final o in owned) o.key};
}

List<LibraryRow> libraryRows(List<OwnedGame> all) {
  final by = <String, LibraryRow>{};
  for (final g in all) {
    final n = normTitle(g.title);
    if (n.isEmpty) continue;
    final row = by[n];
    if (row == null) {
      by[n] = LibraryRow(g.title, [g]);
    } else if (!row.owned.any((o) => o.key == g.key)) {
      row.owned.add(g);
    }
  }
  return by.values.toList()
    ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
}

/// Adds library games that aren't in your games yet to the backlog (and
/// tags games you already have with where you own them). Returns the new
/// data and how many were added.
(GamingData, int) importLibrary(
  GamingData d,
  List<LibraryRow> rows,
  DateTime now,
) {
  final byTitle = {
    for (final g in d.games)
      if (!g.emulated) normTitle(g.title): g,
  };
  var out = d;
  var added = 0;
  var n = 0;
  for (final r in rows) {
    final had = byTitle[normTitle(r.title)];
    if (had != null) {
      final stores = {...had.stores, ...r.keys};
      if (stores.length != had.stores.length ||
          (had.art.isEmpty && r.art.isNotEmpty) ||
          (had.steamId.isEmpty && r.steamId.isNotEmpty)) {
        out = out.withGame(
          had.copyWith(
            stores: stores,
            art: had.art.isEmpty ? r.art : null,
            steamId: had.steamId.isEmpty ? r.steamId : null,
          ),
        );
      }
      continue;
    }
    added++;
    out = out.withGame(
      Game(
        id: 'lib${now.microsecondsSinceEpoch}-${n++}',
        title: r.title,
        system: storeName(r.owned.first.source),
        steamId: r.steamId,
        art: r.art,
        stores: r.keys,
        addedAt: now,
      ),
    );
  }
  return (out, added);
}

/// Marks transfers done once the game shows up installed on that device.
List<Transfer> settleTransfers(
  List<Transfer> transfers,
  String deviceName,
  List<String> installedTitles,
) {
  final have = {for (final t in installedTitles) normTitle(t)};
  return [
    for (final t in transfers)
      !t.done &&
              t.to.toLowerCase() == deviceName.toLowerCase() &&
              have.contains(normTitle(t.what))
          ? t.toggled()
          : t,
  ];
}
