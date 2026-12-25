import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/notes.dart';
import '../../core/vault.dart';
import '../../data/vault_store.dart';
import '../../platform/secure_window.dart';
import '../../platform/vault_key.dart';
import '../drafts/typing_watch.dart' show NoTypingNet;
import '../notes/note_editor_screen.dart';
import '../store_scope.dart';

const vaultBlue = Color(0xFF2F6BFF);

/// Build 332: 🔐 Vault, the password manager (logins, API keys, cards,
/// loyalty cards, secure notes, and your locked notes). No screenshots or
/// Recents preview while it's open, nothing typed here reaches drafts or
/// Recently typed, and it locks when you leave the app or after a couple
/// of idle minutes.
class VaultScreen extends StatefulWidget {
  const VaultScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const VaultScreen());

  static void open(BuildContext context) => Navigator.of(context).push(route());

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> with WidgetsBindingObserver {
  late final VaultStore _vault = VaultStore.of(StoreScope.read(context));
  Timer? _idle;
  var _asking = false;

  @override
  void initState() {
    super.initState();
    SecureWindow.hold();
    WidgetsBinding.instance.addObserver(this);
    _idle = Timer.periodic(const Duration(seconds: 10), (_) {
      _vault.lockIfIdle();
    });
  }

  @override
  void dispose() {
    _idle?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    SecureWindow.release();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The fingerprint prompt pauses the app too: only lock when leaving.
    if (!_asking &&
        (state == AppLifecycleState.hidden ||
            state == AppLifecycleState.paused)) {
      _vault.lock();
    }
  }

  @override
  Widget build(BuildContext context) => NoTypingNet(
    child: Listener(
      onPointerDown: (_) => _vault.touch(),
      child: ListenableBuilder(
        listenable: _vault,
        builder: (context, _) => !_vault.exists
            ? _Setup(vault: _vault)
            : !_vault.unlocked
            ? _Unlock(vault: _vault, asking: (v) => _asking = v)
            : _VaultList(vault: _vault),
      ),
    ),
  );
}

/// A password box with a show/hide eye.
class _Secret extends StatefulWidget {
  const _Secret({
    super.key,
    required this.controller,
    required this.label,
    this.onSubmitted,
    this.onChanged,
    this.autofocus = false,
  });
  final TextEditingController controller;
  final String label;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final bool autofocus;

  @override
  State<_Secret> createState() => _SecretState();
}

class _SecretState extends State<_Secret> {
  var _show = false;

  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.controller,
    obscureText: !_show,
    autocorrect: false,
    enableSuggestions: false,
    enableIMEPersonalizedLearning: false,
    keyboardType: TextInputType.visiblePassword,
    autofocus: widget.autofocus,
    onSubmitted: widget.onSubmitted,
    onChanged: widget.onChanged,
    decoration: InputDecoration(
      labelText: widget.label,
      border: const OutlineInputBorder(),
      suffixIcon: IconButton(
        tooltip: _show ? 'Hide' : 'Show',
        icon: Icon(
          _show ? Icons.visibility_off_rounded : Icons.visibility_rounded,
        ),
        onPressed: () => setState(() => _show = !_show),
      ),
    ),
  );
}

class _StrengthBar extends StatelessWidget {
  const _StrengthBar(this.password);
  final String password;

