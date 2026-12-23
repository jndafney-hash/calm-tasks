# Calm Tasks money server (Plaid on your own Cloudflare Worker)

Calm Tasks never holds your Plaid keys or your banks' access. They live here,
on a free Cloudflare Worker that only you control. The app has just this
server's address and a long app key. The app's Money › ⚙ › "Set up your
server" shows the same steps, with buttons that make and copy the keys.

1. **Plaid keys.** Sign up at dashboard.plaid.com. Under Developers › Keys,
   copy `client_id` and the **Sandbox** secret (pretend banks, free).
2. **Worker.** At dash.cloudflare.com (free plan): Compute (Workers) ›
   Create › Start with Hello World, name it `calm-money`, Deploy. Edit code,
   replace everything with [`worker.js`](worker.js), Deploy.
3. **Vault.** Storage & Databases › KV › Create `calm-money-tokens`. In the
   Worker: Settings › Bindings › Add › KV namespace, variable `TOKENS`.
4. **Secrets.** Worker › Settings › Variables and Secrets, type *Secret*:
   - `PLAID_CLIENT_ID`: your client_id
   - `PLAID_SECRET`: the Sandbox secret
   - `PLAID_ENV`: `sandbox`
   - `APP_KEY`: from the app's "Copy APP_KEY" (at least 32 characters)
   - `ENC_KEY`: from the app's "Copy ENC_KEY" (32 random bytes, base64)
5. **Connect.** In the app, paste the Worker's `https://….workers.dev`
   address, Save, then "Connect a bank". In Sandbox, sign in with
   `user_good` / `pass_good`.
6. **Real banks.** Request Production access in Plaid's dashboard. Once
   approved, set `PLAID_SECRET` to the Production secret and `PLAID_ENV` to
   `production`. Check Plaid's pricing in the dashboard first.

Using wrangler instead: `wrangler kv namespace create TOKENS`, put the id in
a `wrangler.toml` binding, `wrangler secret put <NAME>` for each secret,
`wrangler deploy`.

## What it does

All routes are `POST` with `Authorization: Bearer <APP_KEY>`. A wrong key
gets the same 401 after a short pause.

| Route | Does |
|---|---|
| `/link-token` | Plaid Link token (transactions, liabilities optional); with `item_id`, signs in again to that bank |
| `/exchange` | public token → access token, stored AES-GCM encrypted in KV; returns only the item id |
| `/items` | your linked banks |
| `/sync` | `transactions/sync` per bank from the app's cursors |
| `/accounts` | balances + debt details (APR, minimum, due date) |
| `/remove` | unlinks the bank at Plaid and deletes its token |

Nothing is logged. Access is read-only: nothing can move money. Never
commit your secrets (this repo is public). They belong only in the Worker's
settings.
