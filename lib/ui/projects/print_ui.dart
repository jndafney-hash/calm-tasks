import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clay.dart' show FoundLink;
import '../../core/gaming.dart';
import '../../core/hobby_kit.dart';
import '../../core/page_theme.dart';
import '../../core/print3d.dart';
import '../../core/supplies.dart';
import '../../data/shopping_list.dart';
import '../../data/task_store.dart';
import '../../platform/ai_key.dart';
import '../../platform/apps.dart';
import '../../platform/companion_client.dart';
import '../../platform/bambu_lan.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import 'clay_piece_parts.dart' show ClayPhotos;
import 'gaming_widgets.dart'
    show askGaming, chooseGaming, gamingOf, showsGaming;
import 'hobby_kit_ui.dart';
import 'page_theme_ui.dart';
import 'panel_home.dart';

// Build 363: the 3D printing page (r-print3d-page): a textured build
// plate, cards as printed parts with faint layer lines, blue painter's
// tape, an orange accent; live printers over your Wi-Fi; the Filament
// Stash as spools.

const plate = Color(0xFF26282C);
const plateDot = Color(0xFF3A3D42);
const partPaper = Color(0xFFF3F1EC);
const printInk = Color(0xFF1E2024);
const printOrange = Color(0xFFFF6B1A);
const tapeBlue = Color(0xFF3D7BE0);
const _mono = 'JetBrainsMono';
const _head = 'ChakraPetch';

/// Bambu Handy, the phone app for Bambu printers.
const bambuHandy = 'bbl.intl.bambulab.com';

bool showsPrinting(TaskStore store, int listId) =>
    pageThemeOf(store, listId)?.motif == PageMotif.printer;

/// The page's prints, spools and printers. A page from before 363 brings
/// its Print queue and Filament cards over once.
PrintData printOf(TaskStore store, int listId) {
  final j = panelJson(store, 'print', listId);
  if (j != null) return _memo[j] ??= PrintData.fromJson(j);
  return fromKit(kitDataOf(store, listId));
}

final _memo = Expando<PrintData>('print');

Future<void> savePrint(TaskStore store, int listId, PrintData d) =>
    store.setPref('print.$listId', jsonEncode(d.toJson()));

PrintData fromKit(KitData k) => PrintData(
  prints: [
    for (final i in k.of('queue'))
      PrintJob(
        id: i.id,
        name: i.name,
        // Idea, Sliced, Printing, Cleanup, Done → idea, sliced, printing,
        // printing, done.
        stage: const [0, 2, 3, 3, 4][i.stage.clamp(0, 4)],
      ),
  ],
  spools: [
    for (final i in k.of('filament'))
      Spool(
        id: i.id,
        name: i.name,
        color: i.color == 0 ? 0xFF9E9E9E : i.color,
        grams: i.amount.round(),
      ),
  ],
);

String _id() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);

bool get _still => Platform.environment.containsKey('FLUTTER_TEST');

/// The plate: dark, finely textured, a ruler along the top.
class PlatePainter extends CustomPainter {
  const PlatePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(7);
    final dot = Paint()..color = plateDot;
    final n = (size.width * size.height / 70).clamp(0, 9000).toInt();
    for (var i = 0; i < n; i++) {
      canvas.drawCircle(
        Offset(r.nextDouble() * size.width, r.nextDouble() * size.height),
        0.5 + r.nextDouble() * 0.7,
        dot,
      );
    }
    final tick = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..strokeWidth = 1;
    for (var x = 12.0, i = 0; x < size.width - 6; x += 7, i++) {
      canvas.drawLine(Offset(x, 0), Offset(x, i % 5 == 0 ? 9 : 5), tick);
      if (i % 10 == 0 && i > 0) {
        final tp = TextPainter(
          text: TextSpan(
            text: '${i * 5}',
            style: TextStyle(
              fontFamily: _mono,
              fontSize: 7,
              color: Colors.white.withValues(alpha: 0.35),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(x - tp.width / 2, 10));
      }
    }
  }

  @override
  bool shouldRepaint(PlatePainter old) => false;
}

class _LayerLines extends CustomPainter {
  const _LayerLines();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.black.withValues(alpha: 0.035)
      ..strokeWidth = 1;
    for (var y = 2.0; y < size.height; y += 3) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(_LayerLines old) => false;
}

/// A strip of blue painter's tape.
class Tape extends StatelessWidget {
  const Tape({super.key, this.width = 54, this.angle = -0.04});
  final double width;
  final double angle;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: angle,
    child: Container(
      width: width,
      height: 13,
      decoration: BoxDecoration(
        color: tapeBlue.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
    ),
  );
}

/// Build 383 (render r-print-throughout): a card prints in, bottom-up in
/// layer steps with an orange nozzle line on top, once, in about 0.5 s.
/// Reduced motion: a plain fade. Tests: shown at once.
class PrintIn extends StatefulWidget {
  const PrintIn({super.key, required this.child, this.delay = Duration.zero});
  final Widget child;
  final Duration delay;

  @override
  State<PrintIn> createState() => _PrintInState();
}

class _PrintInState extends State<PrintIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    if (_still) {
      _c.value = 1;
    } else if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      _wait = Timer(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _wait?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return FadeTransition(opacity: _c, child: widget.child);
    }
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final v = _c.value;
        if (v >= 1) return child!;
        // Layer steps: 12 layers.
        final f = (Curves.easeOut.transform(v) * 12).ceil() / 12;
        return ClipRect(
          child: Align(
            alignment: Alignment.bottomCenter,
            heightFactor: f,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                child!,
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: Container(height: 2, color: printOrange),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A card printed in white PLA: faint layer lines, optional tape on top.
class PrintedPart extends StatelessWidget {
  const PrintedPart({
    super.key,
    required this.child,
    this.tape = false,
    this.padding = const EdgeInsets.fromLTRB(12, 12, 12, 12),
    this.color = partPaper,
  });
  final Widget child;
  final bool tape;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) => PrintIn(
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(6),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: CustomPaint(
            painter: const _LayerLines(),
            child: Padding(padding: padding, child: child),
          ),
        ),
        if (tape) const Positioned(top: -6, right: 26, child: Tape()),
      ],
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
    child: Text(
      '// $text',
      style: TextStyle(
        fontFamily: _mono,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1,
        color: Colors.white.withValues(alpha: 0.82),
      ),
    ),
  );
}

TextStyle _monoSmall([Color c = const Color(0xFF6B6E74)]) =>
    TextStyle(fontFamily: _mono, fontSize: 10.5, color: c);

class _Btn extends StatelessWidget {
  const _Btn(this.label, {super.key, required this.onTap, this.filled = false});
  final String label;
  final VoidCallback? onTap;
  final bool filled;
  @override
  Widget build(BuildContext context) => Material(
    color: filled ? printOrange : Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(5),
      side: BorderSide(color: filled ? printOrange : printInk, width: 1.2),
    ),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(5),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: _mono,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: filled ? Colors.white : printInk,
          ),
        ),
      ),
    ),
  );
}

