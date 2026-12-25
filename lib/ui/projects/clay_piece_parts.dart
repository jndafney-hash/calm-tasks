import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/clay.dart';
import '../../core/supplies.dart';
import '../../data/hint_store.dart';
import '../../data/shopping_list.dart';
import '../../platform/file_vault.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import 'clay_board.dart';
import 'clay_drawing.dart';
import 'clay_library.dart';
import 'clay_plan_ui.dart';
import 'clay_ui.dart';

/// Build 355 (render r-clay-full-flow): what a piece page knows beyond
/// its stage. Photos of each step (the newest is the piece's picture,
/// else an inspo picture), piece types with starter steps, parts with
/// the exact shade off the package and a mix from clay you have, and
/// the tools it needs.

/// Gets a photo for a piece: the camera or the phone's pictures (and the
/// clipboard for inspo). Kept in the app's own clay_photos folder.
/// Tests swap [pick].
class ClayPhotos {
  static Future<String?> Function(BuildContext context, {bool paste}) pick =
      _pick;

  static Future<String?> _pick(
    BuildContext context, {
    bool paste = false,
  }) async {
    final how = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('clay-photo-camera'),
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(s, 'camera'),
            ),
            ListTile(
              key: const ValueKey('clay-photo-gallery'),
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose a photo'),
              onTap: () => Navigator.pop(s, 'gallery'),
            ),
            if (paste)
              ListTile(
                key: const ValueKey('clay-photo-paste'),
                leading: const Icon(Icons.content_paste_rounded),
                title: const Text('Paste a copied picture'),
                onTap: () => Navigator.pop(s, 'paste'),
              ),
          ],
        ),
      ),
    );
    final vault = FileVault();
    switch (how) {
      case 'camera':
        final p = await HintStore.takePhoto();
        return p == null ? null : vault.keepClayPhoto(p);
      case 'gallery':
        return vault.pickClayPhoto();
      case 'paste':
        final p = await vault.pastedImage();
        return p == null ? null : vault.keepClayPhoto(p);
    }
    return null;
  }
}

/// A photo from the phone, small (decoded at its shown size, so a long
/// board doesn't hold full-size camera shots). [fallback] if it's gone.
class ClayPhoto extends StatelessWidget {
  const ClayPhoto({
    super.key,
    required this.path,
    required this.size,
    required this.fallback,
    this.radius = 4,
  });
  final String path;
  final double size;
  final Widget fallback;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: Image.file(
          File(path),
          fit: BoxFit.cover,
          cacheWidth: px,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }
}

/// The piece's picture: its newest step photo, else an inspo picture,
/// else its emoji on its stage color.
class ClayPieceImage extends StatelessWidget {
  const ClayPieceImage({
    super.key,
    required this.piece,
    this.size = 40,
    this.radius = 4,
  });
  final ClayPiece piece;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Color(stageColorOf(piece)).withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Text(piece.emoji, style: TextStyle(fontSize: size * 0.5)),
    );
    final path = piece.picture;
    if (path == null) return fallback;
    return ClayPhoto(
      key: ValueKey('clay-pic-${piece.id}'),
      path: path,
      size: size,
      radius: radius,
      fallback: fallback,
    );
  }
}

