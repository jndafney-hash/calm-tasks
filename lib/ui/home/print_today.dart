import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/hobby_kit.dart' show printingKit;
import '../../core/models.dart';
import '../../core/print3d.dart';
import '../projects/hobby_kit_ui.dart';
import '../projects/print_ui.dart';
import '../projects/project_screen.dart';
import '../store_scope.dart';
import '../widgets/shortcut_dock.dart';
import 'ring_card.dart';

/// Build 381 (render r-cards-vibe-layout): 3D printing's Today card in the
/// vibe-code layout, on the build plate. One ring per print (filled with
/// its stages), then your printers; tap one for its panel. A printer's
/// live dial only connects while its panel is open.
class PrintTodayCard extends StatelessWidget {
  const PrintTodayCard({super.key, required this.area, this.projects});
  final TaskList area;
  final Widget? projects;

  static const look = RingCardLook(
    ink: printOrange,
    sub: Color(0xFFBEBEC4),
    label: Color(0xFFE6E6EA),
    track: Color(0xFF45484E),
    iconFill: Color(0xFF1C1D20),
    pickFill: Color(0x14FFFFFF),
    titleStyle: TextStyle(
      fontFamily: 'ChakraPetch',
      fontWeight: FontWeight.w700,
      fontSize: 24,
      letterSpacing: 0.6,
    ),
    summaryStyle: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10.5),
    ringLabelStyle: TextStyle(
      fontFamily: 'ChakraPetch',
      fontWeight: FontWeight.w600,
      fontSize: 11.5,
    ),
    ringSubStyle: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 9),
  );

  static const _stageColor = [
    Color(0xFF9AA0A8), // idea
    Color(0xFF7AA8FF), // model
    Color(0xFF7AA8FF), // sliced
    printOrange, // printing
    Color(0xFF6ED39A), // done
  ];

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final id = area.id;
    final d = printOf(store, id);
    final now = store.now;
    final going = [
      ...d.prints.where((p) => p.stage == 3),
      ...d.prints.where((p) => p.stage < 3).toList().reversed,
    ];
    final queued = d.prints.where((p) => p.stage > 0 && p.stage < 3).length;
    final low = d.lowSpools;
    final due = kitDataOf(store, id).dueNow(printingKit, now);
    final items = [
      for (final p in going)
        RingItem(
          id: p.id,
          label: p.name,
          sub: printStages[p.stage],
          fraction: p.stage == 0 ? 0 : (p.stage + 0.5) / printStages.length,
          color: _stageColor[p.stage.clamp(0, _stageColor.length - 1)],
          dashed: p.stage == 0,
          badge: p.stage == 3 ? printOrange : null,
          picture: _PrintPic(print: p),
          onOpen: () => Navigator.of(context).push(PrintPage.route(id, p.id)),
        ),
      for (final x in d.printers)
        RingItem(
          id: 'printer-${x.id}',
          label: x.name.isEmpty ? x.model : x.name,
          sub: x.linked ? 'live' : 'not linked',
          fraction: x.linked ? 1 : 0,
          color: const Color(0xFF6ED39A),
          dashed: !x.linked,
          picture: const ColoredBox(
            color: Color(0xFF34363B),
            child: Icon(Icons.print_rounded, color: Colors.white70, size: 20),
          ),
        ),
    ];
    final summary = [
      '// ${going.where((p) => p.stage == 3).length} printing',
      '$queued queued',
      if (low.isNotEmpty)
        '${low.length} spool${low.length == 1 ? '' : 's'} low',
      if (due.isNotEmpty) '${due.length} to clean',
    ].join(' · ');
    return KeyedSubtree(
      key: ValueKey('print-today-$id'),
      child: ProjectRingCard(
        areaId: id,
        prefix: 'print-ring',
        look: look,
        live: going.any((p) => p.stage == 3),
        background: const ColoredBox(
          color: plate,
          child: CustomPaint(painter: PlatePainter()),
        ),
        title: area.name.toUpperCase(),
        summary: summary,
        icon: const Icon(
          Icons.view_in_ar_rounded,
          color: printOrange,
          size: 28,
        ),
        items: items,
        trailing: AddRing(
          key: const ValueKey('print-today-add'),
          look: look,
          label: 'new',
          onTap: () => Navigator.of(context).push(ProjectScreen.route(id)),
        ),
        panel: (context, it) {
          final p = d.prints.where((p) => p.id == it.id).firstOrNull;
          if (p != null) return _PrintPanel(listId: id, print: p, data: d);
          final x = d.printers.firstWhere((x) => 'printer-${x.id}' == it.id);
          return _Part(
            child: x.linked
                ? PrinterDial(listId: id, printer: x, compact: true)
                : Text(
                    'Link ${x.name.isEmpty ? x.model : x.name} on the 3D '
                    'printing page to see it live here.',
                    style: const TextStyle(fontSize: 13, color: printInk),
                  ),
          );
        },
        footer: [
          if (low.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                '// filament low: '
                '${low.take(3).map((s) => '${s.name} ${s.grams} g').join(' · ')}',
                key: const ValueKey('print-today-low'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 10.5,
                  color: Color(0xFFFFB27A),
                ),
              ),
            ),
          if (projects != null) ...[_label('// PROJECTS'), projects!],
          _label('// APPS'),
          ShortcutDock(store: store, listId: id, onCard: true),
        ],
      ),
    );
  }
}