/// The 3D printing page's own sections, above its tasks, notes and files.
class PrintPanel extends StatelessWidget {
  const PrintPanel({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final d = printOf(store, listId);
    final printerMode = store.pref('print.mode.$listId') == 'printer';
    return Container(
      key: ValueKey('print-$listId'),
      margin: const EdgeInsets.fromLTRB(10, 4, 10, 6),
      decoration: BoxDecoration(
        color: plate,
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: const PlatePainter(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 26, 12, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                key: const ValueKey('print-mode'),
                children: [
                  for (final (on, label) in const [
                    (false, '🧩 Prints'),
                    (true, '🛠️ Printer'),
                  ]) ...[
                    if (on) const SizedBox(width: 6),
                    Expanded(
                      child: Material(
                        color: on == printerMode ? printOrange : partPaper,
                        borderRadius: BorderRadius.circular(4),
                        child: InkWell(
                          key: ValueKey(
                            'print-mode-${on ? 'printer' : 'prints'}',
                          ),
                          onTap: () => store.setPref(
                            'print.mode.$listId',
                            on ? 'printer' : 'prints',
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            child: Text(
                              label,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: on == printerMode
                                    ? Colors.white
                                    : printInk,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              if (printerMode)
                ..._printerMode(context, store, d)
              else
                ..._printsMode(context, store, d),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _printsMode(BuildContext context, TaskStore store, PrintData d) {
    final going = d.prints.where((p) => p.stage == 3).length;
    final queued = d.prints.where((p) => p.stage < 3).length;
    final year = store.now.year;
    final printed = d.prints
        .where(
          (p) =>
              p.done &&
              p.log.any((l) => l.at.year == year && l.text.contains('Done')),
        )
        .length;
    final short = shortSpools(d);
    return [
      PrintedPart(
        tape: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text.rich(
                    const TextSpan(
                      children: [
                        TextSpan(text: '3D '),
                        TextSpan(
                          text: 'PRINTING',
                          style: TextStyle(color: printOrange),
                        ),
                      ],
                    ),
                    style: const TextStyle(
                      fontFamily: _head,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: printInk,
                      height: 1,
                    ),
                  ),
                ),
                _Btn(
                  '+ Print',
                  key: const ValueKey('print-add'),
                  onTap: () => addPrint(context, listId),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '// $going printing · $queued queued · $printed printed this year',
              style: _monoSmall(),
            ),
            for (final p in d.printers.where((p) => p.linked)) ...[
              const SizedBox(height: 10),
              PrinterDial(
                key: ValueKey('print-dial-${p.id}'),
                listId: listId,
                printer: p,
                compact: true,
              ),
            ],
            if (!d.printers.any((p) => p.linked)) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const Text('📡', style: TextStyle(fontSize: 20)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'See your printer live: job, layer, time left, temps '
                      'and AMS.',
                      style: _monoSmall(printInk),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _Btn(
                    'Link',
                    key: const ValueKey('print-link'),
                    onTap: () => openPrinterSetup(context, listId),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      const _Label('PRINT QUEUE'),
      PrintedPart(
        padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
        child: _Queue(listId: listId, prints: d.prints),
      ),
      if (short.isNotEmpty || d.lowSpools.isNotEmpty) ...[
        const _Label('NEEDS YOU'),
        PrintedPart(
          child: Column(
            children: [
              for (final (p, s, need) in short)
                _NeedRow(
                  key: ValueKey('print-short-${p.id}-${s.id}'),
                  color: Color(s.color),
                  title: '${p.name} needs $need g ${s.name}',
                  sub: 'only ${s.grams} g left on the spool',
                  action: 'buy',
                  onTap: () => _buy(context, store, [s]),
                ),
              for (final s in d.lowSpools)
                if (!short.any((x) => x.$2.id == s.id))
                  _NeedRow(
                    key: ValueKey('print-low-${s.id}'),
                    color: Color(s.color),
                    title: '${s.name} ${s.type} is ${s.empty ? 'out' : 'low'}',
                    sub: '${s.grams} g left',
                    action: 'buy',
                    onTap: () => _buy(context, store, [s]),
                  ),
            ],
          ),
        ),
      ],
      _Label('FILAMENT · ${d.spools.length} spools · ${_kg(d.gramsLeft)}'),
      PrintedPart(child: FilamentStash(listId: listId)),
      const _Label('APPS & DESIGNS'),
      PrintedPart(
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _AppTile(
              key: const ValueKey('print-app-handy'),
              emoji: '📱',
              label: 'Bambu Handy',
              onTap: () async {
                final ok = await PhoneApps.open(bambuHandy);
                if (!ok) {
                  await Links.open(
                    Uri.parse(
                      'https://play.google.com/store/apps/details?id=$bambuHandy',
                    ),
                  );
                }
              },
            ),
            _AppTile(
              key: const ValueKey('print-app-makerworld'),
              emoji: '🌍',
              label: 'MakerWorld',
              onTap: () => Links.open(Uri.parse('https://makerworld.com')),
            ),
            _AppTile(
              key: const ValueKey('print-app-printables'),
              emoji: '🧱',
              label: 'Printables',
              onTap: () => Links.open(Uri.parse('https://www.printables.com')),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _printerMode(
    BuildContext context,
    TaskStore store,
    PrintData d,
  ) => [
    for (final p in d.printers)
      PrintedPart(
        key: ValueKey('print-printer-card-${p.id}'),
        tape: true,
        child: PrinterDial(listId: listId, printer: p),
      ),
    Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _Btn(
          d.printers.isEmpty ? '+ Link your printer' : '+ Another printer',
          key: const ValueKey('print-add-printer'),
          filled: true,
          onTap: () => openPrinterSetup(context, listId),
        ),
      ),
    ),
    PrintedPart(
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 4),
      child: HobbyKitPanel(
        listId: listId,
        kit: HobbyKit('printer', [printingKit.modes.last]),
      ),
    ),
  ];
}

String _kg(int g) => g >= 1000 ? '${(g / 1000).toStringAsFixed(1)} kg' : '$g g';

Future<void> _buy(BuildContext context, TaskStore store, List<Spool> s) async {
  final listId = _panelHomeOf(context);
  for (final x in s) {
    await ShoppingList.of(store).add(
      '${x.brand} ${x.type} ${x.name} filament',
      ref: listId == null ? null : supplyRef(listId, SupplyRole.materials),
    );
  }
  if (context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          s.length == 1
              ? '${s.first.name} added to Shopping'
              : '${s.length} spools added to Shopping',
        ),
      ),
    );
  }
}

int? _panelHomeOf(BuildContext context) =>
    context.findAncestorWidgetOfExactType<PrintPanel>()?.listId ??
    context.findAncestorWidgetOfExactType<PrintPage>()?.listId;

class _NeedRow extends StatelessWidget {
  const _NeedRow({
    super.key,
    required this.color,
    required this.title,
    required this.sub,
    required this.action,
    required this.onTap,
  });
  final Color color;
  final String title;
  final String sub;
  final String action;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        SizedBox(
          width: 28,
          height: 28,
          child: SpoolIcon(color: color, left: 0.15),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: printInk,
                  fontSize: 13.5,
                ),
              ),
              Text(sub, style: _monoSmall()),
            ],
          ),
        ),
        _Btn('$action ›', onTap: onTap),
      ],
    ),
  );
}

class _AppTile extends StatelessWidget {
  const _AppTile({
    super.key,
    required this.emoji,
    required this.label,
    required this.onTap,
  });
  final String emoji;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: Container(
      width: 92,
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFDAD7D0)),
      ),
      child: Column(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 24)),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: printInk,
            ),
          ),
        ],
      ),
    ),
  );
}

