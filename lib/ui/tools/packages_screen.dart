import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../trash/trash_screen.dart';
import '../../core/trash.dart';

import '../../core/dates.dart';
import '../../core/parcels.dart';
import '../../platform/links.dart';
import '../../platform/parcel_tracker.dart';
import '../store_scope.dart';
import '../tags/tag_text.dart';
import '../tags/tags_section.dart';
import '../widgets/bubble_card.dart';
import '../widgets/scanner.dart';
import '../widgets/keep_place.dart';
import '../settings/test_run_link.dart';
import '../widgets/task_tile.dart' show swipeThreshold;

Color stageColor(ParcelStage s, ColorScheme scheme) => switch (s) {
  ParcelStage.delivered => const Color(0xFF3FA66B),
  ParcelStage.outForDelivery || ParcelStage.pickup => const Color(0xFFE08A1E),
  ParcelStage.exception || ParcelStage.failedAttempt => scheme.error,
  _ => scheme.primary,
};

IconData stageIcon(ParcelStage s) => switch (s) {
  ParcelStage.delivered => Icons.where_to_vote_rounded,
  ParcelStage.outForDelivery => Icons.local_shipping_rounded,
  ParcelStage.pickup => Icons.storefront_rounded,
  ParcelStage.exception ||
  ParcelStage.failedAttempt => Icons.report_gmailerrorred_rounded,
  ParcelStage.inTransit => Icons.local_shipping_outlined,
  _ => Icons.inventory_2_outlined,
};

/// Packages on their way (and lately delivered).
class PackagesScreen extends StatefulWidget {
  const PackagesScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const PackagesScreen());

  @override
  State<PackagesScreen> createState() => _PackagesScreenState();
}

class _PackagesScreenState extends State<PackagesScreen> {
  late final ParcelTracker _t = ParcelTracker.of(StoreScope.read(context));

