import 'package:material_ui/material_ui.dart';

import '../../core/library.dart' show steamArt;
import '../../core/wishlist.dart';
import '../../data/task_store.dart';
import '../../data/wishlist_store.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import 'game_media.dart';
import 'gaming_look.dart';
import 'gaming_widgets.dart';
import 'panel_home.dart';
import 'wishlist_ui.dart';

/// The Gaming page's list (where the wishlist lives), or null.
int? gamingHome(TaskStore s) {
  for (final l in s.index.lists) {
    if (showsGaming(s, l.id) && panelHome(s, l.id) == l.id) return l.id;
  }
  return null;
}

String wishTitle(WishItem i) =>
    i.title.isNotEmpty ? i.title : 'Steam game ${i.steamAppId}';

String wishArt(WishItem i) =>
    i.steamAppId.isEmpty ? i.art : steamArt(i.steamAppId);

const _monthsShort = [
  '',
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const _monthsLong = [
  '',
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _days = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

String releaseText(Release r) => r.exact
    ? '${_monthsShort[r.day.month]} ${r.day.day}, ${r.day.year}'
    : r.label;

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Games coming out on [day] (exact dates only).
List<WishItem> releasesOn(Iterable<WishItem> items, DateTime day) => [
  for (final i in items)
    if (i.releaseInfo case final r? when r.exact && _day(r.day) == _day(day)) i,
];

Scaffold _gamingScaffold(
  BuildContext context, {
  required Key key,
  required int listId,
  required List<Widget> actions,
  required List<Widget> children,
}) {
  final store = StoreScope.of(context);
  final look = GamingLook.forList(store, listId, const SizedBox());
  return Scaffold(
    key: key,
    extendBodyBehindAppBar: true,
    backgroundColor: look.bg,
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      foregroundColor: Colors.white,
      title: const SizedBox.shrink(),
      actions: actions,
    ),
    body: GamingLook(
      retro: look.retro,
      hud: look.hud,
      pattern: look.pattern,
      child: Theme(
        data: look.theme(Theme.of(context)),
        child: GamingBackdrop(
          part: BackdropPart.screen,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              14,
              MediaQuery.paddingOf(context).top + kToolbarHeight - 8,
              14,
              28,
            ),
            children: children,
          ),
        ),
      ),
    ),
  );
}

Widget _pageTitle(String t) => Padding(
  padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
  child: Text(
    t,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(
      fontFamily: 'Manrope',
      fontWeight: FontWeight.w800,
      fontSize: 24,
      color: Colors.white,
    ),
  ),
);

Widget _section(String t) => Padding(
  padding: const EdgeInsets.fromLTRB(2, 14, 2, 6),
  child: Text(
    t,
    style: const TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.4,
      color: Color(0xFF8A92AD),
    ),
  ),
);

void openWishlistPage(BuildContext context, int listId) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => WishlistPage(listId: listId)));

void openReleaseCalendar(BuildContext context, int listId) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReleaseCalendarPage(listId: listId),
      ),
    );

enum _Filter { best, sale, lowest, target, under10, all }

/// Build 300: the whole wishlist.
class WishlistPage extends StatefulWidget {
  const WishlistPage({super.key, required this.listId});
  final int listId;

  @override
  State<WishlistPage> createState() => _WishlistPageState();
}

class _WishlistPageState extends State<WishlistPage> {
  String _q = '';
  _Filter _f = _Filter.best;

