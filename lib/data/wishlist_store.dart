import 'dart:convert';

import '../core/wishlist.dart';
import '../platform/notifications.dart';
import '../platform/web_json.dart';
import 'task_store.dart';

/// Your wishlist for one Gaming project (pref `wishlist.<listId>`), price
/// checks through CheapShark (no account needed), and importing your
/// public Steam wishlist. Prices are checked when you open Modern mode,
/// at most every 6 hours, or when you pull to refresh.
class WishlistStore {
  static WebJson http = webJson;
  static const every = Duration(hours: 6);
  static const _cs = 'https://www.cheapshark.com/api/1.0';
  static Map<String, String>? _stores;

  static String _key(int listId) => 'wishlist.$listId';

  // Parsed once per saved text (the Gaming page rebuilds often).
  static final _parsed = <String, List<WishItem>>{};

  static List<WishItem> items(TaskStore s, int listId) {
    final raw = s.pref(_key(listId));
    if (raw == null || raw.isEmpty) return const [];
    final hit = _parsed[raw];
    if (hit != null) return hit;
    List<WishItem> out;
    try {
      final j = jsonDecode(raw);
      out = List.unmodifiable([
        if (j is List)
          for (final x in j) ?WishItem.fromJson(x),
      ]);
    } on FormatException {
      out = const [];
    }
    if (_parsed.length > 8) _parsed.clear();
    return _parsed[raw] = out;
  }

  static Future<void> save(TaskStore s, int listId, List<WishItem> items) =>
      s.setPref(_key(listId), jsonEncode([for (final i in items) i.toJson()]));

  static Future<void> put(TaskStore s, int listId, WishItem item) {
    final all = items(s, listId);
    return save(s, listId, [
      for (final i in all) i.id == item.id ? item : i,
      if (!all.any((i) => i.id == item.id)) item,
    ]);
  }

  static Future<void> remove(TaskStore s, int listId, String id) =>
      save(s, listId, [
        for (final i in items(s, listId))
          if (i.id != id) i,
      ]);

  static Future<Map<String, String>> stores() async {
    if (_stores != null) return _stores!;
    final (st, j) = await http('GET', Uri.parse('$_cs/stores'));
    final m = st == 200 ? parseStores(j) : <String, String>{};
    if (m.isNotEmpty) _stores = m;
    return m;
  }

  /// Games matching [title], for adding one.
  static Future<
    List<({String id, String title, String steamAppId, double cheapest})>
  >
  search(String title) async {
    final (st, j) = await http(
      'GET',
      Uri.parse('$_cs/games')
          .replace(queryParameters: {'title': title, 'limit': '20'}),
    );
    return st == 200 ? parseGameSearch(j) : const [];
  }

  /// Fresh prices for one game (finds its CheapShark id from the Steam app
  /// id or the title the first time).
  static Future<WishItem> check(WishItem i, DateTime now) async {
    var dealsId = i.dealsId;
    if (dealsId.isEmpty) {
      final q = i.steamAppId.isNotEmpty
          ? {'steamAppID': i.steamAppId}
          : {'title': i.title, 'exact': '1'};
      final (st, j) = await http(
        'GET',
        Uri.parse('$_cs/games').replace(queryParameters: q),
      );
      final found = st == 200 ? parseGameSearch(j) : const [];
      if (found.isEmpty) return i.copyWith(checked: now);
      dealsId = found.first.id;
    }
    final names = await stores();
    final (st, j) = await http(
      'GET',
      Uri.parse('$_cs/games').replace(queryParameters: {'id': dealsId}),
    );
    if (st != 200) return i.copyWith(dealsId: dealsId);
    final r = parseGameDeals(j, names);
    return i.copyWith(
      dealsId: dealsId,
      title: i.title.isEmpty ? r.title : null,
      steamAppId: i.steamAppId.isEmpty ? r.steamAppId : null,
      deals: r.deals,
      lowest: r.lowest,
      checked: now,
      history: r.deals.isEmpty ? null : i.withPoint(now, r.deals.first.price),
    );
  }

  /// Build 300: the Steam name and release date for games not out yet
  /// (once known to be out, Steam isn't asked again).
  static Future<WishItem> details(WishItem i, DateTime now) async {
    if (i.steamAppId.isEmpty) return i;
    // Build 318: also asked once for the picture address.
    final known =
        i.releaseDay != null ||
        (i.title.isNotEmpty && (i.releaseInfo?.isOut(now) ?? false));
    if (known && i.art.isNotEmpty) return i;
    final (st, j) = await http(
      'GET',
      Uri.parse('https://store.steampowered.com/api/appdetails').replace(
        queryParameters: {
          'appids': i.steamAppId,
          'filters': 'basic,release_date',
        },
      ),
    );
    if (st != 200) return i;
    final d = parseSteamDetails(j, i.steamAppId);
    return i.copyWith(
      title: i.title.isEmpty && d.name.isNotEmpty ? d.name : null,
      release: d.release.isEmpty ? null : d.release,
      art: d.art.isEmpty ? null : d.art,
    );
  }

