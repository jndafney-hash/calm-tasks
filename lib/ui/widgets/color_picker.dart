import 'package:material_ui/material_ui.dart';

import '../../core/palette.dart';

/// A grid of colors (families across, light to deep down) plus any
/// custom color. Used for lists, habits and categories.
class ColorPicker extends StatelessWidget {
  const ColorPicker({super.key, required this.color, required this.onChanged});

  final int color;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final inGrid = colorFamilies.any((f) => f.contains(color));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final cell = box.maxWidth / colorFamilies.length;
            final dot = (cell - 6).clamp(18.0, 34.0);
            return Column(
              children: [
                for (var tone = 0; tone < colorFamilies.first.length; tone++)
                  Row(
                    children: [
                      for (final fam in colorFamilies)
                        _Swatch(
                          color: fam[tone],
                          size: dot,
                          cell: cell,
                          selected: fam[tone] == color,
                          ring: scheme.onSurface,
                          onTap: () => onChanged(fam[tone]),
                        ),
                    ],
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            if (!inGrid) ...[
              _Swatch(
                color: color,
                size: 30,
                cell: 40,
                selected: true,
                ring: scheme.onSurface,
                onTap: () {},
              ),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: TextButton.icon(
                onPressed: () async {
                  final c = await showDialog<int>(
                    context: context,
                    builder: (_) => _CustomColorDialog(initial: color),
                  );
                  if (c != null) onChanged(c);
                },
                icon: const Icon(Icons.palette_outlined),
                label: Text(
                  inGrid ? 'Custom color' : 'Change custom color',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.size,
    required this.cell,
    required this.selected,
    required this.ring,
    required this.onTap,
  });

  final int color;
  final double size;
  final double cell;
  final bool selected;
  final Color ring;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: 'Color',
    child: InkResponse(
      onTap: onTap,
      radius: cell / 2 + 4,
      child: SizedBox(
        width: cell,
        height: cell,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: Color(color),
              shape: BoxShape.circle,
              border: selected ? Border.all(color: ring, width: 3) : null,
            ),
            child: selected
                ? Icon(
                    Icons.check_rounded,
                    size: size * 0.5,
                    color: Color(color).computeLuminance() > 0.5
                        ? Colors.black87
                        : Colors.white,
                  )
                : null,
          ),
        ),
      ),
    ),
  );
}

/// Hue, softness and lightness sliders with a live preview.
class _CustomColorDialog extends StatefulWidget {
  const _CustomColorDialog({required this.initial});
  final int initial;

  @override
  State<_CustomColorDialog> createState() => _CustomColorDialogState();
}

class _CustomColorDialogState extends State<_CustomColorDialog> {
  late HSLColor _hsl = HSLColor.fromColor(Color(widget.initial));

  @override
  Widget build(BuildContext context) {
    final c = _hsl.toColor();
    Widget slider(
      String label,
      double value,
      double max,
      ValueChanged<double> on, {
      List<Color>? track,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        if (track != null)
          Container(
            height: 10,
            margin: const EdgeInsets.fromLTRB(24, 6, 24, 0),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(5),
              gradient: LinearGradient(colors: track),
            ),
          ),
        Slider(value: value, max: max, activeColor: c, onChanged: on),
      ],
    );
    return AlertDialog(
      title: const Text('Custom color'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 64,
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          const SizedBox(height: 16),
          slider(
            'Color',
            _hsl.hue,
            359,
            (v) => setState(() => _hsl = _hsl.withHue(v)),
            track: [
              for (var h = 0; h <= 360; h += 30)
                HSLColor.fromAHSL(1, h.toDouble() % 360, 0.55, 0.6).toColor(),
            ],
          ),
          slider(
            'Soft ↔ Bright',
            _hsl.saturation,
            1,
            (v) => setState(() => _hsl = _hsl.withSaturation(v)),
          ),
          slider(
            'Deep ↔ Light',
            _hsl.lightness.clamp(0.15, 0.9),
            0.9,
            (v) =>
                setState(() => _hsl = _hsl.withLightness(v.clamp(0.15, 0.9))),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, c.toARGB32()),
          child: const Text('Use it'),
        ),
      ],
    );
  }
}

/// The color-wheel style dialog on its own (themes use it).
Future<int?> pickCustomColor(BuildContext context, int initial) =>
    showDialog<int>(
      context: context,
      builder: (_) => _CustomColorDialog(initial: initial),
    );
