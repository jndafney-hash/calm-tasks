// Calm Tasks money server: a Cloudflare Worker you own.
//
// It keeps your Plaid keys and your banks' access tokens, so they never sit
// on the phone. The app talks only to this worker, with your own long app
// key. Nothing is logged. See SETUP.md.
//
// Secrets (Worker › Settings › Variables and Secrets, type "Secret"):
//   PLAID_CLIENT_ID, PLAID_SECRET  from dashboard.plaid.com › Developers › Keys
//   PLAID_ENV                      "sandbox" to try it, "production" for real banks
//   APP_KEY                        the app key Calm Tasks makes for you
//   ENC_KEY                        the vault key Calm Tasks makes for you
// Binding (Worker › Settings › Bindings › KV namespace): TOKENS

const ANDROID_PACKAGE = 'com.calmtasks.calm_tasks';

export default {
  async fetch(request, env) {
    try {
      if (request.method !== 'POST') return json({ error: 'not_found' }, 404);
      if (!(await authorized(request, env))) {
        // Same answer and a pause for any wrong key.
        await new Promise((r) => setTimeout(r, 400));
        return json({ error: 'unauthorized' }, 401);
      }
      const path = new URL(request.url).pathname;
      const body = await request.json().catch(() => ({}));
      const route = ROUTES[path];
      if (!route) return json({ error: 'not_found' }, 404);
      return json(await route(env, body));
    } catch (e) {
      // Plaid's own error code only (never tokens or request bodies).
      return json(
        { error: e.code || 'server_error', message: e.display || '' },
        e.status || 500,
      );
    }
  },
};

const ROUTES = {
  // Starts Plaid Link. With item_id: fix a bank that needs signing in again.
  '/link-token': async (env, b) => {
    const base = {
      client_name: 'Calm Tasks',
      language: 'en',
      country_codes: ['US'],
      user: { client_user_id: 'calm-tasks-owner' },
      android_package_name: ANDROID_PACKAGE,
    };
    if (b.item_id) {
      const item = await loadItem(env, b.item_id);
      const r = await plaid(env, '/link/token/create', {
        ...base,
        access_token: item.token,
      });
      return { link_token: r.link_token };
    }
    const r = await plaid(env, '/link/token/create', {
      ...base,
      products: ['transactions'],
      optional_products: ['liabilities'],
      transactions: { days_requested: 365 },
    });
    return { link_token: r.link_token };
  },

  // After Link: trade the one-time public token for the access token, and
  // keep that here (encrypted). The app gets the item id only.
  '/exchange': async (env, b) => {
    if (typeof b.public_token !== 'string') throw err('bad_request', 400);
    const r = await plaid(env, '/item/public_token/exchange', {
      public_token: b.public_token,
    });
    await saveItem(env, r.item_id, {
      token: r.access_token,
      name: String(b.institution || 'Bank').slice(0, 80),
    });
    return { item_id: r.item_id };
  },

  // Your linked banks.
  '/items': async (env) => {
    const list = await env.TOKENS.list({ prefix: 'item:' });
    const items = [];
    for (const k of list.keys) {
      const id = k.name.slice(5);
      const it = await loadItem(env, id);
      items.push({ item_id: id, name: it.name });
    }
    return { items };
  },

  // New, changed and removed transactions since each bank's cursor.
  '/sync': async (env, b) => {
    const cursors = b.cursors && typeof b.cursors === 'object' ? b.cursors : {};
    const out = { items: [] };
    const list = await env.TOKENS.list({ prefix: 'item:' });
    for (const k of list.keys) {
      const id = k.name.slice(5);
      const it = await loadItem(env, id);
      let cursor = typeof cursors[id] === 'string' ? cursors[id] : undefined;
      const added = [], modified = [], removed = [];
      let accounts = [];
      try {
        for (let page = 0; page < 20; page++) {
          const r = await plaid(env, '/transactions/sync', {
            access_token: it.token,
            ...(cursor ? { cursor } : {}),
            count: 500,
          });
          added.push(...r.added.map(slimTxn));
          modified.push(...r.modified.map(slimTxn));
          removed.push(...r.removed.map((x) => x.transaction_id));
          accounts = r.accounts || accounts;
          cursor = r.next_cursor;
          if (!r.has_more) break;
        }
        out.items.push({
          item_id: id,
          name: it.name,
          cursor,
          added,
          modified,
          removed,
          accounts: accounts.map(slimAccount),
        });
      } catch (e) {
        out.items.push({ item_id: id, name: it.name, error: e.code || 'error' });
      }
    }
    return out;
  },

  // Balances (as of Plaid's last update) and debts.
  '/accounts': async (env) => {
    const out = { accounts: [], liabilities: {}, errors: [] };
    const list = await env.TOKENS.list({ prefix: 'item:' });
    for (const k of list.keys) {
      const id = k.name.slice(5);
      const it = await loadItem(env, id);
      try {
        const r = await plaid(env, '/accounts/get', { access_token: it.token });
        out.accounts.push(
          ...r.accounts.map((a) => ({ ...slimAccount(a), item_id: id, bank: it.name })),
        );
      } catch (e) {
        out.errors.push({ item_id: id, name: it.name, error: e.code || 'error' });
        continue;
      }
      try {
        const l = await plaid(env, '/liabilities/get', { access_token: it.token });
        for (const c of l.liabilities.credit || []) {
          out.liabilities[c.account_id] = {
            kind: 'credit',
            apr: (c.aprs || []).find((a) => a.apr_type === 'purchase_apr')?.apr_percentage ?? null,
            minimum: c.minimum_payment_amount ?? null,
            due: c.next_payment_due_date ?? null,
            last_paid: c.last_payment_amount ?? null,
          };
        }
        for (const s of l.liabilities.student || []) {
          out.liabilities[s.account_id] = {
            kind: 'student',
            apr: s.interest_rate_percentage ?? null,
            minimum: s.minimum_payment_amount ?? null,
            due: s.next_payment_due_date ?? null,
          };
        }
        for (const m of l.liabilities.mortgage || []) {
          out.liabilities[m.account_id] = {
            kind: 'mortgage',
            apr: m.interest_rate?.percentage ?? null,
            minimum: m.next_monthly_payment ?? null,
            due: m.next_payment_due_date ?? null,
          };
        }
      } catch (_) {
        // This bank doesn't share debt details: balances still work.
      }
    }
    return out;
  },

  // Unlink a bank: Plaid forgets the access, and so does this worker.
  '/remove': async (env, b) => {
    const it = await loadItem(env, b.item_id);
    await plaid(env, '/item/remove', { access_token: it.token }).catch(() => {});
    await env.TOKENS.delete('item:' + b.item_id);
    return { ok: true };
  },
};