Widget _label(String t) => Padding(
  padding: const EdgeInsets.fromLTRB(2, 12, 0, 6),
  child: Text(
    t,
    style: const TextStyle(
      fontFamily: 'JetBrainsMono',
      fontWeight: FontWeight.w700,
      fontSize: 10.5,
      color: Color(0xFFBEBEC4),
    ),
  ),
);

/// A printed part: off-white with faint layer lines.
class _Part extends StatelessWidget {
  const _Part({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 6),
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
    decoration: BoxDecoration(
      color: partPaper,
      borderRadius: BorderRadius.circular(16),
    ),
    child: CustomPaint(painter: const _Layers(), child: child),
  );
}

class _Layers extends CustomPainter {
  const _Layers();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0x0F000000);
    for (var y = 3.0; y < size.height; y += 4) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(_Layers o) => false;
}

class _PrintPic extends StatelessWidget {
  const _PrintPic({required this.print});
  final PrintJob print;

  @override
  Widget build(BuildContext context) {
    final pic = print.picture;
    if (pic != null && File(pic).existsSync()) {
      return Image.file(
        File(pic),
        fit: BoxFit.cover,
        cacheWidth: 96,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    }
    return ColoredBox(
      color: partPaper,
      child: Center(
        child: Text(print.emoji, style: const TextStyle(fontSize: 18)),
      ),
    );
  }
}

class _PrintPanel extends StatelessWidget {
  const _PrintPanel({
    required this.listId,
    required this.print,
    required this.data,
  });
  final int listId;
  final PrintJob print;
  final PrintData data;

  @override
  Widget build(BuildContext context) {
    final p = print;
    final printer = data.printers.where((x) => x.id == p.printer).firstOrNull;
    final facts = [
      if (p.minutes > 0)
        p.minutes >= 60
            ? '${p.minutes ~/ 60}h ${p.minutes % 60}m'
            : '${p.minutes} min',
      if (p.grams > 0) '${p.grams} g',
      if (printer != null) printer.name.isEmpty ? printer.model : printer.name,
    ].join(' · ');
    return _Part(
      child: Column(
        key: ValueKey('print-today-panel-${p.id}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            p.name.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'ChakraPetch',
              fontWeight: FontWeight.w700,
              fontSize: 16,
              color: printOrange,
            ),
          ),
          const SizedBox(height: 6),
          // The stages as layers: the ones done are printed.
          Row(
            children: [
              for (final (i, s) in printStages.indexed) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: i <= p.stage ? 1 : 0),
                        duration: Duration(milliseconds: 300 + i * 120),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, _) => Container(
                          height: 6,
                          decoration: BoxDecoration(
                            color: Color.lerp(
                              const Color(0xFFDDD9D0),
                              printOrange,
                              v,
                            ),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        s,
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 8.5,
                          fontWeight: i == p.stage
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: i == p.stage
                              ? printInk
                              : const Color(0xFF8A8A90),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (facts.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              facts,
              style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 10.5,
                color: Color(0xFF6A6A70),
              ),
            ),
          ],
          if (p.stage == 3 && printer != null && printer.linked) ...[
            const SizedBox(height: 8),
            PrinterDial(listId: listId, printer: printer, compact: true),
          ],
          const SizedBox(height: 10),
          Material(
            color: printOrange,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              key: ValueKey('print-today-open-${p.id}'),
              borderRadius: BorderRadius.circular(14),
              onTap: () =>
                  Navigator.of(context).push(PrintPage.route(listId, p.id)),
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Center(
                  child: Text(
                    'OPEN PRINT ›',
                    style: TextStyle(
                      fontFamily: 'ChakraPetch',
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