// ── Print queue ──────────────────────────────────────────────────────

class _Queue extends StatelessWidget {
  const _Queue({required this.listId, required this.prints});
  final int listId;
  final List<PrintJob> prints;

  @override
  Widget build(BuildContext context) {
    if (prints.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(10),
        child: Text(
          'Nothing in the queue. + Print adds one: a link from MakerWorld '
          'or Printables, your own design, or just an idea.',
          style: _monoSmall(printInk),
        ),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (s, name) in printStages.indexed)
          Expanded(
            child: Column(
              children: [
                Text(
                  name.toUpperCase(),
                  style: _monoSmall().copyWith(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 6),
                for (final p in prints.where((p) => p.stage == s))
                  _Cutout(listId: listId, print: p),
              ],
            ),
          ),
      ],
    );
  }
}

class _Cutout extends StatelessWidget {
  const _Cutout({required this.listId, required this.print});
  final int listId;
  final PrintJob print;

  @override
  Widget build(BuildContext context) {
    final p = print;
    final now = p.stage == 3;
    final pic = p.picture;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 6),
      child: Material(
        color: p.done ? const Color(0xFFE4E2DD) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(
            color: now ? printOrange : const Color(0xFFD6D3CC),
            width: now ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('print-tile-${p.id}'),
          onTap: () =>
              Navigator.of(context).push(PrintPage.route(listId, p.id)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(
              children: [
                if (pic != null && File(pic).existsSync())
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Image.file(
                      File(pic),
                      width: 34,
                      height: 34,
                      fit: BoxFit.cover,
                      cacheWidth: 96,
                    ),
                  )
                else
                  Text(p.emoji, style: const TextStyle(fontSize: 22)),
                const SizedBox(height: 2),
                Text(
                  p.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: printInk,
                    height: 1.1,
                  ),
                ),
                if (p.grams > 0 || p.link != null)
                  Text(
                    p.grams > 0 ? '${p.grams} g' : 'link',
                    style: _monoSmall().copyWith(fontSize: 8.5),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// New print: from a link (MakerWorld, Printables…), a model file, or an
/// idea. Returns its id.
Future<String?> addPrint(BuildContext context, int listId) async {
  final store = StoreScope.read(context);
  final how = await chooseGaming(context, 'New print', const [
    '🔗 From a link (MakerWorld, Printables…)',
    '🧊 A model file on this phone',
    '💡 Just an idea',
  ]);
  if (how == null || !context.mounted) return null;
  FoundLink? link;
  String? file;
  var name = '';
  if (how == 0) {
    final clip = (await Clipboard.getData('text/plain'))?.text ?? '';
    if (!context.mounted) return null;
    final url = await askGaming(
      context,
      'Link to the design',
      hint: 'https://makerworld.com/…',
      initial: clip.startsWith('https://') ? clip.trim() : '',
      keyboard: TextInputType.url,
    );
    if (url == null || url.isEmpty) return null;
    link = designLink(url);
    if (link == null) {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('That doesn’t look like an https link')),
        );
      }
      return null;
    }
    name = link.title;
  } else if (how == 1) {
    file = await PrintFiles.pick();
    if (file == null) return null;
    name = file
        .split(RegExp(r'[\\/]'))
        .last
        .replaceAll(
          RegExp(r'\.(stl|3mf|obj|step|stp)$', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'[-_]+'), ' ');
  }
  if (!context.mounted) return null;
  final n = await askGaming(
    context,
    'Name',
    initial: name,
    hint: 'Articulated dragon',
  );
  if (n == null || n.isEmpty) return null;
  final p = PrintJob(
    id: _id(),
    name: n,
    emoji: _emojiFor(n),
    stage: how == 2 ? 0 : 1,
    link: link,
    file: file,
    log: [PrintLog(store.now, '💡 Added')],
  );
  await savePrint(store, listId, printOf(store, listId).putPrint(p));
  return p.id;
}

String _emojiFor(String name) {
  final n = name.toLowerCase();
  for (final (words, e) in const [
    (['dragon', 'dino'], '🐉'),
    (['plant', 'pot', 'vase', 'planter'], '🪴'),
    (['dice', 'd20'], '🎲'),
    (['hook', 'hanger', 'mount', 'bracket'], '🪝'),
    (['box', 'bin', 'case', 'organizer'], '📦'),
    (['clip', 'clamp'], '📎'),
    (['bear', 'toy', 'figure', 'fidget'], '🧸'),
    (['controller', 'stand', 'holder', 'dock'], '🎮'),
    (['gear', 'part', 'knob', 'spare'], '⚙️'),
  ]) {
    if (words.any(n.contains)) return e;
  }
  return '🧩';
}

/// Picks a model file (swappable in tests). Copies it into the app's
/// own folder; nothing is uploaded.
class PrintFiles {
  static Future<String?> Function() pick = _pick;
  static const _channel = MethodChannel('calm_tasks/files');

  static Future<String?> _pick() async {
    final r = await FilePicker.pickFiles(dialogTitle: 'Choose a model file');
    final from = r.isEmpty ? null : r.first.path;
    if (from == null) return null;
    final name = from.split(RegExp(r'[\\/]')).last;
    if (!RegExp(
      r'\.(stl|3mf|obj|step|stp)$',
      caseSensitive: false,
    ).hasMatch(name)) {
      return null;
    }
    String? d;
    try {
      d = await _channel.invokeMethod<String>('filesDir');
    } on MissingPluginException {
      d = null;
    } on PlatformException {
      d = null;
    }
    final dir = Directory('${d ?? Directory.systemTemp.path}/print_models');
    await dir.create(recursive: true);
    final to = '${dir.path}/${DateTime.now().millisecondsSinceEpoch}_$name';
    await File(from).copy(to);
    return to;
  }
}

// ── A print ──────────────────────────────────────────────────────────

class PrintPage extends StatefulWidget {
  const PrintPage({super.key, required this.listId, required this.printId});
  final int listId;
  final String printId;

  static Route<void> route(int listId, String id) => MaterialPageRoute(
    builder: (_) => PrintPage(listId: listId, printId: id),
  );

  @override
  State<PrintPage> createState() => _PrintPageState();
}

class _PrintPageState extends State<PrintPage> {
  TaskStore get _store => StoreScope.read(context);
  PrintData get _d => printOf(_store, widget.listId);

  Future<void> _save(PrintJob p) =>
      savePrint(_store, widget.listId, _d.putPrint(p));

  Future<void> _stage(PrintJob p, int s) async {
    final store = _store;
    var d = _d.putPrint(moveStage(p, s, store.now));
    String? used;
    if (s == printStages.length - 1 && !p.done) {
      final before = d;
      d = useFilament(d, d.print(p.id)!);
      final names = [
        for (final id in p.spools)
          if (before.spool(id) case final x?) x.name,
      ];
      if (names.isNotEmpty) used = '${p.grams} g off ${names.join(' + ')}';
    }
    await savePrint(store, widget.listId, d);
    if (!mounted) return;
    HapticFeedback.lightImpact();
    if (used != null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(key: const ValueKey('print-used'), content: Text('✅ $used')),
      );
    }
  }

  Future<void> _photo(PrintJob p) async {
    final f = await ClayPhotos.pick(context);
    if (f == null) return;
    await _save(
      p.copyWith(
        photos: {
          ...p.photos,
          p.stage: [...?p.photos[p.stage], f],
        },
        log: [
          ...p.log,
          PrintLog(_store.now, '📷 ${_cap(printStages[p.stage])}', photo: f),
        ],
      ),
    );
  }

  Future<void> _failed(PrintJob p) async {
    final what = await askGaming(
      context,
      'What happened?',
      hint: 'Spaghetti at layer 88, came off the plate…',
      multiline: true,
    );
    if (what == null || what.isEmpty || !mounted) return;
    final fix = await askGaming(
      context,
      'What will you try? (optional)',
      hint: 'Wash the plate, glue stick, brim…',
      multiline: true,
    );
    if (!mounted) return;
    String? photo;
    final snap = await chooseGaming(context, 'Add a photo of it?', const [
      '📷 Yes',
      'Not now',
    ]);
    if (snap == 0 && mounted) photo = await ClayPhotos.pick(context);
    await _save(
      p.copyWith(
        fails: [
          ...p.fails,
          PrintFail(what, fix: fix ?? ''),
        ],
        log: [
          ...p.log,
          PrintLog(_store.now, '⚠️ $what', photo: photo),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final d = printOf(store, widget.listId);
    final p = d.print(widget.printId);
    if (p == null) {
      return const Scaffold(body: Center(child: Text('This print is gone.')));
    }
    return Scaffold(
      backgroundColor: plate,
      appBar: AppBar(
        backgroundColor: plate,
        foregroundColor: Colors.white,
        title: Text(p.name),
        actions: [
          IconButton(
            key: const ValueKey('print-delete'),
            tooltip: 'Delete print',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final nav = Navigator.of(context);
              await savePrint(
                store,
                widget.listId,
                d.copyWith(prints: [...d.prints.where((x) => x.id != p.id)]),
              );
              nav.pop();
            },
          ),
        ],
      ),
      body: CustomPaint(
        painter: const PlatePainter(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 24, 12, 40),
          children: [
            PrintedPart(
              tape: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    key: const ValueKey('print-rename'),
                    onTap: () async {
                      final n = await askGaming(
                        context,
                        'Rename',
                        initial: p.name,
                      );
                      if (n != null && n.isNotEmpty) {
                        await _save(p.copyWith(name: n));
                      }
                    },
                    child: Text(
                      '${p.emoji} ${p.name.toUpperCase()}',
                      style: const TextStyle(
                        fontFamily: _head,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: printInk,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (p.link != null) '🔗 ${Uri.parse(p.link!.url).host}',
                      if (p.file != null)
                        '🧊 ${p.file!.split(RegExp(r'[\\/]')).last}',
                      if (p.grams > 0) '${p.grams} g',
                      if (p.minutes > 0) timeLeft(p.minutes),
                    ].join(' · '),
                    style: _monoSmall(),
                  ),
                  const SizedBox(height: 12),
                  _StageTrack(stage: p.stage, onTap: (s) => _stage(p, s)),
                ],
              ),
            ),
            const _Label('SETTINGS'),
            PrintedPart(child: _settings(context, d, p)),
            const _Label('PROGRESS'),
            PrintedPart(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final l in p.log.reversed)
                    _LogRow(
                      key: ValueKey('print-log-${l.at.millisecondsSinceEpoch}'),
                      log: l,
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _Btn(
                        '📷 Photo',
                        key: const ValueKey('print-photo'),
                        onTap: () => _photo(p),
                      ),
                      _Btn(
                        '⚠️ It failed',
                        key: const ValueKey('print-failed'),
                        onTap: () => _failed(p),
                      ),
                      _Btn(
                        '📝 Note',
                        key: const ValueKey('print-note'),
                        onTap: () async {
                          final n = await askGaming(
                            context,
                            'Notes',
                            initial: p.notes,
                            multiline: true,
                          );
                          if (n != null) await _save(p.copyWith(notes: n));
                        },
                      ),
                    ],
                  ),
                  if (p.notes.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(p.notes, style: const TextStyle(color: printInk)),
                  ],
                ],
              ),
            ),
            if (p.fails.isNotEmpty ||
                d.prints.any((x) => x.fails.isNotEmpty)) ...[
              const _Label('FAILS & FIXES'),
              PrintedPart(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final x in d.prints)
                      for (final f in x.fails)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: x.id == p.id ? '⚠️ ' : '${x.emoji} ',
                                ),
                                TextSpan(
                                  text: f.what,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (f.fix.isNotEmpty)
                                  TextSpan(
                                    text: '\nfix: ${f.fix}',
                                    style: _monoSmall(),
                                  ),
                              ],
                            ),
                            style: const TextStyle(color: printInk),
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _settings(BuildContext context, PrintData d, PrintJob p) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: _Num(
              key: const ValueKey('print-grams'),
              label: 'filament',
              value: p.grams > 0 ? '${p.grams} g' : 'add',
              onTap: () async {
                final v = await askGaming(
                  context,
                  'Filament (grams, from the slicer)',
                  initial: p.grams > 0 ? '${p.grams}' : '',
                  keyboard: TextInputType.number,
                );
                final g = int.tryParse(v ?? '');
                if (g != null) await _save(p.copyWith(grams: g));
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _Num(
              key: const ValueKey('print-minutes'),
              label: 'print time',
              value: p.minutes > 0 ? timeLeft(p.minutes) : 'add',
              onTap: () async {
                final v = await askGaming(
                  context,
                  'Print time (minutes)',
                  initial: p.minutes > 0 ? '${p.minutes}' : '',
                  keyboard: TextInputType.number,
                );
                final m = int.tryParse(v ?? '');
                if (m != null) await _save(p.copyWith(minutes: m));
              },
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Text('spools', style: _monoSmall()),
      const SizedBox(height: 4),
      if (d.spools.isEmpty)
        Text(
          'Add spools to the Filament Stash first.',
          style: _monoSmall(printInk),
        )
      else
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in d.spools)
              FilterChip(
                key: ValueKey('print-spool-${s.id}'),
                avatar: CircleAvatar(
                  backgroundColor: Color(s.color),
                  radius: 7,
                ),
                label: Text('${s.name} · ${s.grams} g'),
                selected: p.spools.contains(s.id),
                onSelected: (on) => _save(
                  p.copyWith(
                    spools: on
                        ? [...p.spools, s.id]
                        : [...p.spools.where((x) => x != s.id)],
                  ),
                ),
              ),
          ],
        ),
      if (d.printers.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text('printer', style: _monoSmall()),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          children: [
            for (final pr in d.printers)
              ChoiceChip(
                key: ValueKey('print-printer-${pr.id}'),
                label: Text(pr.name),
                selected: p.printer == pr.id,
                onSelected: (on) =>
                    _save(p.copyWith(printer: () => on ? pr.id : null)),
              ),
          ],
        ),
      ],
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (p.link != null)
            _Btn(
              '🔗 Open the design',
              key: const ValueKey('print-open-link'),
              onTap: () => Links.open(Uri.parse(p.link!.url)),
            )
          else
            _Btn(
              '🔗 Add a link',
              key: const ValueKey('print-add-link'),
              onTap: () async {
                final u = await askGaming(
                  context,
                  'Link to the design',
                  hint: 'https://www.printables.com/…',
                  keyboard: TextInputType.url,
                );
                final l = u == null ? null : designLink(u);
                if (l != null) await _save(p.copyWith(link: () => l));
              },
            ),
          if (p.file != null || p.link != null)
            _Btn(
              p.file != null ? '🖥️ Send to PC' : '🖥️ Open on PC',
              key: const ValueKey('print-send-pc'),
              filled: true,
              onTap: () => sendToPc(context, widget.listId, p),
            ),
          _Btn(
            '📱 Open Bambu Handy',
            key: const ValueKey('print-handy'),
            onTap: () => PhoneApps.open(bambuHandy),
          ),
        ],
      ),
    ],
  );
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