// Only what the app needs.
function slimTxn(t) {
  const pfc = t.personal_finance_category || {};
  return {
    id: t.transaction_id,
    account: t.account_id,
    amount: t.amount, // Plaid: positive = money out
    date: t.date,
    name: t.merchant_name || t.name,
    raw: t.name,
    pending: !!t.pending,
    cat: pfc.primary || null,
    sub: pfc.detailed || null,
    logo: t.logo_url || null,
  };
}

function slimAccount(a) {
  return {
    id: a.account_id,
    name: a.official_name || a.name,
    mask: a.mask || '',
    type: a.type,
    subtype: a.subtype,
    current: a.balances?.current ?? null,
    available: a.balances?.available ?? null,
    limit: a.balances?.limit ?? null,
  };
}

async function plaid(env, path, body) {
  const host = env.PLAID_ENV === 'production' ? 'production' : 'sandbox';
  const res = await fetch(`https://${host}.plaid.com${path}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      client_id: env.PLAID_CLIENT_ID,
      secret: env.PLAID_SECRET,
      ...body,
    }),
  });
  const j = await res.json();
  if (!res.ok) {
    throw err(j.error_code || 'plaid_error', res.status, j.display_message);
  }
  return j;
}

function err(code, status, display) {
  const e = new Error(code);
  e.code = code;
  e.status = status;
  e.display = display || '';
  return e;
}

function json(obj, status = 200) {
  return new Response(JSON.stringify(obj), {
    status,
    headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  });
}

async function authorized(request, env) {
  const got = (request.headers.get('Authorization') || '').replace(/^Bearer /, '');
  if (!env.APP_KEY || env.APP_KEY.length < 32 || !got) return false;
  const enc = new TextEncoder();
  const [a, b] = await Promise.all([
    crypto.subtle.digest('SHA-256', enc.encode(got)),
    crypto.subtle.digest('SHA-256', enc.encode(env.APP_KEY)),
  ]);
  return crypto.subtle.timingSafeEqual(a, b);
}

// Access tokens are encrypted (AES-GCM, ENC_KEY) before they're stored.
async function vaultKey(env) {
  const raw = Uint8Array.from(atob(env.ENC_KEY), (c) => c.charCodeAt(0));
  if (raw.length !== 32) throw err('enc_key_invalid', 500);
  return crypto.subtle.importKey('raw', raw, 'AES-GCM', false, ['encrypt', 'decrypt']);
}

async function saveItem(env, id, item) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const data = await crypto.subtle.encrypt(
    { name: 'AES-GCM', iv },
    await vaultKey(env),
    new TextEncoder().encode(item.token),
  );
  await env.TOKENS.put(
    'item:' + id,
    JSON.stringify({ name: item.name, iv: b64(iv), t: b64(new Uint8Array(data)) }),
  );
}

async function loadItem(env, id) {
  if (typeof id !== 'string') throw err('bad_request', 400);
  const raw = await env.TOKENS.get('item:' + id);
  if (!raw) throw err('item_not_found', 404);
  const j = JSON.parse(raw);
  const plain = await crypto.subtle.decrypt(
    { name: 'AES-GCM', iv: unb64(j.iv) },
    await vaultKey(env),
    unb64(j.t),
  );
  return { name: j.name, token: new TextDecoder().decode(plain) };
}

function b64(bytes) {
  let s = '';
  for (const x of bytes) s += String.fromCharCode(x);
  return btoa(s);
}

function unb64(s) {
  return Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
}
