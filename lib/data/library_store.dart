import 'dart:convert';

import '../core/gaming.dart';
import '../core/library.dart';
import '../platform/ai_key.dart';
import '../platform/web_json.dart';
import 'task_store.dart';

/// Your store libraries for one Gaming project (pref `gaming.library.<id>`
/// holds what each source last sent; `gaming.library.at.<id>.<source>`
/// when). Keys are your own, sealed on the phone, and only sent to their
/// own service (the Steam key to api.steampowered.com, OpenXBL to xbl.io,
/// SteamGridDB to steamgriddb.com).
class LibraryStore {
  static WebJson http = webJson;

  static String _key(int listId) => 'gaming.library.$listId';
  static final _parsed = <String, List<OwnedGame>>{};

  static List<OwnedGame> owned(TaskStore s, int listId) {
    final raw = s.pref(_key(listId));
    if (raw == null || raw.isEmpty) return const [];
    final hit = _parsed[raw];
    if (hit != null) return hit;
    List<OwnedGame> out;
    try {
      final j = jsonDecode(raw);
      out = List.unmodifiable([
        if (j is List)
          for (final x in j) ?OwnedGame.fromJson(x),
      ]);
    } on FormatException {
      out = const [];
    }
    if (_parsed.length > 4) _parsed.clear();
    return _parsed[raw] = out;
  }

  static DateTime? syncedAt(TaskStore s, int listId, String from) =>
      DateTime.tryParse(s.pref('gaming.library.at.$listId.$from') ?? '');

  /// Replaces what [from] sent before with [fresh].
  static Future<void> put(
    TaskStore s,
    int listId,
    String from,
    List<OwnedGame> fresh,
  ) async {
    await s.setPref(
      _key(listId),
      jsonEncode([
        for (final g in mergeLibrary(owned(s, listId), from, fresh)) g.toJson(),
      ]),
    );
    await s.setPref('gaming.library.at.$listId.$from', s.now.toIso8601String());
  }

  /// Your owned Steam games (needs the Web API key and your SteamID64).
  /// null = couldn't read them; the message says why.
  static Future<String?> syncSteam(TaskStore s, int listId) async {
    final key = await SealedKey.steam.read(s);
    final id = s.pref('gaming.steamid') ?? '';
    if (key == null || id.isEmpty) return 'Add your Steam key and profile';
    final (st, j) = await http(
      'GET',
      Uri.parse('https://api.steampowered.com/IPlayerService/GetOwnedGames/v1/')
          .replace(
            queryParameters: {
              'key': key,
              'steamid': id,
              'include_appinfo': '1',
              'include_played_free_games': '1',
            },
          ),
    );
    if (st == 401 || st == 403) return 'Steam didn\'t accept the key';
    if (st != 200) return st == 0 ? 'No connection' : 'Steam error ($st)';
    final games = parseSteamOwned(j);
    if (games.isEmpty) {
      return 'No games came back: in Steam, set Game details to Public';
    }
    await put(s, listId, 'steam', games);
    return null;
  }

  /// Your Xbox games through OpenXBL (needs its free key).
  static Future<String?> syncXbox(TaskStore s, int listId) async {
    final key = await SealedKey.xbox.read(s);
    if (key == null) return 'Add your OpenXBL key';
    final (st, j) = await http(
      'GET',
      Uri.parse('https://xbl.io/api/v2/player/titleHistory'),
      headers: {'X-Authorization': key},
    );
    if (st == 401 || st == 403) return 'OpenXBL didn\'t accept the key';
    if (st != 200) return st == 0 ? 'No connection' : 'OpenXBL error ($st)';
    await put(s, listId, 'xbox', parseXboxTitles(j));
    return null;
  }

  /// A companion report arrived: keep everything it owns.
  static Future<void> fromReport(
    TaskStore s,
    int listId,
    String deviceId,
    Map<String, Object?> report,
  ) => put(s, listId, 'device:$deviceId', ownedFromReport(report, deviceId));

  /// Box art for a game: Steam's own when there's a Steam id, else
  /// SteamGridDB (with your free key). '' when none was found.
  static Future<String> findArt(TaskStore s, Game g) async {
    if (g.steamId.isNotEmpty) return steamArt(g.steamId);
    final key = await SealedKey.art.read(s);
    if (key == null) return '';
    final auth = {'Authorization': 'Bearer $key'};
    final (st, j) = await http(
      'GET',
      Uri.parse(
        'https://www.steamgriddb.com/api/v2/search/autocomplete/'
        '${Uri.encodeComponent(g.title)}',
      ),
      headers: auth,
    );
    final data = st == 200 && j is Map && j['data'] is List
        ? j['data'] as List
        : const [];
    final id = data.whereType<Map>().firstOrNull?['id'];
    if (id == null) return '';
    final (st2, j2) = await http(
      'GET',
      Uri.parse('https://www.steamgriddb.com/api/v2/grids/game/$id')
          .replace(queryParameters: {'dimensions': '600x900'}),
      headers: auth,
    );
    final grids = st2 == 200 && j2 is Map && j2['data'] is List
        ? j2['data'] as List
        : const [];
    final url = grids.whereType<Map>().firstOrNull?['url'];
    return url is String && url.startsWith('https://') ? url : '';
  }

  static final _busy = <int>{};
  static bool busy(int listId) => _busy.contains(listId);

  /// Finds art for up to [max] games that have none (one at a time).
  static Future<int> fillArt(TaskStore s, int listId, {int max = 40}) async {
    if (!_busy.add(listId)) return 0;
    var n = 0;
    try {
      final d = _gaming(s, listId);
      for (final g in d.games.where((g) => g.art.isEmpty).take(max)) {
        final a = await findArt(s, g);
        if (a.isEmpty) continue;
        final now = _gaming(s, listId);
        final cur = now.game(g.id);
        if (cur == null) continue;
        await _save(s, listId, now.withGame(cur.copyWith(art: a)));
        n++;
      }
    } finally {
      _busy.remove(listId);
    }
    return n;
  }

  // Same storage the Gaming page uses (pref gaming.<listId>).
  static GamingData _gaming(TaskStore s, int listId) {
    final raw = s.pref('gaming.$listId');
    if (raw == null || raw.isEmpty) return const GamingData();
    try {
      return GamingData.fromJson(jsonDecode(raw));
    } on FormatException {
      return const GamingData();
    }
  }

  static Future<void> _save(TaskStore s, int listId, GamingData d) =>
      s.setPref('gaming.$listId', jsonEncode(d.toJson()));
}
