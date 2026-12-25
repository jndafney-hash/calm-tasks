import 'dart:io';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'glow_icons.dart';

import 'gaming_look.dart';

import '../../core/gaming.dart';
import '../../core/page_theme.dart';
import '../../data/task_store.dart';
import 'page_theme_ui.dart';
import 'panel_home.dart';

/// Gaming pages: any page wearing the Arcade theme (a project or hobby
/// named "Gaming", "Games"…, or picked by hand).
bool showsGaming(TaskStore store, int listId) =>
    pageThemeOf(store, listId)?.motif == PageMotif.pixels;

/// Built once per saved value (a big library shouldn't be rebuilt on
/// every redraw).
GamingData gamingOf(TaskStore store, int listId) {
  final j = panelJson(store, 'gaming', listId);
  if (j == null) return const GamingData();
  return _gamingMemo[j] ??= GamingData.fromJson(j);
}

final _gamingMemo = Expando<GamingData>('gaming');

Future<void> saveGaming(TaskStore store, int listId, GamingData d) =>
    store.setPref('gaming.$listId', jsonEncode(d.toJson()));

/// Emulation (default) or Modern.
bool modernMode(TaskStore store, int listId) =>
    store.pref('gaming.mode.$listId') == 'modern';

Future<void> setModernMode(TaskStore store, int listId, bool on) =>
    store.setPref('gaming.mode.$listId', on ? 'modern' : 'emu');

String newGamingId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);

const gamingPurple = Color(0xFF6C5CE7);

/// One see-through card with a "▌ Title" row and an action on the right.
class GamingCard extends StatelessWidget {
  const GamingCard({
    super.key,
    required this.id,
    required this.title,
    required this.child,
    this.trailing,
    this.highlight = false,
  });
  final String id;
  final String title;
  final Widget child;
  final Widget? trailing;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final look = GamingLook.of(context);
    if (look != null) return _looked(look);
    return _plain(context);
  }

  Widget _looked(GamingLook look) {
    // Build 286: one bubbly card for both looks; the look sets the tint,
    // the heading font and how round the corners are.
    final accent = highlight ? look.c : look.accent(id.hashCode.abs());
    // Build 290: a Glow line icon per card (no emoji).
    final head = Row(
      children: [
        GlowIcon(
          glyphForCard(id),
          size: look.retro ? 18 : 20,
          color: accent,
          accent: look.c,
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(plainTitle(title), style: look.title())),
        ?trailing,
      ],
    );
    return AnimatedContainer(
      key: ValueKey('gaming-card-$id'),
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOut,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(look.radius),
        border: Border.all(
          color: accent.withValues(alpha: highlight ? 0.8 : 0.33),
          width: 1.5,
        ),
        boxShadow: highlight
            ? [BoxShadow(color: accent.withValues(alpha: 0.3), blurRadius: 14)]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [head, const SizedBox(height: 8), child],
      ),
    );
  }

  Widget _plain(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: ValueKey('gaming-card-$id'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 12),
      decoration: BoxDecoration(
        color: highlight
            ? Color.alphaBlend(
                const Color(0xFF2FAE64).withValues(alpha: 0.07),
                scheme.surfaceContainerLowest,
              )
            : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: highlight
            ? Border.all(color: const Color(0xFF2FAE64), width: 1.5)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 15,
                decoration: BoxDecoration(
                  color: gamingPurple,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }
}

Widget gamingAdd(String id, String label, VoidCallback onTap) => TextButton(
  key: ValueKey('gaming-add-$id'),
  onPressed: onTap,
  child: Text('+ $label'),
);

Future<String?> askGaming(
  BuildContext context,
  String title, {
  String hint = '',
  String initial = '',
  bool multiline = false,
  TextInputType? keyboard,
}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(
        key: const ValueKey('gaming-ask'),
        controller: c,
        autofocus: true,
        keyboardType: keyboard,
        minLines: 1,
        maxLines: multiline ? 5 : 1,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: multiline ? null : (v) => Navigator.pop(d, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('gaming-ask-ok'),
          onPressed: () => Navigator.pop(d, c.text),
          child: const Text('Save'),
        ),
      ],
    ),
  ).then((v) => v?.trim());
}