/// What kind of piece? Null if dismissed.
Future<PieceKind?> pickPieceKind(
  BuildContext context, {
  PieceKind? current,
}) => showModalBottomSheet<PieceKind>(
  context: context,
  showDragHandle: true,
  builder: (s) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('What kind of piece?', style: Theme.of(s).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'It fills in starter steps, parts and tools. Change any of '
            'them after.',
            style: Theme.of(s).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2.3,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final k in PieceKind.values)
                Material(
                  color: k == current
                      ? clayMat.withValues(alpha: 0.14)
                      : clayPaper,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(
                      color: k == current ? clayMat : const Color(0x33000000),
                      width: k == current ? 2 : 1,
                    ),
                  ),
                  child: InkWell(
                    key: ValueKey('clay-kind-${k.name}'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => Navigator.pop(s, k),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          Text(
                            pieceKindEmoji(k),
                            style: const TextStyle(fontSize: 22),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  pieceKindLabel(k),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                    color: clayInk,
                                  ),
                                ),
                                Text(
                                  pieceKindHint(k),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: clayMono(size: 9.5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  ),
);

/// Picks a clay color: brand tabs (yours first), then each line's colors
/// by their names on the package. Its stash key, or null.
Future<String?> pickClayColor(BuildContext context, ClayData d) {
  final brands = clayBrands(d);
  var brand = brands.first;
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (s) => StatefulBuilder(
      builder: (s, set) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(s).size.height * 0.72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Which color?',
                  style: Theme.of(s).textTheme.titleMedium,
                ),
              ),
              SizedBox(
                height: 46,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  children: [
                    for (final b in brands)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          key: ValueKey('clay-pick-brand-$b'),
                          label: Text(b == d.primary ? '★ $b' : b),
                          selected: b == brand,
                          onSelected: (_) => set(() => brand = b),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  children: [
                    for (final line in clayLines(d, brand)) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 4),
                        child: Text(
                          line,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      Wrap(
                        spacing: 4,
                        runSpacing: 8,
                        children: [
                          for (final c in lineColors(d, brand, line))
                            InkWell(
                              key: ValueKey('clay-pick-${c.name}'),
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => Navigator.pop(s, c.key),
                              child: SizedBox(
                                width: 64,
                                child: Column(
                                  children: [
                                    ClayBall(
                                      color: Color(c.color),
                                      finish: c.finish,
                                      size: 32,
                                      count: c.count,
                                      faded: c.count <= 0,
                                    ),
                                    Text(
                                      c.name,
                                      maxLines: 2,
                                      textAlign: TextAlign.center,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 9.5),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The inspo tab: a model sheet with a slot per angle for this kind of
/// piece. Tap a slot for a picture (camera, photos, or one you copied
/// from a web search); "Look up pictures" searches the web in the
/// phone's browser for who it's based on.
class ClayInspoTab extends StatelessWidget {
  const ClayInspoTab({super.key, required this.listId, required this.piece});
  final int listId;
  final ClayPiece piece;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = piece;
    final angles = [
      ...inspoAngles(p.kind),
      for (final a in p.inspo.keys)
        if (!inspoAngles(p.kind).contains(a)) a,
    ];
    Future<void> set(String angle, String? path) => saveClay(
      store,
      listId,
      updatePiece(clayOf(store, listId), p.id, (x) {
        final m = {...x.inspo};
        if (path == null) {
          m.remove(angle);
        } else {
          m[angle] = path;
        }
        return x.copyWith(
          inspo: m,
          log: path == null
              ? null
              : [
                  ...x.log,
                  ClayLogEntry(store.now, 'Inspo picture: $angle', photo: path),
                ],
        );
      }),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                p.basedOn.isEmpty ? 'Model sheet' : 'Based on ${p.basedOn}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ),
            TextButton(
              key: const ValueKey('clay-inspo-based'),
              onPressed: () async {
                final n = await clayAsk(
                  context,
                  'Who or what is it based on?',
                  hint: 'Bob the tomato',
                );
                if (n == null) return;
                await saveClay(
                  store,
                  listId,
                  updatePiece(
                    clayOf(store, listId),
                    p.id,
                    (x) => x.copyWith(basedOn: n),
                  ),
                );
              },
              child: Text(p.basedOn.isEmpty ? '+ Based on' : 'Change'),
            ),
          ],
        ),
        Text(
          '// ${pieceKindLabel(p.kind).toLowerCase()} · '
          '${p.inspo.length} of ${angles.length} angles',
          style: clayMono(),
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 0.82,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final a in angles)
              InkWell(
                key: ValueKey('clay-inspo-$a'),
                borderRadius: BorderRadius.circular(4),
                onTap: () async {
                  final path = await ClayPhotos.pick(context, paste: true);
                  if (path != null) await set(a, path);
                },
                onLongPress: p.inspo[a] == null ? null : () => set(a, null),
                child: Column(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (_, c) {
                          final empty = Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: const Color(0x55000000),
                              ),
                              color: Colors.white,
                            ),
                            child: const Icon(
                              Icons.add_a_photo_outlined,
                              color: claySub,
                              size: 20,
                            ),
                          );
                          final path = p.inspo[a];
                          return path == null
                              ? SizedBox.expand(child: empty)
                              : ClayPhoto(
                                  path: path,
                                  size: c.maxWidth,
                                  fallback: empty,
                                );
                        },
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      a,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                      ),
                    ),
                    Text(inspoHint(a), style: clayMono(size: 8.5)),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('clay-inspo-search'),
              onPressed: () {
                final q = p.basedOn.isEmpty ? p.name : p.basedOn;
                Links.open(
                  Uri.https('www.google.com', '/search', {
                    'q': '$q character',
                    'tbm': 'isch',
                  }),
                );
              },
              icon: const Icon(Icons.image_search_rounded, size: 18),
              label: const Text('Look up pictures'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Copy a picture in your browser, then tap a slot › Paste. Long-'
          'press a slot to clear it.',
          style: clayMono(size: 9.5),
        ),
        const SizedBox(height: 8),
        ClayFindPictures(listId: listId, piece: p, angles: angles),
      ],
    );
  }
}

/// The parts tab: each part with its shape, size and exact color, a mix
/// from clay you have when you don't have that color, then the tools.
class ClayPartsTab extends StatelessWidget {
  const ClayPartsTab({
    super.key,
    required this.listId,
    required this.piece,
    this.autoPlan = false,
  });
  final int listId;
  final ClayPiece piece;
  final bool autoPlan;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final d = clayOf(store, listId);
    final p = piece;
    Future<void> update(ClayPiece Function(ClayPiece) f) =>
        saveClay(store, listId, updatePiece(clayOf(store, listId), p.id, f));
    void snack(String t) =>
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(t)));
    final missing = missingTools(d, p);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClayPlanCard(listId: listId, piece: p, autoPlan: autoPlan),
        _sec('PARTS · ${p.parts.length}', top: 4),
        if (p.parts.isEmpty)
          Text('What it is made of, like "Eyes ×2".', style: clayMono()),
        for (final (i, x) in p.parts.indexed) ...[
          _PartRow(
            key: ValueKey('clay-part-$i'),
            part: x,
            data: d,
            onTap: () async {
              final k = await pickClayColor(context, d);
              if (k == null) return;
              await update(
                (y) => y.copyWith(
                  parts: [
                    for (final (j, z) in y.parts.indexed)
                      j == i ? z.copyWith(color: k, mix: '') : z,
                  ],
                  colors: y.colors.contains(k) ? null : [...y.colors, k],
                ),
              );
            },
            onLongPress: () => update(
              (y) => y.copyWith(
                parts: [
                  for (final (j, z) in y.parts.indexed)
                    if (j != i) z,
                ],
              ),
            ),
          ),
          if (_needsMix(d, x))
            _MixCard(
              key: ValueKey('clay-mix-$i'),
              index: i,
              part: x,
              data: d,
              onUse: (m) async {
                final text = m.describe(d);
                await update(
                  (y) => y.copyWith(
                    parts: [
                      for (final (j, z) in y.parts.indexed)
                        j == i ? z.copyWith(mix: text) : z,
                    ],
                    log: [
                      ...y.log,
                      ClayLogEntry(
                        store.now,
                        'Mix for ${x.name}: $text (${m.match}% match)',
                      ),
                    ],
                  ),
                );
              },
              onBuy: (c) async {
                await addClayToShopping(store, listId, c);
                await update(
                  (y) => y.copyWith(
                    log: [
                      ...y.log,
                      ClayLogEntry(store.now, 'To buy: ${storeName(c)}'),
                    ],
                  ),
                );
                snack('${storeName(c)} added to Shopping');
              },
            ),
        ],
        TextButton(
          key: const ValueKey('clay-part-add'),
          onPressed: () async {
            final n = await clayAsk(context, 'New part', hint: 'Leaves ×5');
            if (n == null) return;
            final m = RegExp(r'^(.*?)\s*[x×]\s*(\d{1,2})$').firstMatch(n);
            final part = m == null
                ? ClayPart(n)
                : ClayPart(m[1]!, count: int.parse(m[2]!));
            await update((y) => y.copyWith(parts: [...y.parts, part]));
          },
          child: const Text('+ Part'),
        ),
        ClayTechniques(listId: listId, piece: p),
        _sec('🛠 TOOLS FOR THIS PIECE'),
        if (p.tools.isEmpty) Text('None listed yet.', style: clayMono()),
        for (final (i, t) in p.tools.indexed)
          _ToolRow(
            key: ValueKey('clay-tool-$i'),
            tool: t,
            have: hasTool(d, t.name),
            onTap: () async {
              final cur = clayOf(store, listId);
              final have = hasTool(cur, t.name);
              await saveClay(
                store,
                listId,
                cur.copyWith(
                  tools: have
                      ? {
                          for (final x in cur.tools)
                            if (x.toLowerCase() != t.name.toLowerCase()) x,
                        }
                      : {...cur.tools, t.name},
                ),
              );
            },
            onLongPress: () => update(
              (y) => y.copyWith(
                tools: [
                  for (final (j, z) in y.tools.indexed)
                    if (j != i) z,
                ],
              ),
            ),
          ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            TextButton(
              key: const ValueKey('clay-tool-add'),
              onPressed: () async {
                final n = await clayAsk(
                  context,
                  'New tool',
                  hint: 'Dotting tool',
                );
                if (n == null) return;
                await update(
                  (y) => y.copyWith(tools: [...y.tools, ClayTool(n)]),
                );
              },
              child: const Text('+ Tool'),
            ),
            if (missing.isNotEmpty)
              FilledButton.tonal(
                key: const ValueKey('clay-tools-shop'),
                onPressed: () async {
                  final shop = ShoppingList.of(store);
                  for (final t in missing) {
                    await shop.add(
                      t.name,
                      ref: supplyRef(listId, SupplyRole.tools),
                      asIs: true,
                    );
                  }
                  snack(
                    '${missing.length} '
                    '${missing.length == 1 ? 'tool' : 'tools'} added to '
                    'Shopping',
                  );
                },
                child: Text('Add ${missing.length} missing to Shopping'),
              ),
          ],
        ),
        Text(
          'Tap a tool when you have it: it is remembered for every piece.',
          style: clayMono(size: 9.5),
        ),
      ],
    );
  }
}