  @override
  Widget build(BuildContext context) {
    final s = passwordStrength(password);
    const colors = [
      Color(0xFFD64545),
      Color(0xFFE59A1A),
      Color(0xFFC9B21C),
      Color(0xFF2EAD6B),
      Color(0xFF1E8C55),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          for (var i = 0; i < 5; i++)
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                height: 5,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
                  color: password.isNotEmpty && i <= s
                      ? colors[s]
                      : Colors.black12,
                ),
              ),
            ),
          SizedBox(
            width: 86,
            child: Text(
              password.isEmpty ? '' : strengthLabels[s],
              key: const ValueKey('vault-strength'),
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: colors[s],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Setup extends StatefulWidget {
  const _Setup({required this.vault});
  final VaultStore vault;

  @override
  State<_Setup> createState() => _SetupState();
}

class _SetupState extends State<_Setup> {
  final _a = TextEditingController();
  final _b = TextEditingController();
  var _ok = false;
  var _busy = false;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  bool get _ready =>
      _ok && _a.text.length >= 10 && _a.text == _b.text && !_busy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('🔐 Vault')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          const Text(
            'Make a master password',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            'Your logins, API keys and card numbers are encrypted on this '
            'phone with a key made from this password (Argon2id + '
            'AES-256). It never leaves the phone and isn\'t saved anywhere.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          _Secret(
            key: const ValueKey('vault-new-1'),
            controller: _a,
            label: 'Master password (10+ characters)',
            onChanged: (_) => setState(() {}),
          ),
          _StrengthBar(_a.text),
          const SizedBox(height: 12),
          _Secret(
            key: const ValueKey('vault-new-2'),
            controller: _b,
            label: 'Type it again',
            onChanged: (_) => setState(() {}),
          ),
          if (_b.text.isNotEmpty && _a.text != _b.text)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'They don\'t match yet',
                style: TextStyle(color: Color(0xFFD64545)),
              ),
            ),
          const SizedBox(height: 12),
          CheckboxListTile(
            key: const ValueKey('vault-understand'),
            contentPadding: EdgeInsets.zero,
            value: _ok,
            onChanged: (v) => setState(() => _ok = v ?? false),
            title: const Text(
              'I understand: if I forget it, nobody (not even Calm Tasks) '
              'can open my Vault.',
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const ValueKey('vault-create'),
            style: FilledButton.styleFrom(
              backgroundColor: vaultBlue,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _ready
                ? () async {
                    setState(() => _busy = true);
                    await widget.vault.create(_a.text);
                    _a.clear();
                    _b.clear();
                  }
                : null,
            icon: _busy
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.lock_rounded),
            label: const Text('Create my Vault'),
          ),
        ],
      ),
    );
  }
}

class _Unlock extends StatefulWidget {
  const _Unlock({required this.vault, required this.asking});
  final VaultStore vault;
  final ValueChanged<bool> asking;

  @override
  State<_Unlock> createState() => _UnlockState();
}

class _UnlockState extends State<_Unlock> {
  final _p = TextEditingController();
  var _busy = false;
  String? _msg;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    if (widget.vault.canFingerprint) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _phone());
    }
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.vault.waitLeft != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _p.dispose();
    super.dispose();
  }

  Future<void> _phone() async {
    widget.asking(true);
    final r = await widget.vault.unlockWithPhone();
    widget.asking(false);
    if (!mounted) return;
    if (r == 'gone') {
      setState(
        () => _msg =
            'A fingerprint was added to this phone, so fingerprint unlock '
            'turned itself off. Use your master password, then turn it on '
            'again in Vault settings.',
      );
    }
  }

  Future<void> _go() async {
    if (_busy || _p.text.isEmpty) return;
    setState(() {
      _busy = true;
      _msg = null;
    });
    final ok = await widget.vault.unlock(_p.text);
    if (!mounted) return;
    _p.clear();
    setState(() {
      _busy = false;
      if (!ok) _msg = 'That isn\'t it. Try again.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final wait = widget.vault.waitLeft;
    return Scaffold(
      appBar: AppBar(title: const Text('🔐 Vault')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        children: [
          const Icon(Icons.lock_rounded, size: 56, color: vaultBlue),
          const SizedBox(height: 10),
          const Text(
            'Your Vault is locked',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 18),
          _Secret(
            key: const ValueKey('vault-password'),
            controller: _p,
            label: 'Master password',
            autofocus: !widget.vault.canFingerprint,
            onSubmitted: (_) => _go(),
          ),
          if (_msg != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _msg!,
                key: const ValueKey('vault-msg'),
                style: const TextStyle(color: Color(0xFFD64545)),
              ),
            ),
          if (wait != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Too many tries. Wait ${wait.inMinutes > 0 ? '${wait.inMinutes} min ' : ''}${wait.inSeconds % 60} s.',
                key: const ValueKey('vault-wait'),
              ),
            ),
          const SizedBox(height: 14),
          FilledButton(
            key: const ValueKey('vault-unlock'),
            style: FilledButton.styleFrom(
              backgroundColor: vaultBlue,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: wait != null || _busy ? null : _go,
            child: _busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Unlock'),
          ),
          if (widget.vault.canFingerprint)
            TextButton.icon(
              key: const ValueKey('vault-fingerprint'),
              onPressed: _phone,
              icon: const Icon(Icons.fingerprint_rounded),
              label: const Text('Use fingerprint or screen lock'),
            ),
        ],
      ),
    );
  }
}

