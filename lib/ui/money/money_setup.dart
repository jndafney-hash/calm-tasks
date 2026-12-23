import 'package:material_ui/material_ui.dart';

import '../../data/money_store.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import '../widgets/bubble_card.dart';
import '../widgets/copy_text.dart';
import 'money_screen.dart';

/// Banks and the private server: the step-by-step setup, your server's
/// address + app key, linked banks, and the lock.
class MoneySetupScreen extends StatefulWidget {
  const MoneySetupScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const MoneySetupScreen());

  @override
  State<MoneySetupScreen> createState() => _MoneySetupScreenState();
}

class _MoneySetupScreenState extends State<MoneySetupScreen> {
  late final MoneyStore _m = MoneyStore.of(StoreScope.read(context));
  late final _url = TextEditingController(text: _m.server);
  late final _key = TextEditingController(
    text: _m.connected
        ? ''
        : (StoreScope.read(context).pref('money_key') ?? ''),
  );

  /// Made once per visit, so the two copies match.
  late final String _appKey = MoneyStore.newKey();
  late final String _vaultKey = MoneyStore.newKey(vault: true);

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: _m,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Banks')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            if (_m.connected) ...[
              Text('Your banks', style: text.titleMedium),
              for (final b in _m.banks)
                ListTile(
                  key: ValueKey('bank-${b.id}'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    b.error == null
                        ? Icons.account_balance_rounded
                        : Icons.error_outline_rounded,
                    color: b.error == null ? moneyGreen : scheme.error,
                  ),
                  title: Text(b.name),
                  subtitle: b.error == null
                      ? null
                      : Text(
                          b.error == 'ITEM_LOGIN_REQUIRED'
                              ? 'Tap to sign in again'
                              : 'Problem: ${b.error}',
                        ),
                  onTap: b.error == null
                      ? null
                      : () => connectBank(context, itemId: b.id),
                  trailing: IconButton(
                    tooltip: 'Unlink',
                    icon: const Icon(Icons.link_off_rounded),
                    onPressed: () => _unlink(b.id, b.name),
                  ),
                ),
              const SizedBox(height: 6),
              FilledButton.icon(
                key: const ValueKey('bank-connect'),
                onPressed: () => connectBank(context),
                icon: const Icon(Icons.add_card_rounded),
                label: const Text('Connect a bank'),
              ),
              const SizedBox(height: 20),
            ],
            BubbleCard(
              tint: moneyGreen,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('How it stays safe', style: text.titleSmall),
                    const SizedBox(height: 4),
                    const Text(
                      '• You sign in to your bank on Plaid’s screens: Calm '
                      'Tasks never sees your bank password.\n'
                      '• Your Plaid keys and the banks’ access live only on '
                      'your own server, encrypted. This phone has just the '
                      'server’s address and a long app key.\n'
                      '• Money can ask for your phone’s lock (below).\n'
                      '• Read-only: nothing here can move money.',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            ExpansionTile(
              key: const ValueKey('money-steps'),
              initiallyExpanded: !_m.connected,
              tilePadding: EdgeInsets.zero,
              title: Text('Set up your server', style: text.titleMedium),
              subtitle: const Text('About 15 minutes, once. Free to try.'),
              children: [
                _Step(
                  1,
                  'Get Plaid keys',
                  'Sign up at dashboard.plaid.com. Under Developers › Keys, '
                      'copy your client_id and the Sandbox secret. Sandbox '
                      'uses pretend banks so you can try everything free.',
                  link: (
                    'Open Plaid',
                    'https://dashboard.plaid.com/developers/keys',
                  ),
                ),
                _Step(
                  2,
                  'Make the server',
                  'Sign up at dash.cloudflare.com (free plan). Go to Compute '
                      '(Workers) › Create › Start with Hello World, name it '
                      'calm-money, Deploy. Then Edit code, delete what’s '
                      'there, paste worker.js from the link below, Deploy.',
                  link: (
                    'Open worker.js',
                    'https://github.com/jndafney-hash/calm-tasks/blob/main/server/plaid-worker/worker.js',
                  ),
                ),
                _Step(
                  3,
                  'Give it a vault',
                  'Storage & Databases › KV › Create, name it calm-money-tokens. '
                      'Back in your Worker: Settings › Bindings › Add › KV '
                      'namespace, variable name TOKENS, pick calm-money-tokens.',
                ),
                _Step(
                  4,
                  'Add the secrets',
                  'Worker › Settings › Variables and Secrets › Add, type '
                      'Secret, one each:\n'
                      'PLAID_CLIENT_ID = your client_id\n'
                      'PLAID_SECRET = your Sandbox secret\n'
                      'PLAID_ENV = sandbox\n'
                      'APP_KEY and ENC_KEY = copy from here:',
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 40, bottom: 12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ActionChip(
                        key: const ValueKey('copy-app-key'),
                        shape: const StadiumBorder(),
                        avatar: const Icon(Icons.key_rounded, size: 18),
                        label: const Text('Copy APP_KEY'),
                        onPressed: () {
                          _key.text = _appKey;
                          copyText(context, _appKey, what: 'APP_KEY');
                        },
                      ),
                      ActionChip(
                        key: const ValueKey('copy-enc-key'),
                        shape: const StadiumBorder(),
                        avatar: const Icon(Icons.lock_rounded, size: 18),
                        label: const Text('Copy ENC_KEY'),
                        onPressed: () =>
                            copyText(context, _vaultKey, what: 'ENC_KEY'),
                      ),
                    ],
                  ),
                ),
                const _Step(
                  5,
                  'Connect the app',
                  'Copy the Worker’s address (…workers.dev) into Server '
                      'below. APP_KEY fills in by itself when you copy it. '
                      'Save, then Connect a bank. In Sandbox sign in with '
                      'user_good / pass_good.',
                ),
                const _Step(
                  6,
                  'Real banks',
                  'In Plaid’s dashboard, request Production access and fill '
                      'in the questions (personal use). Once approved, change '
                      'PLAID_SECRET to the Production secret and PLAID_ENV to '
                      'production. Plaid lists its prices there; check them '
                      'before you link real banks.',
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('money-server'),
              controller: _url,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Server',
                hintText: 'https://calm-money.you.workers.dev',
              ),
            ),
            TextField(
              key: const ValueKey('money-key'),
              controller: _key,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'App key',
                hintText: _m.connected ? 'Saved (type to change)' : 'APP_KEY',
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                key: const ValueKey('money-save'),
                onPressed: _save,
                child: const Text('Save'),
              ),
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              key: const ValueKey('money-lock'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Ask for my phone’s lock'),
              subtitle: const Text('Fingerprint or PIN before Money opens'),
              value: _m.locked,
              onChanged: _m.setLocked,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    var key = _key.text.trim();
    if (key.isEmpty && _m.connected) {
      key = StoreScope.read(context).pref('money_key') ?? '';
    }
    final url = _url.text.trim();
    if (!url.startsWith('https://') && url.contains('://')) {
      messenger.showSnackBar(
        const SnackBar(content: Text('The server must start with https://')),
      );
      return;
    }
    if (key.length < 32) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('That app key is too short: use Copy APP_KEY'),
        ),
      );
      return;
    }
    await _m.setServer(url, key);
    FocusManager.instance.primaryFocus?.unfocus();
    _key.clear();
    messenger.showSnackBar(const SnackBar(content: Text('Saved')));
  }

  Future<void> _unlink(String id, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Unlink $name?'),
        content: const Text(
          'Your server and Plaid forget this bank. Its past transactions '
          'stay in your ledger.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Unlink'),
          ),
        ],
      ),
    );
    if (ok == true) await _m.removeBank(id);
  }
}

class _Step extends StatelessWidget {
  const _Step(this.n, this.title, this.body, {this.link});
  final int n;
  final String title;
  final String body;
  final (String, String)? link;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: moneyGreen.withValues(alpha: 0.16),
          child: Text(
            '$n',
            style: const TextStyle(
              color: moneyGreen,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(body),
              if (link != null)
                TextButton.icon(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () => Links.open(Uri.parse(link!.$2)),
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: Text(link!.$1),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
