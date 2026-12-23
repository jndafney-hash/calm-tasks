import 'package:material_ui/material_ui.dart';

import '../settings/test_run_link.dart';

import '../../core/nutrition.dart';
import '../../data/nutrition_store.dart';
import '../store_scope.dart';
import 'food_style.dart';

/// Make or change one of your own foods (from a label). Editing a food
/// from a search saves your own copy. Pops the saved food.
class FoodEditorScreen extends StatefulWidget {
  const FoodEditorScreen({super.key, required this.food});
  final Food food;

  static Route<Food> route(Food food) =>
      MaterialPageRoute(builder: (_) => FoodEditorScreen(food: food));

  @override
  State<FoodEditorScreen> createState() => _FoodEditorScreenState();
}

class _FoodEditorScreenState extends State<FoodEditorScreen> {
  late final _name = TextEditingController(text: widget.food.name);
  late final _brand = TextEditingController(text: widget.food.brand);
  late final _serving = TextEditingController(
    text: widget.food.name.isEmpty ? '1 serving' : widget.food.servingLabel,
  );
  late final _grams = TextEditingController(
    text: widget.food.servingGrams == null
        ? ''
        : formatNutrient(widget.food.servingGrams!),
  );
  late final _fields = {
    for (final n in nutrients)
      n.key: TextEditingController(
        text: widget.food.amounts[n.key] == null
            ? ''
            : _plain(widget.food.amounts[n.key]!),
      ),
  };
  bool _more = false;
  String? _error;

  static String _plain(double v) => v == v.roundToDouble()
      ? v.toStringAsFixed(0)
      : v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');

  @override
  void dispose() {
    for (final c in [_name, _brand, _serving, _grams, ..._fields.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Give it a name');
      return;
    }
    final amounts = <String, double>{};
    for (final e in _fields.entries) {
      final v = double.tryParse(e.value.text.trim().replaceAll(',', '.'));
      if (v != null && v >= 0) amounts[e.key] = v;
    }
    if (!amounts.containsKey('kcal')) {
      setState(() => _error = 'Add the calories');
      return;
    }
    final n = NutritionStore.of(StoreScope.read(context));
    final own = widget.food.source == FoodSource.custom;
    final grams = double.tryParse(_grams.text.trim());
    final f = Food(
      id: own ? widget.food.id : 0,
      name: _name.text.trim(),
      brand: _brand.text.trim(),
      barcode: widget.food.barcode,
      servingLabel: _serving.text.trim().isEmpty
          ? '1 serving'
          : _serving.text.trim(),
      servingGrams: grams != null && grams > 0 ? grams : null,
      amounts: amounts,
      favorite: own && widget.food.favorite,
      lastUsed: own ? widget.food.lastUsed : null,
    );
    final saved = await n.saveFood(f);
    if (mounted) Navigator.pop(context, saved);
  }

  Widget _field(Nutrient n) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TextField(
      controller: _fields[n.key],
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: n.label,
        suffixText: n.unit,
        isDense: true,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final own = widget.food.source == FoodSource.custom;
    final groups = <String, List<Nutrient>>{};
    for (final n in nutrients) {
      (groups[n.group] ??= []).add(n);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.food.name.isEmpty
              ? 'New food'
              : own
              ? 'Edit food'
              : 'Save as my own',
        ),
        actions: [
          if (own && widget.food.id != 0)
            IconButton(
              tooltip: 'Delete food',
              onPressed: () async {
                final n = NutritionStore.of(StoreScope.read(context));
                await n.deleteFood(widget.food.id);
                if (context.mounted) Navigator.pop(context);
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'Name', errorText: _error),
          ),
          TextField(
            controller: _brand,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Brand (optional)'),
          ),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _serving,
                  decoration: const InputDecoration(
                    labelText: 'Serving size',
                    hintText: '1 cup',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _grams,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Weight',
                    suffixText: 'g',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'Per serving, from the label',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: foodColor),
          ),
          const SizedBox(height: 8),
          for (final n in [...groups['Main']!, ...groups['Details']!])
            _field(n),
          TextButton.icon(
            onPressed: () => setState(() => _more = !_more),
            icon: Icon(
              _more ? Icons.expand_less_rounded : Icons.expand_more_rounded,
            ),
            label: const Text('Vitamins and minerals'),
          ),
          if (_more)
            for (final n in groups['Vitamins and minerals']!) _field(n),
          TestRunLink(page: 'Food · Edit food'),
        ],
      ),
    );
  }
}