  bool _keep(WishItem i) => switch (_f) {
    _Filter.best || _Filter.all => true,
    _Filter.sale => i.onSale,
    _Filter.lowest => i.atLowest,
    _Filter.target => i.hitTarget,
    _Filter.under10 => (i.best?.price ?? 999) < 10,
  };

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final id = widget.listId;
    final all = WishlistStore.items(store, id);
    final q = _q.trim().toLowerCase();
    final shown = [
      for (final i in all)
        if ((q.isEmpty || wishTitle(i).toLowerCase().contains(q)) && _keep(i))
          i,
    ];
    final deals = [
      for (final i in shown)
        if (dealScore(i) > 0) i,
    ]..sort((a, b) => dealScore(b).compareTo(dealScore(a)));
    final waiting = [
      for (final i in shown)
        if (dealScore(i) == 0) i,
    ];
    final save = all.fold<double>(
      0,
      (t, i) => t + (i.onSale ? i.best!.retail - i.best!.price : 0),
    );
    final hits = [
      for (final i in all)
        if (i.hitTarget) i,
    ];
    Widget stat(String big, String small, Color c) => Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              child: Text(
                big,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                  color: c,
                ),
              ),
            ),
            Text(
              small,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Color(0xFFAAB3C5)),
            ),
          ],
        ),
      ),
    );
    const labels = {
      _Filter.best: 'Best deals',
      _Filter.sale: 'On sale',
      _Filter.lowest: 'Lowest ever',
      _Filter.target: 'Hit my price',
      _Filter.under10: 'Under \$10',
      _Filter.all: 'All',
    };
    return _gamingScaffold(
      context,
      key: const ValueKey('wishlist-page'),
      listId: id,
      actions: [
        IconButton(
          key: const ValueKey('wish-page-calendar'),
          tooltip: 'Release calendar',
          icon: const Icon(Icons.calendar_month_rounded),
          onPressed: () => openReleaseCalendar(context, id),
        ),
        IconButton(
          tooltip: 'Check prices now',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () async {
            await WishlistStore.refresh(store, id, force: true);
            if (mounted) setState(() {});
          },
        ),
        IconButton(
          key: const ValueKey('wish-page-add'),
          tooltip: 'Add',
          icon: const Icon(Icons.add_rounded),
          onPressed: () => addWish(context, id),
        ),
        IconButton(
          key: const ValueKey('wish-page-stores'),
          tooltip: 'Your stores',
          icon: const Icon(Icons.storefront_rounded),
          onPressed: () => showConnectStores(context, id),
        ),
      ],
      children: [
        _pageTitle('💸 Wishlist'),
        Row(
          children: [
            stat('${all.length}', 'games', Colors.white),
            stat(
              '${all.where((i) => i.onSale).length}',
              'on sale',
              const Color(0xFF7FF0B0),
            ),
            stat(
              '${all.where((i) => i.atLowest).length}',
              'lowest ever',
              const Color(0xFFFFD77A),
            ),
            stat('\$${save.round()}', "you'd save", Colors.white),
          ],
        ),
        if (hits.isNotEmpty)
          Container(
            key: const ValueKey('wish-hits'),
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(
                colors: [Color(0x26FF4FD8), Color(0x267C8CFF)],
              ),
              border: Border.all(color: const Color(0x55FF4FD8)),
            ),
            child: Text(
              '🎯 ${hits.length} hit your price: '
              '${hits.take(3).map((i) => '${wishTitle(i)} ${money(i.best!.price)}').join(' · ')}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        const SizedBox(height: 10),
        TextField(
          key: const ValueKey('wish-page-search'),
          onChanged: (v) => setState(() => _q = v),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded),
            hintText: 'Search ${all.length} games',
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.08),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(99),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final f in _Filter.values)
              ChoiceChip(
                key: ValueKey('wish-filter-${f.name}'),
                label: Text(labels[f]!),
                selected: _f == f,
                onSelected: (_) => setState(() => _f = f),
              ),
          ],
        ),
        if (all.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: Text(
              'Add a game with + (paste a store link or search), connect '
              'Steam, or share a game from any store app to Calm Tasks.',
            ),
          ),
        if (deals.isNotEmpty) ...[
          _section(_f == _Filter.best ? 'BEST DEALS' : 'ON SALE'),
          for (final i in deals)
            WishRow(item: i, onTap: () => showWish(context, id, i.id)),
        ],
        if (waiting.isNotEmpty) ...[
          _section('WAITING FOR A SALE · ${waiting.length}'),
          for (final i in waiting)
            WishRow(item: i, onTap: () => showWish(context, id, i.id)),
        ],
      ],
    );
  }
}

/// A small cover for a wishlist game.
class WishCover extends StatelessWidget {
  const WishCover({super.key, required this.item, this.width = 40});
  final WishItem item;
  final double width;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(width * 0.16),
    child: SizedBox(
      width: width,
      height: width * 1.42,
      child: CoverArt(
        title: wishTitle(item),
        art: wishArt(item),
        fallback: item.art,
        width: width,
      ),
    ),
  );
}