class _Num extends StatelessWidget {
  const _Num({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });
  final String label;
  final String value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFEAE7E0),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 15,
              color: printInk,
            ),
          ),
          Text(label, style: _monoSmall()),
        ],
      ),
    ),
  );
}

class _StageTrack extends StatelessWidget {
  const _StageTrack({required this.stage, required this.onTap});
  final int stage;
  final ValueChanged<int> onTap;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, s) in printStages.indexed)
        Expanded(
          child: InkWell(
            key: ValueKey('print-stage-$i'),
            onTap: () => onTap(i),
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeOutBack,
                  width: i == stage ? 22 : 14,
                  height: i == stage ? 22 : 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < stage
                        ? printInk
                        : i == stage
                        ? printOrange
                        : Colors.white,
                    border: Border.all(color: printInk, width: 1.4),
                  ),
                  alignment: Alignment.center,
                  child: i == stage
                      ? Text(
                          printStageEmoji[i],
                          style: const TextStyle(fontSize: 10),
                        )
                      : null,
                ),
                const SizedBox(height: 4),
                Text(
                  s,
                  style: _monoSmall(i == stage ? printOrange : printInk)
                      .copyWith(fontSize: 9.5),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _LogRow extends StatelessWidget {
  const _LogRow({super.key, required this.log});
  final PrintLog log;
  @override
  Widget build(BuildContext context) {
    final l = log;
    final t = TimeOfDay.fromDateTime(l.at).format(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 9,
            height: 9,
            margin: const EdgeInsets.only(top: 5, right: 8),
            decoration: const BoxDecoration(
              color: printInk,
              shape: BoxShape.circle,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: l.text,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(
                        text: '  ${l.at.month}/${l.at.day} $t',
                        style: _monoSmall(),
                      ),
                    ],
                  ),
                  style: const TextStyle(color: printInk, fontSize: 13),
                ),
                if (l.photo != null && File(l.photo!).existsSync())
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Image.file(
                        File(l.photo!),
                        height: 90,
                        fit: BoxFit.cover,
                        cacheHeight: 240,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Filament Stash ───────────────────────────────────────────────────

/// A spool seen from the side: the filament ring is as thick as what's
/// left.
class SpoolIcon extends StatelessWidget {
  const SpoolIcon({
    super.key,
    required this.color,
    required this.left,
    this.low = false,
  });
  final Color color;
  final double left;
  final bool low;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: left),
    duration: const Duration(milliseconds: 700),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => CustomPaint(painter: _SpoolPainter(color, v, low)),
  );
}

class _SpoolPainter extends CustomPainter {
  _SpoolPainter(this.color, this.left, this.low);
  final Color color;
  final double left;
  final bool low;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    // Flange.
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF2E3136));
    if (low) {
      canvas.drawCircle(
        c,
        r - 1,
        Paint()
          ..color = printOrange
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
    }
    final core = r * 0.38;
    final outer = core + (r * 0.86 - core) * left.clamp(0.04, 1);
    canvas.drawCircle(c, outer, Paint()..color = color);
    // Wound lines.
    final line = Paint()
      ..color = Colors.black.withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;
    for (var x = core + 2; x < outer; x += 2.2) {
      canvas.drawCircle(c, x, line);
    }
    canvas.drawCircle(c, core, Paint()..color = const Color(0xFFE9E6DF));
    canvas.drawCircle(c, core * 0.45, Paint()..color = const Color(0xFF2E3136));
    // Shine.
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: outer - 1.5),
      -2.6,
      0.9,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(_SpoolPainter o) =>
      o.color != color || o.left != left || o.low != low;
}