IconData vaultIcon(VaultKind k) => switch (k) {
  VaultKind.login => Icons.person_rounded,
  VaultKind.apiKey => Icons.key_rounded,
  VaultKind.card => Icons.credit_card_rounded,
  VaultKind.loyalty => Icons.loyalty_rounded,
  VaultKind.note => Icons.sticky_note_2_rounded,
};

class _VaultList extends StatefulWidget {
  const _VaultList({required this.vault});
  final VaultStore vault;

  @override
  State<_VaultList> createState() => _VaultListState();
}

class _VaultListState extends State<_VaultList> {
  String _q = '';
  VaultKind? _kind;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final items =
        [
          for (final i in widget.vault.items)
            if ((_kind == null || i.kind == _kind) && i.matches(_q)) i,
        ]..sort((a, b) {
          if (a.favorite != b.favorite) return a.favorite ? -1 : 1;
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
    final locked = [
      for (final n in store.allNotes)
        if (n.locked && (_q.isEmpty || n.title.toLowerCase().contains(_q))) n,
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('🔐 Vault'),
        actions: [
          IconButton(
            key: const ValueKey('vault-settings'),
            tooltip: 'Vault settings',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => _settings(context),
          ),
          IconButton(
            key: const ValueKey('vault-lock'),
            tooltip: 'Lock now',
            icon: const Icon(Icons.lock_rounded),
            onPressed: widget.vault.lock,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('vault-add'),
        backgroundColor: vaultBlue,
        foregroundColor: Colors.white,
        onPressed: () => _add(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          TextField(
            key: const ValueKey('vault-search'),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: 'Search your Vault',
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final k in [null, ...VaultKind.values])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      key: ValueKey('vault-kind-${k?.name ?? 'all'}'),
                      showCheckmark: false,
                      shape: const StadiumBorder(),
                      avatar: k == null ? null : Icon(vaultIcon(k), size: 16),
                      label: Text(k == null ? 'All' : vaultKindLabel(k)),
                      selected: _kind == k,
                      onSelected: (_) => setState(() => _kind = k),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (items.isEmpty && locked.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Text(
                widget.vault.items.isEmpty
                    ? 'Nothing here yet. Tap Add for a login, API key, card '
                          'or secure note.'
                    : 'Nothing matches',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          for (final i in items)
            Card(
              key: ValueKey('vault-item-${i.id}'),
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: scheme.outlineVariant),
              ),
              elevation: 0,
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: vaultBlue.withValues(alpha: 0.1),
                  child: Icon(vaultIcon(i.kind), color: vaultBlue),
                ),
                title: Text(i.title),
                subtitle: Text(i.subtitle, maxLines: 1),
                trailing: i.favorite
                    ? const Icon(Icons.star_rounded, color: Color(0xFFE5A93B))
                    : null,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => NoTypingNet(
                      child: _ItemPage(vault: widget.vault, id: i.id),
                    ),
                  ),
                ),
              ),
            ),
          if (locked.isNotEmpty &&
              (_kind == null || _kind == VaultKind.note)) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 14, 4, 6),
              child: Text(
                'LOCKED NOTES',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                ),
              ),
            ),
            for (final n in locked)
              ListTile(
                key: ValueKey('vault-note-${n.id}'),
                leading: const Icon(Icons.lock_outline_rounded),
                title: Text(n.displayTitle),
                subtitle: const Text('Opens with your phone\'s lock'),
                onTap: () =>
                    Navigator.of(context).push(NoteEditorScreen.route(n.id)),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _add(BuildContext context) async {
    final k = await showModalBottomSheet<VaultKind>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final k in VaultKind.values)
              ListTile(
                key: ValueKey('vault-new-${k.name}'),
                leading: Icon(vaultIcon(k), color: vaultBlue),
                title: Text(vaultKindLabel(k)),
                onTap: () => Navigator.pop(s, k),
              ),
          ],
        ),
      ),
    );
    if (k == null || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NoTypingNet(
          child: VaultEditor(vault: widget.vault, kind: k),
        ),
      ),
    );
  }

  Future<void> _settings(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => NoTypingNet(child: _Settings(vault: widget.vault)),
  );
}