  /// Puts the release day on your Calendar as a task (with a reminder that
  /// day). Returns the task id.
  static Future<int?> toCalendar(
    TaskStore s,
    int listId,
    WishItem i, {
    bool remind = true,
  }) async {
    final r = i.releaseInfo;
    if (r == null) return null;
    final t = await s.addTask(
      title: '🎮 ${i.title.isEmpty ? 'Game' : i.title} comes out',
      due: r.day,
      reminder: remind ? 0 : null,
      note: [
        if (!r.exact) 'Rough date: ${r.label}',
        if (i.link.isNotEmpty) i.link,
      ].join('\n'),
    );
    await put(s, listId, i.copyWith(calendarTask: t.id));
    return t.id;
  }

  static final _busy = <int>{};
  static bool busy(int listId) => _busy.contains(listId);

  /// Checks every game (one at a time, gently) and notifies about drops.
  /// [force] skips the 6 hour wait.
  static Future<int> refresh(
    TaskStore s,
    int listId, {
    bool force = false,
  }) async {
    if (!_busy.add(listId)) return 0;
    var drops = 0;
    try {
      await _resyncSteam(s, listId, force: force);
      for (final i in items(s, listId)) {
        final c = i.checked;
        final noArt = i.steamAppId.isNotEmpty && i.art.isEmpty;
        if (!force && !noArt && c != null && s.now.difference(c) < every) {
          continue;
        }
        final n = await details(await check(i, s.now), s.now);
        var out = n;
        if (n.alert) {
          final b = n.best!;
          drops++;
          out = n.copyWith(notified: b.price);
          await Notifications.post(
            '💸 ${n.title} is ${money(b.price)}',
            '${b.store}${b.savings > 0 ? ' · ${b.savings}% off' : ''}'
                '${n.target > 0 ? ' · your price ${money(n.target)}' : ''}',
            id: 7400000 + (n.id.hashCode & 0xFFFF),
          );
        } else if (n.best != null &&
            n.notified > 0 &&
            n.best!.price > n.notified) {
          // Sale over: the next drop tells you again.
          out = n.copyWith(notified: 0);
        }
        await put(s, listId, out);
      }
    } finally {
      _busy.remove(listId);
    }
    return drops;
  }

  /// Build 300: your Steam wishlist stays in step (once a day, or on ↻).
  static Future<void> _resyncSteam(
    TaskStore s,
    int listId, {
    bool force = false,
  }) async {
    final id = s.pref('gaming.steamid') ?? '';
    if (id.isEmpty || s.pref(steamSyncKey(listId)) != '1') return;
    final last = DateTime.tryParse(s.pref('wishlist.steamAt.$listId') ?? '');
    if (!force && last != null && s.now.difference(last).inHours < 24) return;
    await importSteam(s, listId, id);
    await s.setPref('wishlist.steamAt.$listId', s.now.toIso8601String());
  }

  /// '1' once you connected your Steam wishlist.
  static String steamSyncKey(int listId) => 'wishlist.steamSync.$listId';

  /// Build 300: adds a game from a store link you pasted or shared.
  /// Null = not a game store link; the item that was already there if it
  /// was. [title] overrides the name guessed from the link.
  static Future<WishItem?> addLink(
    TaskStore s,
    int listId,
    String text, {
    String title = '',
  }) async {
    final l = parseStoreLink(text);
    if (l == null) return null;
    final have = items(s, listId);
    final same = have.where(
      (i) =>
          i.link == l.url ||
          (l.steamAppId.isNotEmpty && i.steamAppId == l.steamAppId) ||
          (l.title.isNotEmpty &&
              i.title.toLowerCase() ==
                  (title.isEmpty ? l.title : title).toLowerCase()),
    );
    if (same.isNotEmpty) {
      final i = same.first;
      if (i.link.isEmpty) {
        await put(s, listId, i.copyWith(link: l.url, platform: l.platform));
      }
      return i;
    }
    final item = WishItem(
      id: l.steamAppId.isNotEmpty
          ? 'steam-${l.steamAppId}'
          : 'w${s.now.microsecondsSinceEpoch}',
      title: title.isEmpty ? l.title : title,
      steamAppId: l.steamAppId,
      link: l.url,
      platform: l.platform,
    );
    await put(s, listId, item);
    return item;
  }

  /// Adds the games on your public Steam wishlist (new ones only).
  /// null = the wishlist couldn't be read (private profile or offline).
  static Future<int?> importSteam(
    TaskStore s,
    int listId,
    String steamId,
  ) async {
    final (st, j) = await http(
      'GET',
      Uri.parse('https://api.steampowered.com/IWishlistService/GetWishlist/v1/')
          .replace(queryParameters: {'steamid': steamId}),
    );
    if (st != 200) return null;
    final ids = parseSteamWishlist(j);
    final r = j is Map ? j['response'] : null;
    if (ids.isEmpty && (r is! Map || r['items'] == null)) return null;
    final have = {for (final i in items(s, listId)) i.steamAppId};
    final add = [
      for (final a in ids)
        if (!have.contains(a))
          WishItem(
            id: 'steam-$a',
            title: '',
            steamAppId: a,
            platform: 'steam',
            link: 'https://store.steampowered.com/app/$a/',
          ),
    ];
    if (add.isNotEmpty) {
      await save(s, listId, [...items(s, listId), ...add]);
    }
    return add.length;
  }
}
