import 'package:material_ui/material_ui.dart';

import '../../core/habit_log.dart';
import '../widgets/color_picker.dart';
import 'habit_style.dart';

export '../widgets/color_picker.dart';

/// Pieces shared by the habit and category editors.

InputDecoration boxedInput(ColorScheme scheme, String hint) => InputDecoration(
  hintText: hint,
  filled: true,
  fillColor: scheme.surfaceContainerLowest,
  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide.none,
  ),
);

Widget editorLabel(BuildContext context, String s, {Widget? trailing}) =>
    Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 0, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(s, style: Theme.of(context).textTheme.titleSmall),
          ),
          ?trailing,
        ],
      ),
    );

/// A rounded square that fills with [color] when selected.
class PickTile extends StatelessWidget {
  const PickTile({
    super.key,
    required this.selected,
    required this.color,
    required this.onTap,
    required this.child,
    this.label,
  });

  final bool selected;
  final Color color;
  final VoidCallback onTap;
  final Widget child;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: InkResponse(
      onTap: onTap,
      radius: 26,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? color : color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
        ),
        child: child,
      ),
    ),
  );
}

/// The icons most habits need, then every group behind "More icons".
class IconPicker extends StatefulWidget {
  const IconPicker({
    super.key,
    required this.icon,
    required this.color,
    required this.onChanged,
  });

  final int icon;
  final Color color;
  final ValueChanged<int> onChanged;

  @override
  State<IconPicker> createState() => _IconPickerState();
}

class _IconPickerState extends State<IconPicker> {
  var _all = false;

  static const _quick = 11;

  Widget _tile(int i) => PickTile(
    selected: i == widget.icon,
    color: widget.color,
    onTap: () => widget.onChanged(i),
    child: Icon(
      habitIcons[i],
      size: 22,
      color: i == widget.icon ? Colors.white : widget.color,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!_all) {
      final shown = [
        for (var i = 0; i < _quick; i++) i,
        if (widget.icon >= _quick && widget.icon < habitIcons.length)
          widget.icon,
      ];
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final i in shown) _tile(i),
          PickTile(
            selected: false,
            color: scheme.outline,
            label: 'More icons',
            onTap: () => setState(() => _all = true),
            child: Icon(Icons.more_horiz_rounded, color: scheme.onSurface),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (name, icons) in habitIconGroups) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 0, 8),
            child: Text(
              name,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final ic in icons)
                if (habitIcons.contains(ic)) _tile(habitIcons.indexOf(ic)),
            ],
          ),
        ],
        TextButton(
          onPressed: () => setState(() => _all = false),
          child: const Text('Fewer icons'),
        ),
      ],
    );
  }
}

IconData measureIcon(MeasureType t) => switch (t) {
  MeasureType.number => Icons.tag_rounded,
  MeasureType.distance => Icons.straighten_rounded,
  MeasureType.duration => Icons.timer_outlined,
  MeasureType.text => Icons.notes_rounded,
};

String measureTypeLabel(MeasureType t) => switch (t) {
  MeasureType.number => 'Number',
  MeasureType.distance => 'Distance',
  MeasureType.duration => 'Time',
  MeasureType.text => 'Text',
};

/// The fields a habit (or a category's new habits) asks for when logged.
class MeasuresEditor extends StatelessWidget {
  const MeasuresEditor({
    super.key,
    required this.measures,
    required this.color,
    required this.onChanged,
  });