class _Settings extends StatefulWidget {
  const _Settings({required this.vault});
  final VaultStore vault;

  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  @override
  Widget build(BuildContext context) {
    final v = widget.vault;
    final mins = v.autoLock.inMinutes;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Vault settings',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            SwitchListTile(
              key: const ValueKey('vault-bio-switch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Unlock with fingerprint or screen lock'),
              subtitle: const Text(
                'Kept in the phone\'s secure chip; turns off by itself if '
                'a new fingerprint is added.',
              ),
              value: v.canFingerprint,
              onChanged: (on) async {
                final ok = await v.setFingerprint(on);
                if (!ok && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'This phone couldn\'t turn that on. Set a screen '
                        'lock first.',
                      ),
                    ),
                  );
                }
                if (mounted) setState(() {});
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Lock after'),
              trailing: DropdownButton<int>(
                key: const ValueKey('vault-autolock'),
                value: const [1, 2, 5, 10].contains(mins) ? mins : 2,
                items: [
                  for (final m in const [1, 2, 5, 10])
                    DropdownMenuItem(value: m, child: Text('$m min idle')),
                ],
                onChanged: (m) async {
                  if (m == null) return;
                  await v.setAutoLock(m);
                  setState(() {});
                },
              ),
            ),
            ListTile(
              key: const ValueKey('vault-change-password'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.password_rounded),
              title: const Text('Change master password'),
              onTap: () => _change(context),
            ),
            ListTile(
              key: const ValueKey('vault-erase'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.delete_forever_rounded,
                color: Color(0xFFD64545),
              ),
              title: const Text('Delete the whole Vault'),
              onTap: () => _erase(context),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _change(BuildContext context) async {
    final old = TextEditingController();
    final a = TextEditingController();
    final b = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => NoTypingNet(
        child: StatefulBuilder(
          builder: (d, set) => AlertDialog(
            title: const Text('Change master password'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Secret(controller: old, label: 'Current password'),
                const SizedBox(height: 8),
                _Secret(
                  controller: a,
                  label: 'New password (10+)',
                  onChanged: (_) => set(() {}),
                ),
                _StrengthBar(a.text),
                const SizedBox(height: 8),
                _Secret(
                  controller: b,
                  label: 'New password again',
                  onChanged: (_) => set(() {}),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: a.text.length >= 10 && a.text == b.text
                    ? () => Navigator.pop(d, true)
                    : null,
                child: const Text('Change'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true) {
      final done = await widget.vault.changePassword(old.text, a.text);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            done ? 'Master password changed' : 'The current password was wrong',
          ),
        ),
      );
    }
    old.dispose();
    a.dispose();
    b.dispose();
  }

  Future<void> _erase(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete the whole Vault?'),
        content: const Text(
          'Every login, key and card in it is gone for good. Locked notes '
          'stay in Notes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFD64545),
            ),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.vault.erase();
      if (context.mounted) Navigator.pop(context);
    }
  }
}

/// One entry: every field with Copy (secrets are wiped from the clipboard
/// after 30 s) and an eye for the hidden ones.
class _ItemPage extends StatefulWidget {
  const _ItemPage({required this.vault, required this.id});
  final VaultStore vault;
  final String id;

  @override
  State<_ItemPage> createState() => _ItemPageState();
}

class _ItemPageState extends State<_ItemPage> {
  final _shown = <int>{};

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.vault,
    builder: (context, _) {
      final item = widget.vault.items
          .where((i) => i.id == widget.id)
          .firstOrNull;
      // Locked (or deleted): back to the Vault.
      if (item == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) Navigator.of(context).maybePop();
        });
        return const Scaffold();
      }
      final scheme = Theme.of(context).colorScheme;
      return Scaffold(
        appBar: AppBar(
          title: Text(item.title),
          actions: [
            IconButton(
              tooltip: item.favorite ? 'Unstar' : 'Star',
              icon: Icon(
                item.favorite ? Icons.star_rounded : Icons.star_border_rounded,
              ),
              onPressed: () =>
                  widget.vault.put(item.copyWith(favorite: !item.favorite)),
            ),
            IconButton(
              key: const ValueKey('vault-edit'),
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_rounded),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => NoTypingNet(
                    child: VaultEditor(
                      vault: widget.vault,
                      kind: item.kind,
                      existing: item,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Text(
              vaultKindLabel(item.kind),
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            for (final (i, f) in item.fields.indexed)
              if (f.value.isNotEmpty)
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: scheme.outlineVariant),
                  ),
                  child: ListTile(
                    key: ValueKey('vault-field-$i'),
                    title: Text(
                      f.label,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    subtitle: Text(
                      f.secret && !_shown.contains(i)
                          ? '•' * f.value.length.clamp(6, 16)
                          : f.value,
                      style: const TextStyle(
                        fontSize: 16,
                        fontFamily: 'monospace',
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (f.secret)
                          IconButton(
                            key: ValueKey('vault-eye-$i'),
                            tooltip: _shown.contains(i) ? 'Hide' : 'Show',
                            icon: Icon(
                              _shown.contains(i)
                                  ? Icons.visibility_off_rounded
                                  : Icons.visibility_rounded,
                            ),
                            onPressed: () => setState(
                              () => _shown.contains(i)
                                  ? _shown.remove(i)
                                  : _shown.add(i),
                            ),
                          ),
                        IconButton(
                          key: ValueKey('vault-copy-$i'),
                          tooltip: 'Copy',
                          icon: const Icon(Icons.copy_rounded),
                          onPressed: () async {
                            await VaultKey.copySecret(f.label, f.value);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    f.secret
                                        ? '${f.label} copied · cleared in 30 s'
                                        : '${f.label} copied',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
            if (item.notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Notes', style: TextStyle(color: scheme.onSurfaceVariant)),
              SelectableText(item.notes),
            ],
            const SizedBox(height: 18),
            TextButton.icon(
              key: const ValueKey('vault-delete'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFD64545),
              ),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (d) => AlertDialog(
                    title: Text('Delete ${item.title}?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(d, false),
                        child: const Text('Keep'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(d, true),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                );
                if (ok == true) await widget.vault.remove(item.id);
              },
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Delete'),
            ),
          ],
        ),
      );
    },
  );
}

/// Add or edit an entry. A secret field gets a 🎲 generator.
class VaultEditor extends StatefulWidget {
  const VaultEditor({
    super.key,
    required this.vault,
    required this.kind,
    this.existing,
  });
  final VaultStore vault;
  final VaultKind kind;
  final VaultItem? existing;

  @override
  State<VaultEditor> createState() => _VaultEditorState();
}

class _VaultEditorState extends State<VaultEditor> {
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _notes = TextEditingController(text: widget.existing?.notes);
  late final List<(String, bool, TextEditingController)> _fields = [
    if (widget.existing case final e?)
      for (final f in e.fields)
        (f.label, f.secret, TextEditingController(text: f.value))
    else
      for (final (l, s) in vaultTemplate(widget.kind))
        (l, s, TextEditingController()),
  ];

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    for (final f in _fields) {
      f.$3.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final t = _title.text.trim();
    if (t.isEmpty) return;
    final store = StoreScope.read(context);
    final e = widget.existing;
    final fields = [
      for (final (l, s, c) in _fields) VaultField(l, c.text.trim(), secret: s),
    ];
    await widget.vault.put(
      e?.copyWith(
            title: t,
            fields: fields,
            notes: _notes.text.trim(),
            changed: store.now,
          ) ??
          VaultItem(
            id: 'v${store.now.microsecondsSinceEpoch}',
            kind: widget.kind,
            title: t,
            fields: fields,
            notes: _notes.text.trim(),
            changed: store.now,
          ),
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _addField() async {
    final c = TextEditingController();
    var secret = false;
    final label = await showDialog<String>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('Add a field'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: c,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Name (e.g. Recovery code)',
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: secret,
                onChanged: (v) => set(() => secret = v ?? false),
                title: const Text('Hide it (secret)'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, c.text.trim()),
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    c.dispose();
    if (label == null || label.isEmpty) return;
    setState(() => _fields.add((label, secret, TextEditingController())));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.existing == null
            ? 'New ${vaultKindLabel(widget.kind).toLowerCase()}'
            : 'Edit',
      ),
      actions: [
        TextButton(
          key: const ValueKey('vault-save'),
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        TextField(
          key: const ValueKey('vault-title'),
          controller: _title,
          autocorrect: false,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Name (e.g. Netflix, Steam API, Chase Visa)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        for (final (i, (label, secret, c)) in _fields.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: secret
                ? Row(
                    children: [
                      Expanded(
                        child: _Secret(
                          key: ValueKey('vault-f-$i'),
                          controller: c,
                          label: label,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      if (label == 'Password' || label == 'Key')
                        IconButton(
                          key: ValueKey('vault-gen-$i'),
                          tooltip: 'Make a strong one',
                          icon: const Icon(Icons.casino_rounded),
                          onPressed: () => setState(
                            () => c.text = generatePassword(
                              length: label == 'Key' ? 32 : 20,
                              symbols: label != 'Key',
                            ),
                          ),
                        ),
                    ],
                  )
                : TextField(
                    key: ValueKey('vault-f-$i'),
                    controller: c,
                    autocorrect: false,
                    enableSuggestions: false,
                    enableIMEPersonalizedLearning: false,
                    keyboardType: label == 'Card number'
                        ? TextInputType.number
                        : TextInputType.text,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: label,
                      border: const OutlineInputBorder(),
                    ),
                  ),
          ),
        if (_fields.where((f) => f.$1 == 'Card number').firstOrNull
            case final f?
            when f.$3.text.replaceAll(RegExp(r'\D'), '').length >= 12)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              luhnOk(f.$3.text)
                  ? '✓ ${cardBrand(f.$3.text.replaceAll(RegExp(r'\D'), ''))} number looks right'
                  : 'That card number has a typo somewhere',
              key: const ValueKey('vault-luhn'),
              style: TextStyle(
                color: luhnOk(f.$3.text)
                    ? const Color(0xFF2EAD6B)
                    : const Color(0xFFD64545),
              ),
            ),
          ),
        if (_fields.where((f) => f.$1 == 'Password').firstOrNull case final f?
            when f.$3.text.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _StrengthBar(f.$3.text),
          ),
        TextButton.icon(
          key: const ValueKey('vault-add-field'),
          onPressed: _addField,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add a field'),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('vault-notes'),
          controller: _notes,
          minLines: widget.kind == VaultKind.note ? 6 : 2,
          maxLines: null,
          autocorrect: false,
          enableIMEPersonalizedLearning: false,
          decoration: const InputDecoration(
            labelText: 'Notes',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    ),
  );
}
