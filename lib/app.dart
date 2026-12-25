import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show FlutterQuillLocalizations;
import 'package:material_ui/material_ui.dart';

import 'ui/widgets/scroll_slosh.dart';

import 'core/dates.dart';
import 'data/task_store.dart';
import 'data/notify_links.dart';
import 'data/vibe_sync.dart';
import 'platform/app_updater.dart';
import 'platform/home_widget_bridge.dart';
import 'ui/home/home_screen.dart';
import 'ui/hub/tools_hub.dart';
import 'ui/settings/settings_screen.dart';
import 'ui/habits/log_sheet.dart';
import 'ui/plants/plants_screen.dart';
import 'ui/notify_open.dart';
import 'ui/projects/project_screen.dart';
import 'ui/projects/vibe_panel.dart';
import 'ui/projects/hint_chat_screen.dart' show shareToHint;
import 'ui/projects/wishlist_ui.dart' show addSharedWish;
import 'ui/store_scope.dart';
import 'ui/task/task_detail_screen.dart';
import 'ui/theme.dart';
import 'ui/update_scope.dart';
import 'ui/widgets/quick_add_sheet.dart';
import 'ui/widgets/add_menu.dart';
import 'ui/widgets/bouncy.dart';
import 'ui/focus/focus_controller.dart';
import 'ui/focus/focus_screen.dart';
import 'platform/parcel_tracker.dart';
import 'platform/weather_service.dart';
import 'ui/food/food_journal_screen.dart';
import 'ui/habits/water_card.dart';
import 'ui/app_nav.dart';
import 'ui/drafts/typing_watch.dart';
import 'ui/bugs/bug_button.dart';
import 'ui/bugs/bug_report.dart';
import 'ui/settings/test_run_player.dart';
import 'data/goals.dart';

/// Build 306: which page is on top, for bug reports.
final _bugScreens = BugScreenObserver();

class CalmTasksApp extends StatelessWidget {
  const CalmTasksApp({
    super.key,
    required this.store,
    required this.widgets,
    required this.updater,
  });

  final TaskStore store;
  final HomeWidgetBridge widgets;
  final AppUpdater updater;

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: store,
      child: UpdateScope(
        updater: updater,
        child: _ThemedApp(
          store: store,
          home: RootShell(widgets: widgets, updater: updater),
        ),
      ),
    );
  }
}

/// Bottom bar (Today, Calendar, +, Habits, Lists). Search is a magnifier
/// at the top of each screen.
class RootShell extends StatefulWidget {
  const RootShell({super.key, required this.widgets, required this.updater});