/// A sheet of choices; returns the index picked.
Future<int?> chooseGaming(
  BuildContext context,
  String title,
  List<String> opts,
) => showModalBottomSheet<int>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (s) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(s).height * 0.7),
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
            child: Text(title, style: Theme.of(s).textTheme.titleMedium),
          ),
          for (final (i, o) in opts.indexed)
            ListTile(
              key: ValueKey('gaming-choice-$i'),
              title: Text(o),
              onTap: () => Navigator.pop(s, i),
            ),
        ],
      ),
    ),
  ),
);

/// A small drawing of the device: a handheld, a PC tower, a console…
class DeviceIcon extends StatelessWidget {
  const DeviceIcon(this.device, {super.key, this.size = 44});
  final Device device;
  final double size;

  @override
  Widget build(BuildContext context) {
    // Build 284: the device page's photo (found or picked) shows here too.
    if (device.photo.isNotEmpty && File(device.photo).existsSync()) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      return SizedBox(
        width: size * 1.6,
        height: size,
        child: Image.file(
          File(device.photo),
          key: ValueKey('device-icon-photo-${device.id}'),
          fit: BoxFit.contain,
          cacheWidth: (size * 1.6 * dpr).round(),
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      );
    }
    final body = Color(device.vibeColor != 0 ? device.vibeColor : 0xFF2B2B2E)
        .withValues(alpha: 1);
    final screen = Color(artColors(device.name).$2);
    final s = size;
    Widget box(double w, double h, double r, Color c, {Widget? child}) =>
        Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(r),
          ),
          alignment: Alignment.center,
          child: child,
        );
    final shape = switch (device.shape) {
      DeviceShape.wide => box(
        s * 0.95,
        s * 0.42,
        s * 0.16,
        body,
        child: box(s * 0.42, s * 0.28, 3, screen),
      ),
      DeviceShape.vertical => box(
        s * 0.62,
        s * 0.82,
        s * 0.1,
        body,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            SizedBox(height: s * 0.08),
            box(s * 0.48, s * 0.36, 3, screen),
          ],
        ),
      ),
      DeviceShape.handheld => box(
        s * 0.85,
        s * 0.46,
        s * 0.14,
        body,
        child: box(s * 0.38, s * 0.3, 3, screen),
      ),
      DeviceShape.pc => box(
        s * 0.5,
        s * 0.82,
        5,
        const Color(0xFF1D1D24),
        child: Container(
          width: s * 0.08,
          height: s * 0.6,
          decoration: BoxDecoration(
            color: gamingPurple,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ),
      DeviceShape.console => box(
        s * 0.9,
        s * 0.36,
        s * 0.08,
        const Color(0xFFEDEDED),
        child: Container(
          width: s * 0.5,
          height: 3,
          color: const Color(0xFF5D7BD5),
        ),
      ),
      DeviceShape.phone => box(
        s * 0.45,
        s * 0.8,
        s * 0.1,
        body,
        child: box(s * 0.36, s * 0.64, 3, screen),
      ),
    };
    return SizedBox(
      width: s,
      height: s,
      child: Center(child: shape),
    );
  }
}

Color tierColor(Tier t) => switch (t) {
  Tier.s => const Color(0xFF2FAE64),
  Tier.a => const Color(0xFF6AB04C),
  Tier.b => const Color(0xFFE0A72E),
  Tier.c => const Color(0xFFE07A2E),
  Tier.x => const Color(0xFFC0392B),
};

class TierBadge extends StatelessWidget {
  const TierBadge(this.tier, {super.key, this.size = 32});
  final Tier? tier;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: tier == null ? Colors.grey : tierColor(tier!),
      borderRadius: BorderRadius.circular(size * 0.3),
    ),
    child: Text(
      tier == null ? '?' : tierLabel(tier!),
      style: TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w900,
        fontSize: size * 0.5,
      ),
    ),
  );
}