/// Build 300: a strip of days from [start] that scrolls sideways. About 3
/// days fit on a phone (or folded) with the next one peeking; a week fits
/// on a tablet (or unfolded), and either way it keeps going past it.
class ReleaseDays extends StatelessWidget {
  const ReleaseDays({
    super.key,
    required this.listId,
    required this.start,
    this.days = 60,
  });
  final int listId;
  final DateTime start;
  final int days;

  /// Unfolded / tablet: a week across.
  static bool wide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 600;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final items = WishlistStore.items(store, listId);
    final today = _day(store.now);
    final week = wide(context);
    return LayoutBuilder(
      builder: (context, box) {
        // 3.3 or 7.3 across, so the next day peeks in at the edge.
        final cell = box.maxWidth / (week ? 7.3 : 3.3);
        return SizedBox(
          height: week ? 112 : 128,
          child: ShaderMask(
            shaderCallback: (r) => const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              stops: [0, 0.9, 1],
              colors: [Colors.white, Colors.white, Colors.transparent],
            ).createShader(r),
            blendMode: BlendMode.dstIn,
            child: ListView.builder(
              key: ValueKey('release-days-${week ? 7 : 3}'),
              scrollDirection: Axis.horizontal,
              itemCount: days,
              itemExtent: cell,
              itemBuilder: (context, k) {
                final d = DateTime(start.year, start.month, start.day + k);
                final out = releasesOn(items, d);
                final isToday = d == today;
                return GestureDetector(
                  key: ValueKey('release-day-${d.year}-${d.month}-${d.day}'),
                  onTap: () => out.isEmpty
                      ? openReleaseCalendar(context, listId)
                      : _showDay(context, listId, d, out),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    padding: const EdgeInsets.fromLTRB(3, 5, 3, 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: isToday
                          ? const Color(0x14FF4FD8)
                          : out.isNotEmpty
                          ? const Color(0x174FD8FF)
                          : Colors.white.withValues(alpha: 0.04),
                      border: Border.all(
                        color: isToday
                            ? const Color(0xFFFF4FD8)
                            : out.isNotEmpty
                            ? const Color(0x554FD8FF)
                            : Colors.transparent,
                        width: isToday ? 2 : 1,
                      ),
                      boxShadow: out.isEmpty
                          ? null
                          : const [
                              BoxShadow(
                                color: Color(0x334FD8FF),
                                blurRadius: 10,
                              ),
                            ],
                    ),
                    child: Column(
                      children: [
                        Text(
                          isToday ? 'TODAY' : _days[d.weekday - 1],
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF8A92AD),
                          ),
                        ),
                        Text(
                          week || d.day != 1 && k != 0
                              ? '${d.day}'
                              : '${_monthsShort[d.month]} ${d.day}',
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (out.isNotEmpty)
                          Expanded(
                            child: Stack(
                              clipBehavior: Clip.none,
                              alignment: Alignment.center,
                              children: [
                                for (var j = 0; j < out.length && j < 2; j++)
                                  Transform.translate(
                                    offset: Offset(j * 10.0, j * 6.0),
                                    child: Transform.rotate(
                                      angle: j * 0.1,
                                      child: WishCover(
                                        item: out[j],
                                        width: week ? 30 : 36,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        if (out.isNotEmpty)
                          Text(
                            out.length == 1
                                ? wishTitle(out.first)
                                : '${out.length} games',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// Build 318: the day's games in the "Neon edge" sheet: darker than the
/// page, a glowing top edge and title in the look's main neon, pink
/// dates and a neon outline ＋ Calendar.
Future<void> _showDay(
  BuildContext context,
  int listId,
  DateTime d,
  List<WishItem> out,
) {
  final store = StoreScope.read(context);
  final look = GamingLook.forList(store, listId, const SizedBox());
  final glow = look.a;
  final bg = Color.lerp(look.bg, Colors.black, 0.28)!;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheet) => Theme(
      data: look.theme(Theme.of(context)),
      child: Container(
        key: const ValueKey('release-day-sheet'),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheet).height * 0.7,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: glow, width: 2)),
          boxShadow: [
            BoxShadow(
              color: glow.withValues(alpha: 0.35),
              blurRadius: 26,
              offset: const Offset(0, -6),
            ),
          ],
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: look.sub.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
                Text(
                  'Out ${_monthsLong[d.month]} ${d.day}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: glow,
                    shadows: [
                      Shadow(
                        color: glow.withValues(alpha: 0.6),
                        blurRadius: 12,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final i in out)
                        ReleaseRow(listId: listId, item: i, neon: look.c),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Build 328: a small ＋ that puts the release in your main calendar
/// (✓ once it's there).
class _CalAdd extends StatelessWidget {
  const _CalAdd({required this.listId, required this.item});
  final int listId;
  final WishItem item;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final fresh =
        WishlistStore.items(
          store,
          listId,
        ).where((x) => x.id == item.id).firstOrNull ??
        item;
    final r = fresh.releaseInfo;
    if (r == null) return const SizedBox.shrink();
    final inCal =
        fresh.calendarTask != null &&
        store.index.task(fresh.calendarTask!) != null;
    return IconButton(
      key: ValueKey('release-week-cal-${fresh.id}'),
      visualDensity: VisualDensity.compact,
      tooltip: inCal ? 'In your calendar' : 'Add to my calendar',
      icon: Icon(
        inCal ? Icons.event_available_rounded : Icons.add_circle_rounded,
        size: 22,
        color: inCal ? const Color(0xFF8FF0B8) : const Color(0xFF4FD8FF),
      ),
      onPressed: inCal
          ? null
          : () async {
              await WishlistStore.toCalendar(store, listId, fresh);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Added to your Calendar: ${releaseText(r)}'),
                  ),
                );
              }
            },
    );
  }
}

/// One upcoming game with ＋ Calendar.
class ReleaseRow extends StatelessWidget {
  const ReleaseRow({
    super.key,
    required this.listId,
    required this.item,
    this.neon,
  });
  final int listId;
  final WishItem item;

  /// Build 318: the neon outline ＋ Calendar (the day sheet).
  final Color? neon;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final fresh =
        WishlistStore.items(
          store,
          listId,
        ).where((x) => x.id == item.id).firstOrNull ??
        item;
    final r = fresh.releaseInfo;
    final inCal =
        fresh.calendarTask != null &&
        store.index.task(fresh.calendarTask!) != null;
    return InkWell(
      key: ValueKey('release-${fresh.id}'),
      onTap: () => showWish(context, listId, fresh.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            SizedBox(
              width: 46,
              child: r == null
                  ? const SizedBox.shrink()
                  : Column(
                      children: [
                        Text(
                          r.exact
                              ? _monthsShort[r.day.month].toUpperCase()
                              : r.label.split(' ').first.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFFF6FD8),
                          ),
                        ),
                        Text(
                          r.exact ? '${r.day.day}' : '${r.day.year % 100}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
            ),
            WishCover(item: fresh, width: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    wishTitle(fresh),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    [
                      platformNames[fresh.platform] ?? 'Wishlist',
                      if (r != null && !r.exact) 'rough date',
                    ].join(' · '),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFFAAB3C5),
                    ),
                  ),
                ],
              ),
            ),
            if (r != null)
              inCal
                  ? const Text(
                      '✓ In Calendar',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF8FF0B8),
                      ),
                    )
                  : TextButton(
                      key: ValueKey('release-cal-${fresh.id}'),
                      style: neon == null
                          ? null
                          : TextButton.styleFrom(
                              foregroundColor: neon,
                              side: BorderSide(color: neon!, width: 1.5),
                              shape: const StadiumBorder(),
                              textStyle: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                      onPressed: () async {
                        await WishlistStore.toCalendar(store, listId, fresh);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Added to your Calendar: ${releaseText(r)}',
                              ),
                            ),
                          );
                        }
                      },
                      child: const Text('＋ Calendar'),
                    ),
          ],
        ),
      ),
    );
  }
}