class FilamentStash extends StatefulWidget {
  const FilamentStash({super.key, required this.listId});
  final int listId;
  @override
  State<FilamentStash> createState() => _FilamentStashState();
}

class _FilamentStashState extends State<FilamentStash> {
  String? _type;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final d = printOf(store, widget.listId);
    final types = <String>{
      for (final t in filamentTypes)
        if (d.spools.any((s) => s.type == t)) t,
      for (final s in d.spools)
        if (!filamentTypes.contains(s.type)) s.type,
    }.toList();
    final shown = [
      for (final s in d.spools)
        if (_type == null || s.type == _type) s,
    ];
    final low = d.lowSpools;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (types.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final t in [null, ...types])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      key: ValueKey('print-type-${t ?? 'all'}'),
                      label: Text(t ?? 'All'),
                      selected: _type == t,
                      onSelected: (_) => setState(() => _type = t),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final s in shown)
              InkWell(
                key: ValueKey('print-spool-tile-${s.id}'),
                onTap: () => openSpool(context, widget.listId, s),
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 58,
                  child: Column(
                    children: [
                      SizedBox(
                        width: 50,
                        height: 50,
                        child: SpoolIcon(
                          color: Color(s.color),
                          left: s.left,
                          low: s.low || s.empty,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        s.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: printInk,
                        ),
                      ),
                      Text(
                        '${s.grams} g',
                        key: ValueKey('print-spool-grams-${s.id}'),
                        style: _monoSmall(
                          s.low || s.empty
                              ? printOrange
                              : const Color(0xFF6B6E74),
                        ).copyWith(fontSize: 9.5),
                      ),
                    ],
                  ),
                ),
              ),
            InkWell(
              key: const ValueKey('print-add-spool'),
              onTap: () => addSpool(context, widget.listId),
              borderRadius: BorderRadius.circular(25),
              child: Container(
                width: 50,
                height: 50,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFFB9B5AC),
                    width: 1.4,
                  ),
                ),
                child: const Icon(Icons.add, color: printInk),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                '${_kg(d.gramsLeft)} in all · ${low.length} low · grams come '
                'off by themselves when a print is done',
                style: _monoSmall(),
              ),
            ),
            if (low.isNotEmpty)
              _Btn(
                'buy low ›',
                key: const ValueKey('print-buy-low'),
                onTap: () => _buy(context, store, low),
              ),
          ],
        ),
      ],
    );
  }
}

