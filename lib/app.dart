import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/task_store.dart';
import 'platform/app_updater.dart';
import 'platform/home_widget_bridge.dart';
import 'ui/home/home_screen.dart';
import 'ui/lists/lists_screen.dart';
import 'ui/store_scope.dart';
import 'ui/theme.dart';
import 'ui/update_scope.dart';
import 'ui/widgets/quick_add_sheet.dart';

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
        child: MaterialApp(
          title: 'Calm Tasks',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          home: RootShell(widgets: widgets, updater: updater),
        ),
      ),
    );
  }
}

/// Bottom bar (Today, Lists) with the add button in the middle.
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _actions = widget.widgets.actions.listen(_handleAction);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final a = await widget.widgets.takeLaunchAction();
      if (a != null) _handleAction(a);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _actions?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The widget may have ticked tasks off while we were away.
    if (state == AppLifecycleState.resumed) {
      StoreScope.read(context).load();
      widget.updater.check();
    }
  }

  void _handleAction(String action) {
    if (!mounted) return;
    if (action == 'quick_add') {
      Navigator.of(context).popUntil((r) => r.isFirst);
      showQuickAdd(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        extendBody: true,
        body: !store.loaded
            ? const SizedBox.shrink()
            : IndexedStack(
                index: _tab,
                children: const [HomeScreen(), ListsScreen()],
              ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        floatingActionButton: SizedBox(
          width: 64,
          height: 64,
          child: FloatingActionButton(
            tooltip: 'Add task',
            elevation: 6,
            onPressed: () => showQuickAdd(context),
            child: const Icon(Icons.add_rounded, size: 30),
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
          child: Row(
            children: [
              _Tab(
                icon: Icons.wb_sunny_outlined,
                activeIcon: Icons.wb_sunny_rounded,
                label: 'Today',
                selected: _tab == 0,
                onTap: () => setState(() => _tab = 0),
              ),
              const SizedBox(width: 88),
              _Tab(
                icon: Icons.format_list_bulleted_rounded,
                activeIcon: Icons.format_list_bulleted_rounded,
                label: 'Lists',
                selected: _tab == 1,
                onTap: () => setState(() => _tab = 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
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
                child: Icon(selected ? activeIcon : icon, color: color),
              ),
              const SizedBox(height: 4),
              Text(
                label,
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