/// A game's art: a gradient made from its title, with its name on it.
class GameArt extends StatelessWidget {
  const GameArt({
    super.key,
    required this.game,
    this.height = 100,
    this.subtitle,
    this.radius = 14,
    this.child,
  });
  final Game game;
  final double height;
  final String? subtitle;
  final double radius;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final (a, b) = artColors(game.title);
    return Container(
      height: height,
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(a), Color(b)],
        ),
      ),
      child: Stack(
        children: [
          // Box art over the colors; the colors stay if it can't load.
          if (game.art.isNotEmpty)
            Positioned.fill(
              left: -9,
              top: -9,
              right: -9,
              bottom: -9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (r) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white, Colors.white, Color(0x55FFFFFF)],
                    stops: [0, 0.55, 1],
                  ).createShader(r),
                  child: Image.network(
                    game.art,
                    fit: BoxFit.cover,
                    cacheWidth: 400,
                    gaplessPlayback: true,
                    frameBuilder: (_, child, frame, sync) => AnimatedOpacity(
                      opacity: sync || frame != null ? 1 : 0,
                      duration: const Duration(milliseconds: 350),
                      child: child,
                    ),
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          Align(
            alignment: Alignment.bottomLeft,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  game.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    shadows: [Shadow(blurRadius: 4, color: Colors.black54)],
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      shadows: [Shadow(blurRadius: 4, color: Colors.black54)],
                    ),
                  ),
              ],
            ),
          ),
          ?child,
        ],
      ),
    );
  }
}

/// The colored vibe pill: "🐣 My little pocket buddy".
class VibePill extends StatelessWidget {
  const VibePill(this.device, {super.key, this.small = false});
  final Device device;
  final bool small;

  @override
  Widget build(BuildContext context) {
    if (device.vibe.isEmpty) return const SizedBox.shrink();
    final c = Color(device.vibeColor != 0 ? device.vibeColor : 0xFF6C5CE7);
    return Container(
      margin: const EdgeInsets.only(top: 3),
      padding: EdgeInsets.symmetric(horizontal: small ? 7 : 9, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        device.vibeLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: c,
          fontWeight: FontWeight.w700,
          fontSize: small ? 10.5 : 11.5,
        ),
      ),
    );
  }
}

Color stateColor(DeviceState s) => switch (s) {
  DeviceState.ok => const Color(0xFF3CB371),
  DeviceState.update => const Color(0xFFF0A04B),
  DeviceState.attention => const Color(0xFFE05A4E),
};

String stateLabel(DeviceState s) => switch (s) {
  DeviceState.ok => 'Up to date',
  DeviceState.update => 'Update ready',
  DeviceState.attention => 'Needs attention',
};

/// Build 308: a small green "cc" tag: Calm Companion measured this.
class CcBadge extends StatelessWidget {
  const CcBadge({super.key, this.size = 9.5});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: const Color(0xFF2ED47A).withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      'cc',
      style: TextStyle(
        color: const Color(0xFF5CF0A0),
        fontWeight: FontWeight.w900,
        fontSize: size,
      ),
    ),
  );
}

/// Build 308: what you call the device; empty = its name again.
Future<void> editNickname(
  BuildContext context,
  Device d,
  Future<void> Function(Device) save,
) async {
  final t = await askGaming(
    context,
    'Nickname',
    initial: d.nickname,
    hint: 'Big Go, Couch Deck…  (empty = ${d.name})',
  );
  if (t != null) await save(d.copyWith(nickname: t.trim()));
}

/// Build 308: cc answered in the last hour.
bool deviceConnected(Device d, {DateTime? now}) {
  final seen = d.companion?.lastSeen;
  return seen != null &&
      (now ?? DateTime.now()).difference(seen) < const Duration(hours: 1);
}