Future<void> addSpool(BuildContext context, int listId) async {
  final store = StoreScope.read(context);
  final ci = await chooseGaming(context, 'Color', [
    for (final (n, _) in spoolPresets) n,
    'Another color…',
  ]);
  if (ci == null || !context.mounted) return;
  var name = ci < spoolPresets.length ? spoolPresets[ci].$1 : '';
  var color = ci < spoolPresets.length ? spoolPresets[ci].$2 : 0xFF9E9E9E;
  if (ci >= spoolPresets.length) {
    final n = await askGaming(context, 'Color name', hint: 'Jade white');
    if (n == null || n.isEmpty || !context.mounted) return;
    name = n;
    final ni = await chooseGaming(context, 'Closest to', [
      for (final (n, _) in filamentColors) n,
    ]);
    if (ni != null) color = filamentColors[ni].$2;
  }
  if (!context.mounted) return;
  final ti = await chooseGaming(context, 'Type', filamentTypes);
  if (ti == null) return;
  final d = printOf(store, listId);
  await savePrint(
    store,
    listId,
    d.putSpool(
      Spool(id: _id(), name: name, color: color, type: filamentTypes[ti]),
    ),
  );
}

Future<void> openSpool(BuildContext context, int listId, Spool spool) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (s) {
        final store = StoreScope.of(s);
        final sp = printOf(store, listId).spool(spool.id);
        if (sp == null) return const SizedBox(height: 80);
        Future<void> put(Spool n) =>
            savePrint(store, listId, printOf(store, listId).putSpool(n));
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 56,
                      height: 56,
                      child: SpoolIcon(
                        color: Color(sp.color),
                        left: sp.left,
                        low: sp.low,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${sp.brand} ${sp.type} · ${sp.name}',
                            style: Theme.of(s).textTheme.titleMedium,
                          ),
                          Text(
                            '${sp.grams} g of ${sp.full} g left'
                            '${sp.low ? ' · low' : ''}',
                            key: const ValueKey('spool-grams'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final g in const [-100, -25, 25, 100])
                      OutlinedButton(
                        key: ValueKey('spool-$g'),
                        onPressed: () => put(
                          sp.copyWith(grams: (sp.grams + g).clamp(0, sp.full)),
                        ),
                        child: Text(g > 0 ? '+$g g' : '$g g'),
                      ),
                    OutlinedButton(
                      key: const ValueKey('spool-weigh'),
                      onPressed: () async {
                        final v = await askGaming(
                          s,
                          'Grams left (weigh it, minus ~250 g for the spool)',
                          initial: '${sp.grams}',
                          keyboard: TextInputType.number,
                        );
                        final g = int.tryParse(v ?? '');
                        if (g != null) await put(sp.copyWith(grams: g));
                      },
                      child: const Text('Set grams'),
                    ),
                    OutlinedButton(
                      key: const ValueKey('spool-full'),
                      onPressed: () => put(sp.copyWith(grams: sp.full)),
                      child: const Text('New spool'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    TextButton.icon(
                      key: const ValueKey('spool-buy'),
                      onPressed: () => _buy(context, store, [sp]),
                      icon: const Icon(Icons.shopping_cart_outlined),
                      label: const Text('Add to Shopping'),
                    ),

                    TextButton(
                      key: const ValueKey('spool-delete'),
                      onPressed: () async {
                        final d = printOf(store, listId);
                        Navigator.pop(s);
                        await savePrint(
                          store,
                          listId,
                          d.copyWith(
                            spools: [...d.spools.where((x) => x.id != sp.id)],
                          ),
                        );
                      },
                      child: const Text('Remove'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

// ── Printers ─────────────────────────────────────────────────────────

/// A printer's live dial: a ring that fills with the print (a nozzle
/// runs around it while it prints), time left, layer, temps and AMS.
class PrinterDial extends StatefulWidget {
  const PrinterDial({
    super.key,
    required this.listId,
    required this.printer,
    this.compact = false,
  });
  final int listId;
  final PrinterInfo printer;
  final bool compact;
  @override
  State<PrinterDial> createState() => _PrinterDialState();
}

class _PrinterDialState extends State<PrinterDial>
    with SingleTickerProviderStateMixin {
  PrinterLink? _link;
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_link == null && widget.printer.linked) {
      _link = PrinterLink.watch(StoreScope.read(context), widget.printer);
      _link!.status.addListener(_motion);
    }
    _motion();
  }

  void _motion() {
    final on =
        (_link?.status.value.printing ?? false) &&
        !_still &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (on && !_spin.isAnimating) {
      _spin.repeat();
    } else if (!on && _spin.isAnimating) {
      _spin.stop();
    }
  }

  @override
  void dispose() {
    _link?.status.removeListener(_motion);
    _link?.release();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.printer;
    final link = _link;
    if (link == null) {
      return _offline(context, p, 'Not linked yet');
    }
    return ListenableBuilder(
      listenable: Listenable.merge([link.status, link.problem]),
      builder: (context, _) {
        final s = link.status.value;
        if (!s.online) {
          return _offline(
            context,
            p,
            link.problem.value ?? 'Looking for it on your Wi-Fi…',
          );
        }
        return _live(context, p, s);
      },
    );
  }

  Widget _offline(BuildContext context, PrinterInfo p, String why) => Row(
    children: [
      const SizedBox(
        width: 54,
        height: 54,
        child: Center(child: Text('🖨️', style: TextStyle(fontSize: 26))),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${p.name} · ${p.model}',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: printInk,
              ),
            ),
            Text(why, key: ValueKey('print-why-${p.id}'), style: _monoSmall()),
          ],
        ),
      ),
      _Btn(
        'Set up',
        key: ValueKey('print-setup-${p.id}'),
        onTap: () => openPrinterSetup(context, widget.listId, p),
      ),
    ],
  );

  Widget _live(BuildContext context, PrinterInfo p, PrinterStatus s) {
    final size = widget.compact ? 76.0 : 104.0;
    final ams = s.ams;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: size,
              height: size,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: s.percent / 100),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, v, child) => AnimatedBuilder(
                  animation: _spin,
                  builder: (_, child) => CustomPaint(
                    painter: _DialPainter(
                      v,
                      s.printing ? _spin.value : -1,
                      s.state == 'FAILED' || s.error != 0,
                    ),
                    child: child,
                  ),
                  child: child,
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        s.printing || s.state == 'PAUSE'
                            ? timeLeft(s.minutesLeft)
                            : '${s.percent}%',
                        key: ValueKey('print-left-${p.id}'),
                        style: TextStyle(
                          fontFamily: _head,
                          fontWeight: FontWeight.w700,
                          fontSize: widget.compact ? 13 : 17,
                          color: printInk,
                        ),
                      ),
                      Text(
                        s.printing ? 'left' : s.label.toLowerCase(),
                        style: _monoSmall().copyWith(fontSize: 9),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${s.label} · ${p.name}',
                    key: ValueKey('print-state-${p.id}'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color: printInk,
                    ),
                  ),
                  if (s.job.isNotEmpty)
                    Text(
                      s.job,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: printInk, fontSize: 13),
                    ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (s.layers > 0) 'layer ${s.layer}/${s.layers}',
                      '${s.percent}%',
                      '${s.nozzle.round()}° / ${s.bed.round()}°',
                      if (!widget.compact && s.chamber > 0)
                        'chamber ${s.chamber.round()}°',
                    ].join(' · '),
                    key: ValueKey('print-nums-${p.id}'),
                    style: _monoSmall(),
                  ),
                  if (s.printing && s.minutesLeft > 0)
                    Text(
                      'done at ${TimeOfDay.fromDateTime(DateTime.now().add(Duration(minutes: s.minutesLeft))).format(context)}',
                      style: _monoSmall(),
                    ),
                  if (s.error != 0)
                    Text(
                      '⚠️ The printer reports a problem: check Bambu Handy',
                      style: _monoSmall(printOrange),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (ams.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            key: ValueKey('print-ams-${p.id}'),
            children: [
              Text('AMS ', style: _monoSmall()),
              for (final a in ams)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Tooltip(
                    message: a.empty
                        ? 'Empty'
                        : '${a.type}${a.remain >= 0 ? ' · ${a.remain}%' : ''}',
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: a.empty
                            ? Colors.transparent
                            : Color(a.color ?? 0xFF9E9E9E),
                        border: Border.all(
                          color: s.trayNow == a.unit * 4 + a.slot
                              ? printOrange
                              : const Color(0xFFB9B5AC),
                          width: s.trayNow == a.unit * 4 + a.slot ? 3 : 1.2,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (!widget.compact) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text('Read only · on your Wi-Fi', style: _monoSmall()),
              ),
              TextButton(
                key: ValueKey('print-setup-${p.id}'),
                onPressed: () => openPrinterSetup(context, widget.listId, p),
                child: const Text('Settings'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter(this.v, this.nozzle, this.bad);
  final double v;

  /// 0–1 around the ring while printing; −1 = still.
  final double nozzle;
  final bool bad;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 5;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = const Color(0xFFE2DFD8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8,
    );
    // Layered ring: thin bands like layer lines.
    final arc = Paint()
      ..color = bad ? const Color(0xFFD3262E) : printOrange
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 8;
    if (v > 0) canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * v, false, arc);
    final band = Paint()
      ..color = Colors.white.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (final d in const [-2.5, 0.0, 2.5]) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r + d),
        -math.pi / 2,
        math.pi * 2 * v,
        false,
        band,
      );
    }
    if (nozzle >= 0) {
      // The nozzle runs along the edge of the print.
      final a = -math.pi / 2 + math.pi * 2 * v;
      final wob = math.sin(nozzle * math.pi * 2) * 0.08;
      final o = c + Offset(math.cos(a + wob), math.sin(a + wob)) * r;
      canvas.drawRect(
        Rect.fromCenter(center: o.translate(0, -8), width: 9, height: 7),
        Paint()..color = printInk,
      );
      canvas.drawPath(
        Path()
          ..moveTo(o.dx - 3, o.dy - 4.5)
          ..lineTo(o.dx + 3, o.dy - 4.5)
          ..lineTo(o.dx, o.dy - 1)
          ..close(),
        Paint()..color = printInk,
      );
    }
  }

  @override
  bool shouldRepaint(_DialPainter o) =>
      o.v != v || o.nozzle != nozzle || o.bad != bad;
}