  final HomeWidgetBridge widgets;
  final AppUpdater updater;

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> with WidgetsBindingObserver {
  var _tab = 0;
  StreamSubscription<String>? _actions;

  /// The calendar's chosen day: + adds there while the calendar is open.

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    rootTabRequest.addListener(_tabRequested);
    _actions = widget.widgets.actions.listen(_handleAction);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final a = await widget.widgets.takeLaunchAction();
      if (a != null) _handleAction(a);
      // Vibe projects: live checks while the app is on screen.
      if (mounted) VibeSync.of(StoreScope.read(context)).startLive();
    });
  }

  TaskStore? _store;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = StoreScope.read(context);
    if (store != _store) {
      _store?.rolls.removeListener(_rolled);
      // The app's clock, not the phone's: tests run on a fixed day.
      if (_store == null) calendarDay.value = dayOf(store.now);
      _store = store..rolls.addListener(_rolled);
      focusTimer = FocusController.of(store);
      // Moves the old Projects goals into Habits (once).
      GoalStore.of(store);
    }
  }

  static String _when(DateTime d, DateTime now) {
    final w = relativeDay(d, now);
    return w == 'Today' || w == 'Tomorrow' ? w.toLowerCase() : 'on $w';
  }

  /// A repeating task was ticked: say when it's back, with Undo.
  void _rolled() {
    final roll = _store?.rolls.value;
    if (roll == null || !mounted) return;
    final store = _store!;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 10),
          content: Text('Done · back ${_when(roll.next, store.now)}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => store.undoRoll(roll),
          ),
        ),
      );
  }

  @override
  void dispose() {
    _store?.rolls.removeListener(_rolled);
    if (_store case final s?) VibeSync.of(s).stopLive();
    rootTabRequest.removeListener(_tabRequested);
    WidgetsBinding.instance.removeObserver(this);
    _actions?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The widget may have ticked tasks off while we were away.
    if (state == AppLifecycleState.resumed) {
      StoreScope.read(context).load().then((_) => focusTimer?.catchUp());
      WeatherService.of(StoreScope.read(context)).refresh();
      ParcelTracker.of(StoreScope.read(context)).refresh();
      widget.updater.check();
      final vibe = VibeSync.of(StoreScope.read(context));
      vibe.startLive();
      vibe.liveTick();
    } else if (state == AppLifecycleState.hidden) {
      // Off screen: no live checks (battery).
      VibeSync.of(StoreScope.read(context)).stopLive();
      // Leaving: draw the widgets now, not after the app is asleep.
      widget.widgets.flush();
    }
  }

  final _fabKey = GlobalKey();

  void _tabRequested() {
    final t = rootTabRequest.value;
    if (t != null && mounted) setState(() => _tab = t);
  }

  void _handleAction(String action) {
    if (!mounted) return;
    final nav = Navigator.of(context);
    // Build 334: a tapped notification opens what it was about.
    if (parseNotifyLink(action) != null) {
      openNotifyLink(context, nav, action);
      return;
    }
    final arg = action.contains(':')
        ? action.substring(action.indexOf(':') + 1)
        : '';
    if (action == 'focus') {
      nav.popUntil((r) => r.isFirst);
      nav.push(FocusScreen.route());
    } else if (action == 'water_amounts') {
      nav.popUntil((r) => r.isFirst);
      setState(() => _tab = 0);
      editQuickAmounts(nav.context);
    } else if (action.startsWith('open_project:')) {
      // From the Vibe code widget.
      final id = int.tryParse(arg);
      if (id != null && StoreScope.read(context).index.list(id) != null) {
        nav.popUntil((r) => r.isFirst);
        nav.push(ProjectScreen.route(id));
      }
    } else if (action.startsWith('shared_images:')) {
      // Build 306: screenshots shared from another app are a bug report
      // (note box open); it can still become a feature idea.
      nav.popUntil((r) => r.isFirst);
      final files = arg.split('|');
      openBugReport(
        nav.context,
        files: files,
        asFeature: () => shareToIdea(nav.context, files),
        asHint: () => shareToHint(nav.context, files),
      );
    } else if (action.startsWith('shared_text:')) {
      // Build 310: a game shared from a store app goes on the wishlist.
      nav.popUntil((r) => r.isFirst);
      addSharedWish(nav.context, arg);
    } else if (action == 'plants') {
      nav.popUntil((r) => r.isFirst);
      nav.push(PlantsScreen.route());
    } else if (action == 'food') {
      nav.popUntil((r) => r.isFirst);
      nav.push(FoodJournalScreen.route());
    } else if (action == 'quick_add' || action.startsWith('quick_add:')) {
      nav.popUntil((r) => r.isFirst);
      showQuickAdd(context, day: parseDateKey(arg));
    } else if (action.startsWith('open_task:')) {
      final id = int.tryParse(arg);
      final store = StoreScope.read(context);
      // The task may have been added since we last loaded.
      store.load().then((_) {
        if (!mounted || id == null || store.index.task(id) == null) return;
        nav.popUntil((r) => r.isFirst);
        nav.push(TaskDetailScreen.route(id));
      });
    } else if (action.startsWith('calendar:')) {
      nav.popUntil((r) => r.isFirst);
      setState(() => _tab = 0);
      openCalendar(nav.context, day: parseDateKey(arg));
    } else if (action == 'habits') {
      nav.popUntil((r) => r.isFirst);
      setState(() => _tab = 0);
      openHabits(nav.context);
    } else if (action.startsWith('log_habit:')) {
      // From the Habits widget: a habit with fields opens its log form.
      final id = int.tryParse(arg);
      final store = StoreScope.read(context);
      store.load().then((_) {
        if (!mounted || id == null) return;
        final h = store.habits.habit(id);
        if (h == null) return;
        nav.popUntil((r) => r.isFirst);
        setState(() => _tab = 0);
        showLogSheet(context, h, dayOf(store.now));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Build 306: bug reports name the tab when no page is on top.
    BugScreenObserver.rootTab.value = const [
      'Home',
      'Tools',
      'Settings',
    ][_tab.clamp(0, 2)];
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        extendBody: true,
        // The tabs have no text boxes near the bottom (typing happens in
        // sheets and pushed pages, which handle the keyboard themselves).
        // Android sometimes reports the keyboard as still open after it
        // closed (app switches, calls): resizing for it squashed Today to
        // the top half and lifted + into the middle (user's screenshot).
        resizeToAvoidBottomInset: false,
        body: !store.loaded
            ? const SizedBox.shrink()
            : IndexedStack(
                index: _tab,
                children: [
                  for (final (i, tab) in [
                    HomeScreen(onHabits: () => openHabits(context)),
                    const ToolsScreen(),
                    const SettingsScreen(),
                  ].indexed)
                    // Hidden tabs stay built but stop animating.
                    TickerMode(enabled: i == _tab, child: tab),
                ],
              ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        floatingActionButton: SizedBox(
          width: 64,
          height: 64,
          child: Bouncy(
            child: Semantics(
              label: 'Add (hold for a quick add)',
              child: GestureDetector(
                // Hold: straight to adding what Today shows.
                onLongPress: () {
                  final box =
                      _fabKey.currentContext?.findRenderObject() as RenderBox?;
                  addForView(
                    context,
                    0,
                    anchor: box == null
                        ? null
                        : box.localToGlobal(Offset.zero) & box.size,
                  );
                },
                child: Builder(
                  builder: (fab) => FloatingActionButton(
                    key: _fabKey,
                    elevation: 6,
                    // Tap: the menu of everything you can add.
                    onPressed: () => showAddAnything(context),
                    child: const Icon(Icons.add_rounded, size: 30),
                  ),
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: BottomAppBar(
          height: 76,
          color: scheme.surfaceContainerLowest,
          surfaceTintColor: Colors.transparent,
          elevation: 8,
          shadowColor: Colors.black26,
          shape: const CircularNotchedRectangle(),
          notchMargin: 8,
          padding: EdgeInsets.zero,
          child: Builder(
            builder: (context) {
              final slot = shortcutOf(store, barSlot(store))!;
              return Row(
                children: [
                  _Tab(
                    icon: Icons.home_outlined,
                    activeIcon: Icons.home_rounded,
                    label: 'Home',
                    selected: _tab == 0,
                    onTap: () => setState(() => _tab = 0),
                  ),
                  _Tab(
                    icon: Icons.grid_view_outlined,
                    activeIcon: Icons.grid_view_rounded,
                    label: 'Tools',
                    selected: _tab == 1,
                    onTap: () => setState(() => _tab = 1),
                  ),
                  const SizedBox(width: 80),
                  _Tab(
                    key: const ValueKey('bar-slot'),
                    icon: slot.icon,
                    activeIcon: slot.icon,
                    label: slot.label,
                    selected: false,
                    tint: slot.color,
                    onTap: () => slot.open(context),
                    onLongPress: () async {
                      final k = await pickShortcut(
                        context,
                        title: 'This bar button opens…',
                      );
                      if (k != null) await store.setPref('bar_slot', k);
                    },
                  ),
                  _Tab(
                    icon: Icons.settings_outlined,
                    activeIcon: Icons.settings_rounded,
                    label: 'Settings',
                    selected: _tab == 2,
                    onTap: () => setState(() => _tab = 2),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    super.key,
    this.tint,
    this.onLongPress,
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// The shortcut button's own color for its icon.
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkResponse(
          onTap: onTap,
          onLongPress: onLongPress,
          radius: 40,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? scheme.primaryContainer
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(selected ? activeIcon : icon, color: tint ?? color),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: color,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// MaterialApp in the chosen theme; rebuilds only when it changes.
class _ThemedApp extends StatefulWidget {
  const _ThemedApp({required this.store, required this.home});

  final TaskStore store;
  final Widget home;

  @override
  State<_ThemedApp> createState() => _ThemedAppState();
}

class _ThemedAppState extends State<_ThemedApp> {
  late (ThemePreset, bool, LightDark) _key = _read();
  late ThemeData _light;
  late ThemeData _dark;

  (ThemePreset, bool, LightDark) _read() {
    final s = widget.store.settings;
    return (s.preset, s.black, s.mode);
  }

  void _build() {
    final (preset, black, _) = _key;
    _light = buildTheme(Brightness.light, preset: preset);
    _dark = buildTheme(Brightness.dark, preset: preset, black: black);
  }

  void _changed() {
    final k = _read();
    final (p, b, m) = k;
    final (p0, b0, m0) = _key;
    if (p.hue == p0.hue &&
        p.saturation == p0.saturation &&
        b == b0 &&
        m == m0) {
      return;
    }
    setState(() {
      _key = k;
      _build();
    });
  }

  /// Build 330: the safety net under every text box.
  late final _typing = TypingWatch(widget.store);

  @override
  void initState() {
    super.initState();
    _build();
    widget.store.addListener(_changed);
    _typing.start();
  }

  @override
  void dispose() {
    _typing.stop();
    widget.store.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Calm Tasks',
    debugShowCheckedModeBanner: false,
    theme: _light,
    darkTheme: _dark,
    themeMode: switch (_key.$3) {
      LightDark.light => ThemeMode.light,
      LightDark.dark => ThemeMode.dark,
      LightDark.system => ThemeMode.system,
    },
    themeAnimationDuration: const Duration(milliseconds: 350),
    // The note editor's menus need these.
    localizationsDelegates: FlutterQuillLocalizations.localizationsDelegates,
    // Scrolling anywhere nudges the water glass, the routine orb, etc.
    // and every page keeps its scroll place.
    navigatorKey: appNavigator,
    navigatorObservers: [_bugScreens],
    scaffoldMessengerKey: appMessenger,
    // Pages no longer remember their scroll spot (user's call, build
    // 141): KeepPlace is left out on purpose.
    builder: (context, child) => ScrollSlosh(
      // Testing a case: its checklist floats over every page.
      // Build 306: the floating bug grabs what's inside the boundary.
      child: Stack(
        children: [
          RepaintBoundary(key: bugShotKey, child: child!),
          const TestRunPlayer(),
          const BugButton(),
        ],
      ),
    ),
    home: widget.home,
  );
}