bool _needsMix(ClayData d, ClayPart x) =>
    x.color.isNotEmpty && (clayColor(d, x.color)?.count ?? 0) <= 0;

Widget _sec(String t, {double top = 12}) => Padding(
  padding: EdgeInsets.only(top: top, bottom: 5),
  child: Text(
    '// $t',
    style: clayMono().copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.8),
  ),
);

Widget _pill(String t, Color bg, Color fg) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
  child: Text(
    t,
    style: clayMono(size: 9, color: fg).copyWith(fontWeight: FontWeight.w700),
  ),
);

class _PartRow extends StatelessWidget {
  const _PartRow({
    super.key,
    required this.part,
    required this.data,
    required this.onTap,
    required this.onLongPress,
  });
  final ClayPart part;
  final ClayData data;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final x = part;
    final c = x.color.isEmpty ? null : clayColor(data, x.color);
    final (label, bg, fg) = c == null
        ? ('pick color', const Color(0xFFEFEADC), clayMat)
        : c.count > 0
        ? c.status == ColorStatus.low
              ? ('low', const Color(0xFFFFE2B0), const Color(0xFF7A4A00))
              : ('have', const Color(0xFFD7F0E4), clayMat)
        : x.mix.isNotEmpty
        ? ('mixing', const Color(0xFFE3E0FF), const Color(0xFF3A2F9A))
        : ('mix or buy', const Color(0xFFFFD9D9), const Color(0xFF9A1F1F));
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            // Build 359: what to roll, drawn as clay, with its color.
            SizedBox(
              width: 48,
              height: 44,
              child: Stack(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3EFE6),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: ClayDrawing(
                      key: ValueKey('clay-part-drawing-${x.name}'),
                      shapes: partShapes(data, x),
                      size: 44,
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: c == null
                        ? Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                              border: Border.all(color: claySub),
                            ),
                          )
                        : ClayBall(
                            color: Color(c.color),
                            finish: c.finish,
                            size: 14,
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    x.count > 1 ? '${x.name} ×${x.count}' : x.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: clayInk,
                    ),
                  ),
                  if (x.shape.isNotEmpty || x.size.isNotEmpty)
                    Text(
                      [x.shape, x.size].where((s) => s.isNotEmpty).join(' · '),
                      style: clayMono(size: 9.5),
                    ),
                  if (c != null)
                    Text(
                      storeName(c),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: clayInk,
                      ),
                    ),
                  if (x.mix.isNotEmpty)
                    Text('mix: ${x.mix}', style: clayMono(size: 9.5)),
                ],
              ),
            ),
            _pill(label, bg, fg),
          ],
        ),
      ),
    );
  }
}