/// Link a printer (or change one): its address and serial from the
/// printer's screen, and its access code, kept encrypted on this phone.
Future<void> openPrinterSetup(
  BuildContext context,
  int listId, [
  PrinterInfo? printer,
]) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (s) => _PrinterSetup(listId: listId, printer: printer),
);

class _PrinterSetup extends StatefulWidget {
  const _PrinterSetup({required this.listId, this.printer});
  final int listId;
  final PrinterInfo? printer;
  @override
  State<_PrinterSetup> createState() => _PrinterSetupState();
}

class _PrinterSetupState extends State<_PrinterSetup> {
  late final _name = TextEditingController(
    text: widget.printer?.name ?? _defaultName(),
  );
  late final _host = TextEditingController(text: widget.printer?.host ?? '');
  late final _serial = TextEditingController(
    text: widget.printer?.serial ?? '',
  );
  final _code = TextEditingController();
  late String _model = widget.printer?.model ?? 'P1S';
  String? _error;
  bool _saving = false;

  String _defaultName() {
    final d = printOf(StoreScope.read(context), widget.listId);
    return d.printers.isEmpty ? 'P1S' : 'P1S #${d.printers.length + 1}';
  }

  @override
  void dispose() {
    _name.dispose();
    _host.dispose();
    _serial.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final store = StoreScope.read(context);
    final host = _host.text.trim();
    final serial = _serial.text.trim().toUpperCase();
    final code = _code.text.trim();
    final has =
        widget.printer != null &&
        SealedKey(widget.printer!.codePref).has(store);
    if (!isLanHost(host)) {
      setState(
        () => _error =
            'Use the IP address on the printer’s screen, '
            'like 192.168.1.40.',
      );
      return;
    }
    if (!isSerial(serial)) {
      setState(
        () => _error =
            'The serial number is letters and digits '
            '(Settings › Device on the printer).',
      );
      return;
    }
    if (code.isEmpty && !has) {
      setState(
        () => _error =
            'Add the access code (Settings › Network on the '
            'printer).',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final p =
        (widget.printer ?? PrinterInfo(id: _id(), name: _name.text.trim()))
            .copyWith(
              name: _name.text.trim().isEmpty ? _model : _name.text.trim(),
              model: _model,
              host: host,
              serial: serial,
            );
    final nav = Navigator.of(context);
    if (code.isNotEmpty) {
      final ok = await PrinterLink.saveCode(store, p, code);
      if (!ok) {
        setState(() {
          _saving = false;
          _error =
              'This phone couldn’t lock the code away safely, so it '
              'wasn’t saved.';
        });
        return;
      }
    }
    await savePrint(
      store,
      widget.listId,
      printOf(store, widget.listId).putPrinter(p),
    );
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.printer;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                p == null ? 'Link your printer' : 'Printer settings',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              const Text(
                'Calm Tasks only reads the printer’s status over your own '
                'Wi-Fi: it never starts, stops or changes a print, and the '
                'printer stays on Bambu’s cloud and Handy as it is. The '
                'access code is kept encrypted on this phone.',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                children: [
                  for (final m in const ['P1S', 'P1P', 'X1C', 'A1', 'A1 mini'])
                    ChoiceChip(
                      key: ValueKey('print-model-$m'),
                      label: Text(m),
                      selected: _model == m,
                      onSelected: (_) => setState(() => _model = m),
                    ),
                ],
              ),
              TextField(
                key: const ValueKey('print-setup-name'),
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              TextField(
                key: const ValueKey('print-setup-host'),
                controller: _host,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'IP address',
                  helperText: 'On the printer: Settings › Network › IP',
                ),
              ),
              TextField(
                key: const ValueKey('print-setup-serial'),
                controller: _serial,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Serial number',
                  helperText: 'Settings › Device, or the sticker on the back',
                ),
              ),
              TextField(
                key: const ValueKey('print-setup-code'),
                controller: _code,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'Access code',
                  helperText:
                      p != null &&
                          SealedKey(p.codePref).has(StoreScope.of(context))
                      ? 'Saved · type a new one to change it'
                      : 'Settings › Network › Access code (8 characters)',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  key: const ValueKey('print-setup-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton(
                key: const ValueKey('print-setup-save'),
                onPressed: _saving ? null : _save,
                child: Text(p == null ? 'Link it' : 'Save'),
              ),
              if (p != null)
                TextButton(
                  key: const ValueKey('print-setup-remove'),
                  onPressed: () async {
                    final store = StoreScope.read(context);
                    final nav = Navigator.of(context);
                    await SealedKey(p.codePref).clear(store);
                    await store.setPref('print.pin.${p.id}', '');
                    final d = printOf(store, widget.listId);
                    await savePrint(
                      store,
                      widget.listId,
                      d.copyWith(
                        printers: [...d.printers.where((x) => x.id != p.id)],
                      ),
                    );
                    nav.pop();
                  },
                  child: const Text('Remove this printer'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Through the PC (cc 16) ───────────────────────────────────────────

/// Your PCs with Calm Companion paired (from every Gaming page).
List<Device> pairedPcs(TaskStore store) {
  final seen = <String>{};
  return [
    for (final l in store.index.lists)
      if (showsGaming(store, l.id) && panelHome(store, l.id) == l.id)
        for (final d in gamingOf(store, l.id).devices)
          if (d.companion != null && seen.add(d.id)) d,
  ];
}

/// How a print reaches the PC (swappable in tests).
class PcSend {
  static Future<(int, Map<String, Object?>?)?> Function(
    CompanionLink link,
    String path,
    List<int> body, {
    String contentType,
  })
  post = postCompanion;

  static Future<List<int>?> Function(String path) read = (p) async {
    try {
      return await File(p).readAsBytes();
    } catch (_) {
      return null;
    }
  };
}

/// Sends [p]'s model to a PC, where it opens in Bambu Studio (pick the
/// printer there), or opens its MakerWorld / Printables link in the PC's
/// browser.
Future<void> sendToPc(BuildContext context, int listId, PrintJob p) async {
  final store = StoreScope.read(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final pcs = pairedPcs(store);
  void say(String t) {
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(key: const ValueKey('print-pc-said'), content: Text(t)),
    );
  }

  if (pcs.isEmpty) {
    say(
      'Pair Calm Companion on your PC first (Gaming › the PC › Calm '
      'Companion), then send it.',
    );
    return;
  }
  var pc = pcs.first;
  if (pcs.length > 1) {
    final i = await chooseGaming(context, 'Send to which PC?', [
      for (final d in pcs) d.name,
    ]);
    if (i == null) return;
    pc = pcs[i];
  }
  final link = pc.companion!;
  (int, Map<String, Object?>?)? r;
  if (p.file != null) {
    final bytes = await PcSend.read(p.file!);
    if (bytes == null) {
      say('The model file isn’t on this phone any more.');
      return;
    }
    say('Sending ${p.name} to ${pc.name}…');
    final name = Uri.encodeQueryComponent(
      p.file!.split(RegExp(r'[\\/]')).last.replaceFirst(RegExp(r'^\d+_'), ''),
    );
    r = await PcSend.post(link, '/v1/print/model?name=$name', bytes);
  } else {
    r = await PcSend.post(
      link,
      '/v1/print/link',
      utf8.encode(jsonEncode({'url': p.link!.url})),
      contentType: 'application/json',
    );
  }
  if (r == null) {
    say('${pc.name} didn’t answer. Is it on, with Calm Companion running?');
  } else if (r.$1 == 404) {
    say('Update Calm Companion on ${pc.name} to build 16 or later.');
  } else if (r.$1 == 400) {
    say('${r.$2?['error'] ?? 'The PC didn’t take that file.'}');
  } else if (r.$1 != 200) {
    say('${pc.name} said no (${r.$1}). Pair it again from its Gaming page.');
  } else if (r.$2?['ok'] != true) {
    say('${r.$2?['message'] ?? 'It didn’t open on ${pc.name}.'}');
  } else {
    say(
      p.file != null
          ? '🖥️ Open in Bambu Studio on ${pc.name}: pick a printer and print'
          : '🖥️ Opened on ${pc.name}: use Open in Bambu Studio there',
    );
    final d = printOf(store, listId);
    final now = d.print(p.id) ?? p;
    await savePrint(
      store,
      listId,
      d.putPrint(
        now.copyWith(
          log: [...now.log, PrintLog(store.now, '🖥️ Sent to ${pc.name}')],
        ),
      ),
    );
  }
}
