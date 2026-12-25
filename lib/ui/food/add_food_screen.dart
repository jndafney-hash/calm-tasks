import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../settings/test_run_link.dart';

import '../../core/nutrition.dart';
import '../../data/nutrition_store.dart';
import '../../platform/food_lookup.dart';
import '../store_scope.dart';
import '../widgets/bubble_card.dart';
import '../widgets/scanner.dart';
import 'food_editor_screen.dart';
import 'food_journal_screen.dart' show ServingsPicker;
import 'food_style.dart';
import '../voice.dart';

/// Find something to log (or, with [pick], an ingredient for a recipe):
/// search your foods and online, scan a barcode, or pick from Recent,
/// Favorites and Recipes.
class AddFoodScreen extends StatefulWidget {
  const AddFoodScreen({
    super.key,
    this.meal,
    this.day,
    this.pick = false,
    this.lookup,
  });

  final Meal? meal;
  final DateTime? day;

  /// Return a [RecipeItem] instead of logging.
  final bool pick;
  final FoodLookup? lookup;

  static Route<void> route({required Meal meal, required DateTime day}) =>
      MaterialPageRoute(
        builder: (_) => AddFoodScreen(meal: meal, day: day),
      );

  static Route<RecipeItem> pickRoute() =>
      MaterialPageRoute(builder: (_) => const AddFoodScreen(pick: true));

  @override
  State<AddFoodScreen> createState() => _AddFoodScreenState();
}

class _AddFoodScreenState extends State<AddFoodScreen> {
  late final _lookup = widget.lookup ?? FoodLookup();
  late final NutritionStore _n = NutritionStore.of(StoreScope.read(context));
  final _q = TextEditingController();
  Timer? _debounce;
  List<Food>? _online;
  bool _searching = false;
  String? _error;
  int _added = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _changed(String q) {
    _debounce?.cancel();
    setState(() {
      _online = null;
      _error = null;
    });
    if (q.trim().length >= 3) {
      _debounce = Timer(const Duration(milliseconds: 700), _search);
    }
  }