/// You don't have the part's color: the closest mix of clay you have,
/// and buying the exact shade.
class _MixCard extends StatelessWidget {
  const _MixCard({
    super.key,
    required this.index,
    required this.part,
    required this.data,
    required this.onUse,
    required this.onBuy,
  });
  final int index;
  final ClayPart part;
  final ClayData data;
  final ValueChanged<ClayMix> onUse;
  final ValueChanged<ClayStock> onBuy;

  @override
  Widget build(BuildContext context) {
    final c = clayColor(data, part.color)!;
    final m = suggestMix(data, c.color, except: c.key);
    return Container(
      margin: const EdgeInsets.only(left: 38, bottom: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0x22000000)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            m == null
                ? 'No close mix from the clay you have'
                : 'Mix it from clay you have',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
          ),
          if (m != null) ...[
            const SizedBox(height: 6),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final (k, n) in m.parts)
                  if (clayColor(data, k) case final s?)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClayBall(
                          color: Color(s.color),
                          finish: s.finish,
                          size: 22,
                        ),
                        Text(' ×$n', style: clayMono(size: 10)),
                      ],
                    ),
                Text('=', style: clayMono(size: 12)),
                ClayBall(color: Color(m.color), size: 22),
                Text('vs', style: clayMono(size: 10)),
                ClayBall(color: Color(c.color), finish: c.finish, size: 22),
                Text(
                  '${m.match}% match',
                  key: ValueKey('clay-mix-match-$index'),
                  style: clayMono(
                    size: 11,
                    color: clayMat,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(m.describe(data), style: clayMono(size: 10)),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (m != null && part.mix.isEmpty)
                FilledButton(
                  key: ValueKey('clay-mix-use-$index'),
                  onPressed: () => onUse(m),
                  child: const Text('Use the mix'),
                ),
              OutlinedButton(
                key: ValueKey('clay-mix-buy-$index'),
                onPressed: () => onBuy(c),
                child: Text('🛒 Buy exact · ${c.name}'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ToolRow extends StatelessWidget {
  const _ToolRow({
    super.key,
    required this.tool,
    required this.have,
    required this.onTap,
    required this.onLongPress,
  });
  final ClayTool tool;
  final bool have;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final (label, bg, fg) = have
        ? ('have', const Color(0xFFD7F0E4), clayMat)
        : tool.nice
        ? ('nice to have', const Color(0xFFEFEADC), claySub)
        : ('needed', const Color(0xFFFFD9D9), const Color(0xFF9A1F1F));
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(
              have ? Icons.check_circle_rounded : Icons.circle_outlined,
              size: 20,
              color: have ? clayMat : claySub,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tool.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: clayInk,
                    ),
                  ),
                  if (tool.use.isNotEmpty)
                    Text(tool.use, style: clayMono(size: 9.5)),
                ],
              ),
            ),
            _pill(label, bg, fg),
          ],
        ),
      ),
    );
  }
}