  @override
  void initState() {
    super.initState();
    _t.refresh();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _t,
    builder: (context, _) {
      final scheme = Theme.of(context).colorScheme;
      final active = _t.active;
      final done = [
        for (final p in _t.parcels)
          if (p.delivered) p,
      ];
      return Scaffold(
        appBar: AppBar(
          title: const Text('Packages'),
          actions: [
            const TrashButton(section: TrashSection.packages),
            if (_t.loading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              ),
            IconButton(
              tooltip: 'Live status',
              onPressed: () => showLiveStatus(context),
              icon: const Icon(Icons.key_rounded),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: () => _t.refresh(force: true),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
            children: [
              if (!_t.hasKey)
                _KeyBanner(onTap: () => showLiveStatus(context))
              else if (_t.error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(_t.error!, style: TextStyle(color: scheme.error)),
                ),
              if (_t.parcels.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 60),
                  child: Column(
                    children: [
                      BubbleIcon(
                        icon: Icons.inventory_2_outlined,
                        color: scheme.primary,
                        size: 84,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No packages yet',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Add a tracking number: paste it, type it or scan '
                        'the label.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              for (final p in active) _ParcelCard(parcel: p, tracker: _t),
              if (done.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
                  child: Text(
                    'Delivered',
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
                for (final p in done) _ParcelCard(parcel: p, tracker: _t),
              ],
              TestRunLink(page: 'Packages'),
            ],
          ),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: FloatingActionButton.extended(
          shape: const StadiumBorder(),
          onPressed: () => _addSheet(context),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add a package'),
        ),
      );
    },
  );

  Future<void> _addSheet(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AddParcel(tracker: _t),
  );
}

class _KeyBanner extends StatelessWidget {
  const _KeyBanner({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: BubbleCard(
      tint: const Color(0xFFE08A1E),
      child: InkWell(
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.key_rounded, color: Color(0xFFE08A1E)),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'For live status, connect your free UPS and FedEx '
                  'developer keys. Without them, set the status yourself '
                  'and open the carrier’s page.',
                ),
              ),
              Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ParcelCard extends StatelessWidget {
  const _ParcelCard({required this.parcel, required this.tracker});

  final Parcel parcel;
  final ParcelTracker tracker;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = parcel;
    final color = stageColor(p.stage, scheme);
    final now = StoreScope.of(context).now;
    final last = p.events.firstOrNull;
    final step = stageStep(p.stage);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Dismissible(
        key: ValueKey(p.id),
        direction: DismissDirection.endToStart,
        dismissThresholds: const {DismissDirection.endToStart: swipeThreshold},
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 24),
          decoration: BoxDecoration(
            color: scheme.errorContainer,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Icon(Icons.delete_outline_rounded, color: scheme.error),
        ),
        onDismissed: (_) {
          final at = tracker.parcels.indexOf(p);
          tracker.remove(p.id);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              persist: false,
              duration: const Duration(seconds: 10),
              content: Text('Removed ${p.title}'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () => tracker.restore(p, at),
              ),
            ),
          );
        },
        child: BubbleCard(
          tint: color,
          child: InkWell(
            onTap: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              showDragHandle: true,
              builder: (_) => _ParcelSheet(id: p.id, tracker: tracker),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      BubbleIcon(icon: stageIcon(p.stage), color: color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TagText(
                              p.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              [
                                stageLabel(p.stage),
                                if (p.eta != null && !p.delivered)
                                  'arrives ${relativeDay(p.eta!, now)}',
                              ].join(' · '),
                              style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        carrierLabel(p.carrier),
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Label · on the way · out for delivery · delivered.
                  Row(
                    children: [
                      for (var i = 1; i <= 4; i++) ...[
                        Expanded(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 400),
                            height: 6,
                            decoration: BoxDecoration(
                              color: i <= step
                                  ? color
                                  : color.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                        if (i < 4) const SizedBox(width: 4),
                      ],
                    ],
                  ),
                  if (last != null || p.error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      p.error ?? [last!.text, ?last.where].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: p.error != null
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ParcelSheet extends StatelessWidget {
  const _ParcelSheet({required this.id, required this.tracker});
  final String id;
  final ParcelTracker tracker;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: tracker,
    builder: (context, _) {
      final p = tracker.parcels.where((x) => x.id == id).firstOrNull;
      if (p == null) return const SizedBox(height: 80);
      final scheme = Theme.of(context).colorScheme;
      final use24 = MediaQuery.of(context).alwaysUse24HourFormat;
      final now = StoreScope.of(context).now;
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.92,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            TextFormField(
              initialValue: p.label,
              style: Theme.of(context).textTheme.titleLarge,
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: p.title,
              ),
              onFieldSubmitted: (v) => tracker.rename(p.id, v),
              onTapOutside: (_) {},
              onChanged: (v) => tracker.rename(p.id, v),
            ),
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    '${carrierLabel(p.carrier)} · ${p.number}',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy number',
                  onPressed: () =>
                      Clipboard.setData(ClipboardData(text: p.number)),
                  icon: const Icon(Icons.copy_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => Links.open(carrierPage(p.carrier, p.number)),
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: Text('Open on ${carrierLabel(p.carrier)}'),
                ),
                if (tracker.serviceFor(p) != null && !p.delivered)
                  OutlinedButton.icon(
                    onPressed: () => tracker.refresh(force: true),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Check now'),
                  ),
              ],
            ),
            if (p.checkedAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Checked ${relativeDay(p.checkedAt!, now).toLowerCase()}, '
                  '${formatMinutes(p.checkedAt!.hour * 60 + p.checkedAt!.minute, use24h: use24)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (tracker.serviceFor(p) == null) ...[
              const SizedBox(height: 16),
              Text('Status', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final st in const [
                    ParcelStage.infoReceived,
                    ParcelStage.inTransit,
                    ParcelStage.outForDelivery,
                    ParcelStage.pickup,
                    ParcelStage.delivered,
                  ])
                    ChoiceChip(
                      label: Text(stageLabel(st)),
                      selected: p.stage == st,
                      onSelected: (_) {
                        tracker.setStage(p.id, st);
                        Navigator.of(context).pop();
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            if (p.events.isEmpty)
              Text(
                tracker.serviceFor(p) != null
                    ? 'No updates yet. Carriers often take a day to post '
                          'the first one.'
                    : p.carrier == Carrier.ups || p.carrier == Carrier.fedex
                    ? 'Connect your ${carrierLabel(p.carrier)} keys (key '
                          'button, top right) to see updates here.'
                    : 'No live updates for ${carrierLabel(p.carrier)}: set '
                          'the status above, and open their page for details.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            for (final (i, e) in p.events.indexed)
              _EventRow(
                event: e,
                first: i == 0,
                last: i == p.events.length - 1,
                color: stageColor(p.stage, scheme),
                now: now,
                use24: use24,
              ),
          ],
        ),
      );
    },
  );
}

class _EventRow extends StatelessWidget {
  const _EventRow({
    required this.event,
    required this.first,
    required this.last,
    required this.color,
    required this.now,
    required this.use24,
  });

  final ParcelEvent event;
  final bool first, last;
  final Color color;
  final DateTime now;
  final bool use24;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final at = event.at?.toLocal();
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
                    color: first ? color : scheme.outlineVariant,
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
                    ),
                  ),
                  Text(
                    [
                      if (at != null)
                        '${relativeDay(at, now)}, ${formatMinutes(at.hour * 60 + at.minute, use24h: use24)}',
                      ?event.where,
                    ].join(' · '),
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

class _AddParcel extends StatefulWidget {
  const _AddParcel({required this.tracker});
  final ParcelTracker tracker;

  @override
  State<_AddParcel> createState() => _AddParcelState();
}

class _AddParcelState extends State<_AddParcel> {
  final _number = TextEditingController();
  final _label = TagTextController();
  String? _error;

  late final List<Draft> _drafts = [
    Draft.of(context, 'parcel.number', _number),
    Draft.of(context, 'parcel.label', _label),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _drafts; // brings back unsent text
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    _number.dispose();
    _label.dispose();
    super.dispose();
  }

  Carrier? get _guess =>
      looksLikeTracking(_number.text) ? guessCarrier(_number.text) : null;

  Future<void> _scan() async {
    final v = await scanBarcode(
      context,
      title: 'Scan the label',
      hint: 'Point at the tracking barcode on the package or receipt.',
    );
    if (v != null && mounted) setState(() => _number.text = v);
  }

  Future<void> _paste() async {
    final c = await Clipboard.getData(Clipboard.kTextPlain);
    final t = c?.text?.trim();
    if (t != null && mounted) setState(() => _number.text = t);
  }

  Future<void> _save() async {
    final p = await widget.tracker.add(_number.text, _label.text);
    if (!mounted) return;
    if (p == null) {
      setState(() => _error = 'That doesn’t look like a tracking number');
      return;
    }
    for (final d in _drafts) {
      d.sent();
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final guess = _guess;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Add a package', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            controller: _number,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() => _error = null),
            decoration: InputDecoration(
              labelText: 'Tracking number',
              errorText: _error,
              helperText: guess == null
                  ? null
                  : guess == Carrier.other
                  ? 'Carrier found when it’s checked'
                  : 'Looks like ${carrierLabel(guess)}',
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Paste',
                    onPressed: _paste,
                    icon: const Icon(Icons.content_paste_rounded),
                  ),
                  IconButton(
                    tooltip: 'Scan',
                    onPressed: _scan,
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _label,
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: (_) => _save(),
            decoration: const InputDecoration(
              labelText: 'What is it? (optional)',
              hintText: 'New headphones',
            ),
          ),
          TagSuggestions(controller: _label),
          TagsSection(
            controller: _label,
            padding: const EdgeInsets.only(top: 12),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: const Text('Add')),
        ],
      ),
    );
  }
}

/// Live status: UPS and FedEx developer keys (free), or Ship24 (paid).
Future<void> showLiveStatus(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const LiveStatusScreen()));

/// Kept for older callers.
Future<void> showShip24Key(BuildContext context) => showLiveStatus(context);

class LiveStatusScreen extends StatelessWidget {
  const LiveStatusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = ParcelTracker.of(StoreScope.of(context));
    return ListenableBuilder(
      listenable: t,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Live status')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(
                'UPS and FedEx give free developer keys, so Calm Tasks can '
                'ask them directly. Only your tracking numbers are sent, '
                'when you open the app (at most every 3 hours). USPS, Amazon '
                'and others: set the status by hand and open their page.',
              ),
            ),
            if (t.error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Text(
                  t.error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            _ServiceCard(
              service: Tracking.ups,
              title: 'UPS',
              color: const Color(0xFF7B4B2A),
              connected: t.hasUps,
              site: 'https://developer.ups.com/',
              steps:
                  '1. Open developer.ups.com and log in with a ups.com '
                  'account (free).\n'
                  '2. Apps › Add Apps. When asked, link a UPS account number '
                  '(you can open one free in a minute).\n'
                  '3. Add the Tracking API to the app.\n'
                  '4. Copy the Client ID and Client Secret here.',
              idLabel: 'Client ID',
              secretLabel: 'Client Secret',
            ),
            _ServiceCard(
              service: Tracking.fedex,
              title: 'FedEx',
              color: const Color(0xFF4D148C),
              connected: t.hasFedex,
              site: 'https://developer.fedex.com/',
              steps:
                  '1. Open developer.fedex.com and sign up (free).\n'
                  '2. My Projects › Create API project, pick Track API.\n'
                  '3. Use Production keys (FedEx may ask for a FedEx account '
                  'number, free to open).\n'
                  '4. Copy the API Key and Secret Key here.',
              idLabel: 'API Key',
              secretLabel: 'Secret Key',
            ),
            _ServiceCard(
              service: Tracking.ship24,
              title: 'Ship24 (paid plans)',
              color: const Color(0xFFE08A1E),
              connected: t.hasShip24,
              site: 'https://www.ship24.com/',
              steps:
                  'Ship24 covers every carrier, but its API needs a paid plan '
                  '(about \$4 a month for 50 packages). Used for packages '
                  'UPS or FedEx keys don’t cover.',
              idLabel: 'API key',
            ),
            TestRunLink(page: 'Packages · Live status'),
          ],
        ),
      ),
    );
  }
}

class _ServiceCard extends StatefulWidget {
  const _ServiceCard({
    required this.service,
    required this.title,
    required this.color,
    required this.connected,
    required this.site,
    required this.steps,
    required this.idLabel,
    this.secretLabel,
  });

  final Tracking service;
  final String title;
  final Color color;
  final bool connected;
  final String site;
  final String steps;
  final String idLabel;
  final String? secretLabel;

  @override
  State<_ServiceCard> createState() => _ServiceCardState();
}

class _ServiceCardState extends State<_ServiceCard> {
  final _id = TextEditingController();
  final _secret = TextEditingController();
  late bool _open = !widget.connected && widget.service != Tracking.ship24;

  @override
  void dispose() {
    _id.dispose();
    _secret.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ParcelTracker.of(StoreScope.read(context));
    final scheme = Theme.of(context).colorScheme;
    final ready =
        _id.text.trim().isNotEmpty &&
        (widget.secretLabel == null || _secret.text.trim().isNotEmpty);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: BubbleCard(
        tint: widget.color,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  widget.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  widget.connected ? 'Connected' : 'Not connected',
                  style: TextStyle(
                    color: widget.connected
                        ? const Color(0xFF2F8F5B)
                        : scheme.onSurfaceVariant,
                  ),
                ),
                trailing: Icon(
                  _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                ),
                onTap: () => setState(() => _open = !_open),
              ),
              if (_open) ...[
                Text(widget.steps),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => Links.open(Uri.parse(widget.site)),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: Text('Open ${Uri.parse(widget.site).host}'),
                  ),
                ),
                TextField(
                  controller: _id,
                  obscureText: true,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: widget.connected
                        ? '${widget.idLabel} (one is saved)'
                        : widget.idLabel,
                  ),
                ),
                if (widget.secretLabel != null)
                  TextField(
                    controller: _secret,
                    obscureText: true,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(labelText: widget.secretLabel),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (widget.connected)
                      TextButton(
                        onPressed: () => t.setKeys(widget.service, ''),
                        child: const Text('Disconnect'),
                      ),
                    const Spacer(),
                    FilledButton(
                      onPressed: ready
                          ? () {
                              t.setKeys(widget.service, _id.text, _secret.text);
                              _id.clear();
                              _secret.clear();
                              FocusScope.of(context).unfocus();
                              setState(() => _open = false);
                            }
                          : null,
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