  Future<void> _search() async {
    final q = _q.text.trim();
    if (q.length < 2) return;
    setState(() => _searching = true);
    try {
      final r = await _lookup.search(q, usdaKey: _n.usdaKey);
      if (mounted && _q.text.trim() == q) setState(() => _online = r);
    } on SocketException {
      if (mounted) {
        setState(() => _error = 'You’re offline. Your own foods still show.');
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Search didn’t work ($e)');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _scan() async {
    final code = await scanBarcode(
      context,
      title: 'Scan a barcode',
      hint: 'Point at the barcode on the package.',
    );
    if (code == null || !mounted) return;
    var food = _n.byBarcode(code);
    if (food == null) {
      setState(() => _searching = true);
      try {
        food = await _lookup.barcode(code);
      } catch (_) {
        food = null;
      } finally {
        if (mounted) setState(() => _searching = false);
      }
    }
    if (!mounted) return;
    if (food == null) {
      final make = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Not found'),
          content: Text(
            'No food has barcode $code yet. Enter it from the label and '
            'it’ll be found next time.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Enter it'),
            ),
          ],
        ),
      );
      if (make == true && mounted) {
        final f = await Navigator.of(context)
            .push(FoodEditorScreen.route(Food(name: '', barcode: code)));
        if (f != null && mounted) await _open(f);
      }
      return;
    }
    await _open(food);
  }

  Future<void> _open(Food f) async {
    final r = await showModalBottomSheet<RecipeItem>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => FoodSheet(food: f, meal: widget.meal, pick: widget.pick),
    );
    if (r == null || !mounted) return;
    if (widget.pick) {
      Navigator.pop(context, r);
      return;
    }
    await _n.log(
      r.food,
      servings: r.servings,
      meal: widget.meal ?? mealAt(_n.now),
      day: widget.day ?? _n.now,
    );
    if (!mounted) return;
    setState(() => _added++);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 10),
          content: Text('Added ${r.food.name}'),
          action: SnackBarAction(
            label: 'Done',
            onPressed: () {
              if (mounted) Navigator.pop(context);
            },
          ),
        ),
      );
  }

  Future<void> _quick() async {
    final r = await showDialog<(String, double)>(
      context: context,
      builder: (_) => const _QuickDialog(),
    );
    if (r == null || !mounted) return;
    await _n.logQuick(
      r.$1,
      {'kcal': r.$2},
      meal: widget.meal ?? mealAt(_n.now),
      day: widget.day ?? _n.now,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim();
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.pick
                ? 'Add an ingredient'
                : widget.meal == null
                ? 'Add food'
                : 'Add to ${mealLabel(widget.meal!)}',
          ),
          actions: [
            if (_added > 0)
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('Done ($_added)'),
              ),
          ],
          bottom: PreferredSize(
            preferredSize: Size.fromHeight(q.isEmpty ? 116 : 68),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: SearchBar(
                    controller: _q,
                    hintText: 'Search foods',
                    elevation: const WidgetStatePropertyAll(0),
                    leading: const Icon(Icons.search_rounded),
                    onChanged: _changed,
                    onSubmitted: (_) => _search(),
                    trailing: [
                      if (q.isNotEmpty)
                        IconButton(
                          tooltip: 'Clear',
                          onPressed: () {
                            _q.clear();
                            _changed('');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                      IconButton(
                        tooltip: 'Scan a barcode',
                        onPressed: _scan,
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                      ),
                    ],
                  ),
                ),
                if (q.isEmpty)
                  const TabBar(
                    tabs: [
                      Tab(text: 'Recent'),
                      Tab(text: 'Favorites'),
                      Tab(text: 'Recipes'),
                    ],
                  ),
              ],
            ),
          ),
        ),
        body: ListenableBuilder(
          listenable: _n,
          builder: (context, _) {
            if (q.isNotEmpty) return _results(q);
            return TabBarView(
              children: [
                _list(
                  _n.recent,
                  'Foods you add show here, so the next time is one tap.',
                  header: true,
                ),
                _list(_n.favorites, 'Tap ☆ on a food to keep it here.'),
                _list(
                  _n.recipes,
                  'Make a recipe from the book button in the journal; its '
                  'nutrition adds up from the ingredients.',
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _actions() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ActionChip(
          avatar: const Icon(Icons.edit_note_rounded, size: 18),
          label: const Text('Create a food'),
          onPressed: () async {
            final f = await Navigator.of(context)
                .push(FoodEditorScreen.route(const Food(name: '')));
            if (f != null && mounted) await _open(f);
          },
        ),
        if (!widget.pick)
          ActionChip(
            avatar: const Icon(Icons.bolt_rounded, size: 18),
            label: const Text('Quick calories'),
            onPressed: _quick,
          ),
      ],
    ),
  );

  Widget _list(List<Food> foods, String empty, {bool header = false}) =>
      ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          if (header) _actions(),
          if (foods.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                empty,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          for (final f in foods) _FoodTile(food: f, onTap: () => _open(f)),
          TestRunLink(page: 'Food · Add food'),
        ],
      );

  Widget _results(String q) {
    final mine = _n.searchSaved(q);
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        if (mine.isNotEmpty) ...[
          _label('Yours'),
          for (final f in mine.take(10))
            _FoodTile(food: f, onTap: () => _open(f)),
        ],
        _label('Online'),
        if (_searching)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(_error!, style: TextStyle(color: scheme.error)),
          )
        else if (_online == null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              q.length < 3 ? 'Keep typing…' : 'Searching…',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          )
        else if (_online!.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Nothing found. Try fewer words, or create it.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          )
        else
          for (final f in _online!) _FoodTile(food: f, onTap: () => _open(f)),
        _actions(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            'From USDA FoodData Central and Open Food Facts.',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
        TestRunLink(page: 'Food · Add food'),
      ],
    );
  }

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
    child: Text(
      t,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

class _FoodTile extends StatelessWidget {
  const _FoodTile({required this.food, required this.onTap});
  final Food food;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: BubbleIcon(
        icon: food.isRecipe
            ? Icons.menu_book_rounded
            : food.source == FoodSource.custom
            ? Icons.edit_note_rounded
            : Icons.restaurant_rounded,
        color: foodColor,
        size: 38,
      ),
      title: Text(food.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [if (food.brand.isNotEmpty) food.brand, food.servingLabel].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (food.favorite)
            const Icon(Icons.star_rounded, size: 16, color: foodColor),
          const SizedBox(width: 4),
          Text(
            '${formatNutrient(food.kcal)} kcal',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}

/// A food's nutrition and how much; pops a [RecipeItem] to add.
class FoodSheet extends StatefulWidget {
  const FoodSheet({
    super.key,
    required this.food,
    this.meal,
    this.pick = false,
  });
  final Food food;
  final Meal? meal;
  final bool pick;

  @override
  State<FoodSheet> createState() => _FoodSheetState();
}

class _FoodSheetState extends State<FoodSheet> {
  late Food _food = widget.food;
  double _servings = 1;
  bool _grams = false;
  late final _gramsField = TextEditingController(
    text: formatNutrient(widget.food.servingGrams ?? 100),
  );
  bool _all = false;

  @override
  void dispose() {
    _gramsField.dispose();
    super.dispose();
  }

  double get _amount {
    if (!_grams || _food.servingGrams == null) return _servings;
    final g = double.tryParse(_gramsField.text) ?? 0;
    return g / _food.servingGrams!;
  }

  @override
  Widget build(BuildContext context) {
    final n = NutritionStore.of(StoreScope.of(context));
    final scheme = Theme.of(context).colorScheme;
    final saved = n.foods.values
        .where((x) => x.id == _food.id && _food.id != 0)
        .firstOrNull;
    final fav = (saved ?? _food).favorite;
    final a = scaled(_food.amounts, _amount);
    final shown = _all
        ? nutrients.where((x) => x.key != 'kcal' && a.containsKey(x.key))
        : [
            'protein',
            'carbs',
            'fat',
            'fiber',
            'sugar',
            'sodium',
          ].map((k) => nutrientByKey[k]!).where((x) => a.containsKey(x.key));
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _food.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (_food.brand.isNotEmpty)
                      Text(
                        _food.brand,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: fav ? 'Remove from favorites' : 'Add to favorites',
                onPressed: () async {
                  await n.toggleFavorite(saved ?? _food);
                  final now = n.foods.values
                      .where(
                        (x) =>
                            x.id == (saved?.id ?? -1) ||
                            (x.source == _food.source &&
                                x.sourceId == _food.sourceId &&
                                _food.sourceId != null),
                      )
                      .firstOrNull;
                  if (now != null && mounted) setState(() => _food = now);
                },
                icon: Icon(
                  fav ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: foodColor,
                ),
              ),
              if (!_food.isRecipe)
                IconButton(
                  tooltip: _food.source == FoodSource.custom
                      ? 'Edit'
                      : 'Edit as my own',
                  onPressed: () async {
                    final f = await Navigator.of(context)
                        .push(FoodEditorScreen.route(_food));
                    if (f != null && mounted) setState(() => _food = f);
                  },
                  icon: const Icon(Icons.edit_outlined),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_food.servingGrams != null && !_food.isRecipe)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Servings')),
                  ButtonSegment(value: true, label: Text('Grams')),
                ],
                selected: {_grams},
                onSelectionChanged: (s) => setState(() => _grams = s.first),
              ),
            ),
          if (_grams)
            TextField(
              controller: _gramsField,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'How much',
                suffixText: 'g',
              ),
            )
          else
            ServingsPicker(
              servings: _servings,
              label: _food.servingLabel,
              onChanged: (v) => setState(() => _servings = v),
            ),
          const SizedBox(height: 16),
          BubbleCard(
            tint: foodColor,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${formatNutrient(a['kcal'] ?? 0)} kcal',
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  for (final nu in shown)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: nutrientColor(nu.key, scheme),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(nu.label)),
                          Text(amountWithUnit(a[nu.key]!, nu)),
                        ],
                      ),
                    ),
                  TextButton(
                    onPressed: () => setState(() => _all = !_all),
                    child: Text(_all ? 'Show less' : 'All nutrients'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: foodColor,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: _amount <= 0
                ? null
                : () => Navigator.pop(context, RecipeItem(_food, _amount)),
            icon: const Icon(Icons.add_rounded),
            label: Text(
              widget.pick
                  ? 'Add to recipe'
                  : widget.meal == null
                  ? 'Add'
                  : 'Add to ${mealLabel(widget.meal!)}',
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickDialog extends StatefulWidget {
  const _QuickDialog();

  @override
  State<_QuickDialog> createState() => _QuickDialogState();
}

class _QuickDialogState extends State<_QuickDialog> {
  final _name = TextEditingController();
  final _kcal = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _kcal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Quick calories'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            suffixIcon: micSuffix(context, _name),
            labelText: 'What (optional)',
          ),
        ),
        TextField(
          controller: _kcal,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Calories',
            suffixText: 'kcal',
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          final k = double.tryParse(_kcal.text.trim());
          if (k == null || k < 0) return;
          Navigator.pop(context, (_name.text, k));
        },
        child: const Text('Add'),
      ),
    ],
  );
}
