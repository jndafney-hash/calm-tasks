import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/parcels.dart';
import '../../platform/file_vault.dart';
import '../../platform/links.dart';
import '../../platform/parcel_tracker.dart';
import '../settings/test_run_link.dart';
import '../store_scope.dart';
import '../widgets/bubble_card.dart';
import 'packages_screen.dart' show stageColor, stageIcon;

/// The package's journey: a track with four stops (label, on the way, out
/// for delivery, home) and the package riding along it. It slides to its
/// place once when shown or when the status changes (with a little hop),
/// then sits still: nothing loops.
class ParcelProgress extends StatelessWidget {
  const ParcelProgress({super.key, required this.parcel, this.big = false});
  final Parcel parcel;

  /// The package page: taller, with the stops named.
  final bool big;

  static const _stops = [
    'Label',
    'On the way',
    'Out for delivery',
    'Delivered',
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = parcel;
    final color = stageColor(p.stage, scheme);
    final now = StoreScope.of(context).now;
    final target = parcelProgress(p, now);
    final rider = big ? 34.0 : 26.0;
    final bar = big ? 10.0 : 8.0;
    final step = stageStep(p.stage);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: rider + 6,
          child: LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth;
              return TweenAnimationBuilder<double>(
                key: ValueKey('parcel-progress-${p.id}'),
                tween: Tween(begin: 0, end: target),
                duration: const Duration(milliseconds: 1100),
                curve: Curves.easeOutCubic,
                builder: (context, f, _) {
                  final done = (f - target).abs() < 0.002;
                  // Hops while it moves, settles when it arrives.
                  final hop = done
                      ? 0.0
                      : math.sin(f * math.pi * 10).abs() *
                            3 *
                            (1 - f / math.max(target, 0.01)).clamp(0.0, 1.0);
                  final x = (w - rider) * f;
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Track.
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 2,
                        height: bar,
                        child: Container(
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(bar),
                          ),
                        ),
                      ),
                      // Filled part.
                      Positioned(
                        left: 0,
                        width: math.max(bar, x + rider / 2),
                        bottom: 2,
                        height: bar,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [color.withValues(alpha: 0.55), color],
                            ),
                            borderRadius: BorderRadius.circular(bar),
                          ),
                        ),
                      ),
                      // Stops: label, on the way, out for delivery.
                      for (final at in const [0.14, 0.45, 0.86])
                        Positioned(
                          left: (w - rider) * at + rider / 2 - bar / 2,
                          bottom: 2,
                          width: bar,
                          height: bar,
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: f >= at
                                  ? Colors.white.withValues(alpha: 0.9)
                                  : color.withValues(alpha: 0.35),
                            ),
                          ),
                        ),
                      // Home at the end (until it's there).
                      if (p.stage != ParcelStage.delivered)
                        Positioned(
                          right: 0,
                          bottom: bar + 4,
                          child: Icon(
                            Icons.home_rounded,
                            size: rider * 0.62,
                            color: color.withValues(alpha: 0.4),
                          ),
                        ),
                      // The package itself.
                      Positioned(
                        left: x,
                        bottom: bar / 2 + hop,
                        child: _Rider(
                          stage: p.stage,
                          color: color,
                          size: rider,
                          arrived: done,
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
        if (big) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = 0; i < 4; i++)
                Expanded(
                  child: Text(
                    _stops[i],
                    textAlign: i == 0
                        ? TextAlign.start
                        : i == 3
                        ? TextAlign.end
                        : TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: i + 1 == step ? FontWeight.w700 : null,
                      color: i + 1 <= step ? color : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// The icon riding the track: a box, a truck, a store, a warning or a
/// house with a check. It pops once when it gets there (warnings give
/// one small shake).
class _Rider extends StatelessWidget {
  const _Rider({
    required this.stage,
    required this.color,
    required this.size,
    required this.arrived,
  });
  final ParcelStage stage;
  final Color color;
  final double size;
  final bool arrived;

  @override
  Widget build(BuildContext context) {
    final bad =
        stage == ParcelStage.exception || stage == ParcelStage.failedAttempt;
    final icon = switch (stage) {
      ParcelStage.delivered => Icons.home_rounded,
      _ => stageIcon(stage),
    };
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: arrived ? 1 : 0),
      duration: const Duration(milliseconds: 420),
      builder: (context, t, child) {
        final pop = 1 + math.sin(t * math.pi) * 0.18;
        final shake = bad ? math.sin(t * math.pi * 4) * 3 : 0.0;
        return Transform.translate(
          offset: Offset(shake, 0),
          child: Transform.scale(scale: pop, child: child),
        );
      },
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.35),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(icon, size: size * 0.58, color: Colors.white),
            if (stage == ParcelStage.delivered)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: size * 0.38,
                    color: color,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A rounded picture of the item (or nothing if the file is gone).
class ParcelPhoto extends StatelessWidget {
  const ParcelPhoto(this.path, {super.key, this.size = 52, this.radius = 14});
  final String path;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: Image.file(
      File(path),
      width: size,
      height: size,
      fit: BoxFit.cover,
      cacheWidth: (size * 3).round(),
      errorBuilder: (context, error, stack) => Container(
        width: size,
        height: size,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Icon(Icons.broken_image_outlined),
      ),
    ),
  );
}

/// One package: pictures, who it's for, where from, the journey, notes
/// and updates (the carrier's and your own). Everything saves as you go.
class ParcelScreen extends StatefulWidget {
  const ParcelScreen({super.key, required this.id, required this.tracker});
  final String id;
  final ParcelTracker tracker;

  static Route<void> route(String id, ParcelTracker t) => MaterialPageRoute(
    builder: (_) => ParcelScreen(id: id, tracker: t),
  );

  @override
  State<ParcelScreen> createState() => _ParcelScreenState();
}

class _ParcelScreenState extends State<ParcelScreen> {
  ParcelTracker get _t => widget.tracker;
  Parcel? get _p => _t.parcels.where((x) => x.id == widget.id).firstOrNull;
  late final _label = TextEditingController(text: _p?.label ?? '');
  late final _notes = TextEditingController(text: _p?.notes ?? '');
  final _update = TextEditingController();

  @override
  void dispose() {
    _label.dispose();
    _notes.dispose();
    _update.dispose();
    super.dispose();
  }

  Future<void> _addPhotos() async {
    final paths = await FileVault().pickPackagePhotos();
    if (paths.isEmpty) return;
    await _t.edit(
      widget.id,
      (p) => p.copyWith(photos: [...p.photos, ...paths]),
    );
  }

  Future<void> _removePhoto(String path) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this picture?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            key: const ValueKey('photo-remove'),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _t.edit(
      widget.id,
      (p) => p.copyWith(
        photos: [
          for (final x in p.photos)
            if (x != path) x,
        ],
      ),
    );
  }

  Future<String?> _ask(String title, String hint) async {
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (x) => AlertDialog(
        title: Text(title),
        content: TextField(
          key: const ValueKey('parcel-ask'),
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (v) => Navigator.pop(x, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(x),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('parcel-ask-save'),
            onPressed: () => Navigator.pop(x, c.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    // Disposed after the dialog's closing animation.
    Future<void>.delayed(const Duration(seconds: 1), c.dispose);
    return v?.trim().isEmpty ?? true ? null : v!.trim();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _t,
    builder: (context, _) {
      final p = _p;
      if (p == null) {
        return Scaffold(appBar: AppBar(), body: const SizedBox());
      }
      final scheme = Theme.of(context).colorScheme;
      final color = stageColor(p.stage, scheme);
      final now = StoreScope.of(context).now;
      final use24 = MediaQuery.of(context).alwaysUse24HourFormat;
      final live = _t.serviceFor(p) != null;
      final people = _t.people;
      final shops = [
        ..._t.shops,
        for (final s in commonShops)
          if (!_t.shops.contains(s)) s,
      ];
      String when(DateTime at) =>
          '${relativeDay(at, now)}, ${formatMinutes(at.hour * 60 + at.minute, use24h: use24)}';
      return Scaffold(
        appBar: AppBar(
          title: const Text('Package'),
          actions: [
            IconButton(
              tooltip: 'Open on ${carrierLabel(p.carrier)}',
              onPressed: () => Links.open(carrierPage(p.carrier, p.number)),
              icon: const Icon(Icons.open_in_new_rounded),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
          children: [
            // Pictures first: what's in it.
            SizedBox(
              height: 112,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final ph in p.photos)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        key: ValueKey('parcel-photo-$ph'),
                        onTap: () => FileVault().open(ph),
                        onLongPress: () => _removePhoto(ph),
                        child: ParcelPhoto(ph, size: 112, radius: 20),
                      ),
                    ),
                  InkWell(
                    key: const ValueKey('parcel-add-photo'),
                    borderRadius: BorderRadius.circular(20),
                    onTap: _addPhotos,
                    child: Container(
                      width: p.photos.isEmpty ? 160 : 112,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: color.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_photo_alternate_outlined,
                            color: color,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            p.photos.isEmpty ? 'Add pictures' : 'More',
                            style: TextStyle(color: color, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            TextField(
              key: const ValueKey('parcel-label'),
              controller: _label,
              style: Theme.of(context).textTheme.titleLarge,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: 'What is it?',
                hintStyle: TextStyle(color: scheme.onSurfaceVariant),
              ),
              onChanged: (v) => _t.rename(p.id, v),
            ),
            // The journey, up front.
            BubbleCard(
              tint: color,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [
                        stageLabel(p.stage),
                        if (p.eta != null && !p.delivered)
                          'arrives ${relativeDay(p.eta!, now).toLowerCase()}',
                      ].join(' · '),
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ParcelProgress(parcel: p, big: true),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            '${carrierLabel(p.carrier)} · ${p.number}',
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Copy number',
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              Clipboard.setData(ClipboardData(text: p.number)),
                          icon: const Icon(Icons.copy_rounded, size: 18),
                        ),
                        if (live && !p.delivered)
                          IconButton(
                            tooltip: 'Check now',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _t.refresh(force: true),
                            icon: const Icon(Icons.refresh_rounded, size: 20),
                          ),
                      ],
                    ),
                    if (p.checkedAt != null && live)
                      Text(
                        'Checked ${when(p.checkedAt!).toLowerCase()}',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    if (p.error != null)
                      Text(
                        p.error!,
                        style: TextStyle(fontSize: 12, color: scheme.error),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            _Label('Who it’s for'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final n in {...people, if (p.forWho.isNotEmpty) p.forWho})
                  ChoiceChip(
                    key: ValueKey('parcel-for-$n'),
                    avatar: n == 'Me'
                        ? const Icon(Icons.person_rounded, size: 18)
                        : null,
                    label: Text(n),
                    selected: p.forWho == n,
                    onSelected: (on) =>
                        _t.edit(p.id, (x) => x.copyWith(forWho: on ? n : '')),
                  ),
                ActionChip(
                  key: const ValueKey('parcel-for-contact'),
                  avatar: const Icon(Icons.contacts_rounded, size: 18),
                  label: const Text('Contacts'),
                  onPressed: () async {
                    final n = await FileVault().pickContact();
                    if (n != null) {
                      await _t.edit(p.id, (x) => x.copyWith(forWho: n));
                    }
                  },
                ),
                ActionChip(
                  key: const ValueKey('parcel-for-new'),
                  avatar: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Name'),
                  onPressed: () async {
                    final n = await _ask('Who is it for?', 'Mom, Charles…');
                    if (n != null) {
                      await _t.edit(p.id, (x) => x.copyWith(forWho: n));
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            _Label('Bought from'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in {
                  ...shops.take(10),
                  if (p.shop.isNotEmpty) p.shop,
                })
                  ChoiceChip(
                    key: ValueKey('parcel-shop-$s'),
                    label: Text(s),
                    selected: p.shop == s,
                    onSelected: (on) =>
                        _t.edit(p.id, (x) => x.copyWith(shop: on ? s : '')),
                  ),
                ActionChip(
                  key: const ValueKey('parcel-shop-new'),
                  avatar: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Other'),
                  onPressed: () async {
                    final n = await _ask(
                      'Where was it from?',
                      'Store or website',
                    );
                    if (n != null) {
                      await _t.edit(p.id, (x) => x.copyWith(shop: n));
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            _Label('Notes'),
            TextField(
              key: const ValueKey('parcel-notes'),
              controller: _notes,
              minLines: 2,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'The story: why, what to do with it, gift wrap…',
              ),
              onChanged: (v) => _t.edit(p.id, (x) => x.copyWith(notes: v)),
            ),
            const SizedBox(height: 16),
            _Label('Status'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final st in const [
                  ParcelStage.infoReceived,
                  ParcelStage.inTransit,
                  ParcelStage.outForDelivery,
                  ParcelStage.pickup,
                  ParcelStage.failedAttempt,
                  ParcelStage.delivered,
                ])
                  ChoiceChip(
                    key: ValueKey('parcel-stage-${st.name}'),
                    label: Text(stageLabel(st)),
                    selected: p.stage == st,
                    onSelected: (_) => _t.setStage(p.id, st),
                  ),
              ],
            ),
            if (live)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'A status you set stays until ${carrierLabel(p.carrier)} '
                  'posts something newer.',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: 16),
            _Label('Updates'),
            TextField(
              key: const ValueKey('parcel-update'),
              controller: _update,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Add an update (“Seller says it’s delayed”)',
                suffixIcon: IconButton(
                  key: const ValueKey('parcel-update-add'),
                  icon: const Icon(Icons.send_rounded),
                  onPressed: () {
                    _t.addUpdate(p.id, _update.text);
                    _update.clear();
                  },
                ),
              ),
              onSubmitted: (v) {
                _t.addUpdate(p.id, v);
                _update.clear();
              },
            ),
            const SizedBox(height: 12),
            if (p.events.isEmpty)
              Text(
                live
                    ? 'No updates yet. Carriers often take a day to post the '
                          'first one.'
                    : p.carrier == Carrier.ups || p.carrier == Carrier.fedex
                    ? 'Connect your ${carrierLabel(p.carrier)} keys (Packages '
                          '› key button) to see their updates here.'
                    : 'No live updates for ${carrierLabel(p.carrier)}: set the '
                          'status yourself, and open their page for details.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            for (final (i, e) in p.events.indexed)
              GestureDetector(
                onLongPress: e.mine ? () => _t.removeUpdate(p.id, e) : null,
                child: _Update(
                  event: e,
                  first: i == 0,
                  last: i == p.events.length - 1,
                  color: color,
                  when: e.at == null ? null : when(e.at!.toLocal()),
                ),
              ),
            TestRunLink(page: 'Package'),
          ],
        ),
      );
    },
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 6),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}

class _Update extends StatelessWidget {
  const _Update({
    required this.event,
    required this.first,
    required this.last,
    required this.color,
    required this.when,
  });

  final ParcelEvent event;
  final bool first, last;
  final Color color;
  final String? when;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dot = event.mine ? scheme.tertiary : color;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 22,
            child: Column(
              children: [
                Container(
                  width: first ? 14 : 10,
                  height: first ? 14 : 10,
                  margin: EdgeInsets.only(top: first ? 3 : 5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: first || event.mine ? dot : scheme.outlineVariant,
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(width: 2, color: scheme.outlineVariant),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.text,
                    style: TextStyle(
                      fontWeight: first ? FontWeight.w600 : null,
                      fontStyle: event.mine ? FontStyle.italic : null,
                    ),
                  ),
                  Text(
                    [if (event.mine) 'You', ?when, ?event.where].join(' · '),
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