/// Build 300: when your wishlist games come out (month or list).
class ReleaseCalendarPage extends StatefulWidget {
  const ReleaseCalendarPage({super.key, required this.listId});
  final int listId;

  @override
  State<ReleaseCalendarPage> createState() => _ReleaseCalendarPageState();
}

class _ReleaseCalendarPageState extends State<ReleaseCalendarPage> {
  bool _list = false;
  DateTime? _month;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final id = widget.listId;
    final now = _day(store.now);
    final month = _month ?? DateTime(now.year, now.month);
    final items = WishlistStore.items(store, id);
    final dated = [
      for (final i in items)
        if (i.releaseInfo case final r?
            when !r.isOut(now) || _day(r.day) == now)
          (i, r),
    ]..sort((a, b) => a.$2.day.compareTo(b.$2.day));
    final unknown = [
      for (final i in items)
        if (i.releaseInfo == null && i.release.isNotEmpty) i,
    ];
    final thisMonth = [
      for (final x in dated)
        if (x.$2.exact &&
            x.$2.day.year == month.year &&
            x.$2.day.month == month.month)
          x.$1,
    ];
    final later = [
      for (final x in dated)
        if (!x.$2.exact) x.$1,
    ];
    final soon = [
      for (final x in dated)
        if (x.$2.exact) x.$1,
    ];
    // Build 328 (pick B): one row per week; each release day is a card
    // with up to 3 games and ＋ to put one in your calendar; more days
    // scroll sideways, more games scroll inside the card.
    Widget grid() {
      final days = DateTime(month.year, month.month + 1, 0).day;
      final weeks = <List<DateTime>>[];
      for (var d = 1; d <= days; d++) {
        final day = DateTime(month.year, month.month, d);
        if (weeks.isEmpty || day.weekday == DateTime.sunday) weeks.add([]);
        weeks.last.add(day);
      }
      const pink = Color(0xFFFF4FD8);
      const sub = Color(0xFF8C95B3);
      Widget dayCard(DateTime day, List<WishItem> out) => Container(
        key: ValueKey('release-day-${day.day}'),
        width: 190,
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '${'MTWTFSS'[day.weekday - 1]} ${day.day}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                Text(
                  out.length == 1 ? '1 game' : '${out.length} games',
                  style: const TextStyle(fontSize: 11, color: sub),
                ),
              ],
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 3 * 48.0,
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  for (final i in out)
                    SizedBox(
                      height: 48,
                      child: Row(
                        children: [
                          GestureDetector(
                            onTap: () => showWish(context, id, i.id),
                            child: WishCover(item: i, width: 30),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => showWish(context, id, i.id),
                              child: Text(
                                wishTitle(i),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          _CalAdd(listId: id, item: i),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
      return Column(
        key: const ValueKey('release-month'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final w in weeks) ...[
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 6),
              child: Row(
                children: [
                  Text(
                    w.length == 1
                        ? '${_monthsShort[month.month]} ${w.first.day}'
                        : '${_monthsShort[month.month]} '
                              '${w.first.day} – ${w.last.day}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  for (final d in w)
                    Builder(
                      builder: (context) {
                        final has = releasesOn(items, d).isNotEmpty;
                        return Container(
                          width: 22,
                          height: 22,
                          margin: const EdgeInsets.only(left: 3),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: has
                                ? pink
                                : Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(7),
                            border: d == now
                                ? Border.all(color: const Color(0xFF4FD8FF))
                                : null,
                          ),
                          child: Text(
                            '${d.day}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: has ? Colors.white : sub,
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
            Builder(
              builder: (context) {
                final cards = [
                  for (final d in w)
                    if (releasesOn(items, d) case final out when out.isNotEmpty)
                      dayCard(d, out),
                ];
                if (cards.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.only(left: 2, bottom: 4),
                    child: Text(
                      'No releases',
                      style: TextStyle(fontSize: 12.5, color: sub),
                    ),
                  );
                }
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: cards,
                  ),
                );
              },
            ),
          ],
        ],
      );
    }

    return _gamingScaffold(
      context,
      key: const ValueKey('release-calendar'),
      listId: id,
      actions: const [],
      children: [
        _pageTitle('📅 Coming soon'),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Month')),
            ButtonSegment(value: true, label: Text('List')),
          ],
          selected: {_list},
          onSelectionChanged: (s) => setState(() => _list = s.first),
        ),
        const SizedBox(height: 8),
        if (!_list) ...[
          Row(
            children: [
              IconButton(
                key: const ValueKey('release-prev'),
                onPressed: () => setState(
                  () => _month = DateTime(month.year, month.month - 1),
                ),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  '${_monthsLong[month.month]} ${month.year}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                key: const ValueKey('release-next'),
                onPressed: () => setState(
                  () => _month = DateTime(month.year, month.month + 1),
                ),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          grid(),
          _section('THIS MONTH · ${thisMonth.length}'),
          for (final i in thisMonth) ReleaseRow(listId: id, item: i),
        ] else ...[
          _section('COMING UP · ${soon.length}'),
          for (final i in soon) ReleaseRow(listId: id, item: i),
        ],
        if (later.isNotEmpty) ...[
          _section('LATER'),
          for (final i in later) ReleaseRow(listId: id, item: i),
        ],
        if (unknown.isNotEmpty) ...[
          _section('NO DATE YET'),
          for (final i in unknown)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: WishCover(item: i, width: 30),
              title: Text(wishTitle(i)),
              subtitle: Text(i.release),
              onTap: () => showWish(context, id, i.id),
            ),
        ],
        if (dated.isEmpty && unknown.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'Games on your wishlist that are still to come show up here. '
              'Steam games get their dates by themselves; for others open '
              'the game and set its date.',
            ),
          ),
      ],
    );
  }
}

/// Connects Steam (synced daily) once you give your profile.
Future<void> connectSteam(BuildContext context, int listId) async {
  final store = StoreScope.read(context);
  final had = store.pref('gaming.steamid') ?? '';
  final raw = await askGaming(
    context,
    'Your Steam profile',
    hint: 'steamcommunity.com/profiles/7656119… or the number',
    initial: had,
  );
  if (raw == null || !context.mounted) return;
  final id = steamId64(raw);
  final messenger = ScaffoldMessenger.of(context);
  if (id == null) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Use the link with /profiles/ and a long number '
          '(Steam › Profile › Copy page URL).',
        ),
      ),
    );
    return;
  }
  await store.setPref('gaming.steamid', id);
  final n = await WishlistStore.importSteam(store, listId, id);
  if (n != null) {
    await store.setPref(WishlistStore.steamSyncKey(listId), '1');
    await store.setPref(
      'wishlist.steamAt.$listId',
      store.now.toIso8601String(),
    );
  }
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        n == null
            ? 'Couldn\'t read it. In Steam, set Game details to Public.'
            : n == 0
            ? 'Connected. Your wishlist is already here'
            : 'Connected: added $n from Steam',
      ),
    ),
  );
  await WishlistStore.refresh(store, listId, force: true);
}