  final List<Measure> measures;
  final Color color;
  final ValueChanged<List<Measure>> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final pace = Pace.of(measures);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final m in measures)
              ListTile(
                leading: Icon(measureIcon(m.type), color: color),
                title: Text(m.name),
                subtitle: Text(
                  [
                    if (m.name != measureTypeLabel(m.type))
                      measureTypeLabel(m.type),
                    if (m.unit.isNotEmpty) m.unit,
                  ].join(' · '),
                ),
                trailing: IconButton(
                  tooltip: 'Remove ${m.name}',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => onChanged([
                    for (final x in measures)
                      if (x != m) x,
                  ]),
                ),
                onTap: () async {
                  final next = await editMeasureDialog(context, m);
                  if (next != null) {
                    onChanged([
                      for (final x in measures) x.id == m.id ? next : x,
                    ]);
                  }
                },
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: TextButton.icon(
                onPressed: () async {
                  final m = await editMeasureDialog(
                    context,
                    Measure(
                      id: newMeasureId(measures),
                      name: '',
                      type: MeasureType.number,
                    ),
                  );
                  if (m != null) onChanged([...measures, m]);
                },
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  measures.isEmpty
                      ? 'Add a field (distance, time, pages…)'
                      : 'Add a field',
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                pace != null
                    ? 'Pace and speed are worked out from ${pace.distance.name} '
                          'and ${pace.time.name}. Every log can have a note too.'
                    : 'Every log can have a note too.',
                style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Name, type and unit of one field. Null if canceled.
Future<Measure?> editMeasureDialog(BuildContext context, Measure m) =>
    showDialog<Measure>(context: context, builder: (_) => _MeasureDialog(m));

class _MeasureDialog extends StatefulWidget {
  const _MeasureDialog(this.m);
  final Measure m;

  @override
  State<_MeasureDialog> createState() => _MeasureDialogState();
}

class _MeasureDialogState extends State<_MeasureDialog> {
  late final _name = TextEditingController(text: widget.m.name);
  late final _unit = TextEditingController(text: widget.m.unit);
  late MeasureType _type = widget.m.type;

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    super.dispose();
  }

  bool get _isNew => widget.m.name.isEmpty;

  void _pickType(MeasureType t) => setState(() {
    _type = t;
    if (_name.text.trim().isEmpty ||
        MeasureType.values.any((x) => measureTypeLabel(x) == _name.text)) {
      _name.text = measureTypeLabel(t);
    }
    if (t == MeasureType.distance && _unit.text != 'mi' && _unit.text != 'km') {
      _unit.text = 'mi';
    }
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final valid = _name.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text(_isNew ? 'New field' : 'Edit field'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in MeasureType.values)
                  ChoiceChip(
                    avatar: Icon(
                      measureIcon(t),
                      size: 18,
                      color: _type == t ? scheme.onPrimary : scheme.primary,
                    ),
                    label: Text(measureTypeLabel(t)),
                    showCheckmark: false,
                    selectedColor: scheme.primary,
                    labelStyle: TextStyle(
                      color: _type == t ? scheme.onPrimary : scheme.onSurface,
                    ),
                    selected: _type == t,
                    onSelected: (_) => _pickType(t),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'Reps, Weight, Pages, Felt…',
              ),
            ),
            if (_type == MeasureType.distance) ...[
              const SizedBox(height: 16),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'mi', label: Text('Miles')),
                  ButtonSegment(value: 'km', label: Text('Kilometers')),
                ],
                selected: {_unit.text == 'km' ? 'km' : 'mi'},
                onSelectionChanged: (s) => setState(() => _unit.text = s.first),
              ),
            ],
            if (_type == MeasureType.number) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _unit,
                decoration: const InputDecoration(
                  labelText: 'Unit (optional)',
                  hintText: 'reps, lb, kcal, pages…',
                ),
              ),
            ],
            if (_type == MeasureType.duration)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'Typed as 32:10 or 1:02:03.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: valid
              ? () => Navigator.pop(
                  context,
                  widget.m.copyWith(
                    name: _name.text.trim(),
                    type: _type,
                    unit: switch (_type) {
                      MeasureType.distance => _unit.text == 'km' ? 'km' : 'mi',
                      MeasureType.number => _unit.text.trim(),
                      _ => '',
                    },
                  ),
                )
              : null,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// Restyle on the spot: icon and color in a sheet, saved as you tap.
/// Used by the Habits page (habit icons and category headers).
Future<void> showStyleSheet(
  BuildContext context, {
  required String title,
  required int icon,
  required int color,
  required Future<void> Function(int icon, int color) onChanged,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) =>
      _StyleSheet(title: title, icon: icon, color: color, onChanged: onChanged),
);

class _StyleSheet extends StatefulWidget {
  const _StyleSheet({
    required this.title,
    required this.icon,
    required this.color,
    required this.onChanged,
  });
  final String title;
  final int icon;
  final int color;
  final Future<void> Function(int icon, int color) onChanged;

  @override
  State<_StyleSheet> createState() => _StyleSheetState();
}

class _StyleSheetState extends State<_StyleSheet> {
  late int _icon = widget.icon.clamp(0, habitIcons.length - 1);
  late int _color = widget.color;

  void _set({int? icon, int? color}) {
    setState(() {
      _icon = icon ?? _icon;
      _color = color ?? _color;
    });
    widget.onChanged(_icon, _color);
  }

  @override
  Widget build(BuildContext context) {
    final c = Color(_color);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (_, scroll) => ListView(
        key: const ValueKey('style-sheet'),
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        children: [
          Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutBack,
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: c.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: Icon(habitIcons[_icon], color: c, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              FilledButton(
                key: const ValueKey('style-done'),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text('Icon', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          IconPicker(
            icon: _icon,
            color: c,
            onChanged: (i) => _set(icon: i),
          ),
          const SizedBox(height: 16),
          const Text('Color', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          ColorPicker(
            color: _color,
            onChanged: (v) => _set(color: v),
          ),
        ],
      ),
    );
  }
}