/// Build 300: every store in one wishlist.
Future<void> showConnectStores(BuildContext context, int listId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) {
        final store = StoreScope.of(sheet);
        final items = WishlistStore.items(store, listId);
        final steamOn = store.pref(WishlistStore.steamSyncKey(listId)) == '1';
        int count(String p) => items.where((i) => i.platform == p).length;
        Widget tile(
          String p,
          String sub, {
          Widget? trailing,
          VoidCallback? onTap,
        }) => ListTile(
          key: ValueKey('store-$p'),
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(child: Text(platformNames[p]![0])),
          title: Text(platformNames[p]!),
          subtitle: Text(sub),
          trailing: trailing,
          onTap: onTap,
        );
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              const Text(
                'Your stores',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
              ),
              const Text('Everything you want, in one wishlist'),
              const SizedBox(height: 6),
              tile(
                'steam',
                steamOn ? 'Syncs your wishlist every day' : 'Tap to connect',
                trailing: steamOn
                    ? Text(
                        '✓ Connected · ${count('steam')}',
                        style: const TextStyle(
                          color: Color(0xFF2EBD85),
                          fontWeight: FontWeight.w800,
                        ),
                      )
                    : null,
                onTap: () {
                  Navigator.pop(sheet);
                  connectSteam(context, listId);
                },
              ),
              for (final p in platformWishlists.keys)
                tile(
                  p,
                  '${switch (p) {
                        'xbox' => 'Price when it\'s also on PC · ',
                        'playstation' || 'nintendo' => 'Dates and links · ',
                        _ => '',
                      }}Share or paste games from your $p wishlist'
                      .replaceFirst(' $p ', ' ${platformNames[p]} '),
                  trailing: Text(
                    '${count(p) > 0 ? '${count(p)} · ' : ''}Open ›',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  onTap: () => Links.open(Uri.parse(platformWishlists[p]!)),
                ),
              const SizedBox(height: 6),
              const Text(
                'Steam is the only store that lets apps read your wishlist. '
                'For the others, open your wishlist there and share each '
                'game to Calm Tasks (or copy its link and paste it with +).',
                style: TextStyle(fontSize: 12.5),
              ),
            ],
          ),
        );
      },
    );
