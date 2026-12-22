# Waiting on — requests to other teams, and upstream fixes

> One list of everything the app is waiting for from someone else. When you send a request, add it
> here; when you check one, update its **Checked** line; when it lands, record how and move it to
> **Done** at the bottom. Last checked: **2026-12-15**; the bdk-android fix landed 2026-12-22 (see Done).

## Requests we made

### 1. Mainnet CoinNews indexer — L2L

- **Asked:** 2026-12-15, by Jake, to the L2L devs.
- **What:** run a `coinnews.v1` indexer for eCash mainnet and publish its URL in the remote config as
  `services.coinnews.url` under the `ecash` network at `https://dev.ecash.com/config`.
- **Why:** the Dashboard's Coin News section and the CoinNews screens only work where an indexer is
  published. Today that's L2L Signet only; eCash mainnet shows "Coin News isn't live on eCash yet".
- **When it lands:** no app update needed — installed apps pick the URL up on their next config fetch
  (`CoinNewsEndpointRegistry`, `CoinNewsAvailability`, `DashboardCoinNewsGate`). Before calling it
  done, check the URL answers the `coinnews.v1` feed, then test reading and posting on mainnet.
- **How to check:** `curl -s https://dev.ecash.com/config` → the `ecash` entry's
  `services.coinnews.url` is non-null.
- **Checked 2026-12-15:** `"coinnews": {"url": null}` for `ecash` (and `betanet`); only `signet` has one.

### 2. Withdrawal-batch contents route — drivechain-esplora (sidechain index)

- **Asked:** ~2026-12-09, to the maintainer of `github.com/octobocto/drivechain-esplora`.
- **What:** `GET /drivechain/withdrawals/{m6id}` — the full contents of one BIP300 withdrawal batch:
  number of withdrawals, total, each mainchain payout address and amount, the mainchain fee. Either
  pass through the Thunder node's `get_withdrawal_bundle(m6id)`, or list the outputs the index already
  records for that batch (`bundle_spends`, keyed by m6id).
- **Why:** a batch proposal on the mainchain carries only a hash (the m6id), so neither the mainchain
  nor the enforcer knows what's in a batch until it pays out. Only the sidechain side does. Without the
  route, the Sidechains screen can show a batch's votes and timing and which batch took *your*
  withdrawal, but not the batch itself.
- **How to check:** `curl -s https://seed.ecash.eu.com/thunder/drivechain/withdrawals/<m6id>` returns
  JSON rather than 404; or a commit/PR in the repo adding the route.
- **Checked 2026-12-15:** 404. No commit or PR adds it. Groundwork: open PR #17 (2026-12-12,
  "index: read thunder from upstream RPCs", not merged) makes the index read bundle spends from the
  node's `get_withdrawal_bundle` — tested on Signet only, and it adds no route.

### 3. zSide shielded balances — three asks

The full request, with the node maintainer's answers, is in the zSide spike commit, not on main:
`git show 0601772:docs/zside-shielded-backend-request.md`. Sent 2026-12-02 (node) and 2026-12-04
(index). Needed before the wallet can show shielded zSide balances; transparent zSide doesn't need them.

**3a. Node: Borsh decoding for `Transaction`** — `github.com/iwakura-rein/thunder-orchard`
- **What:** `BorshDeserialize` on `Transaction` (or a public `Transaction::from_canonical_bytes`), so we
  can decode the Orchard bundle from a raw transaction (`/tx/{txid}/hex`).
- **Status:** the maintainer agreed on 2026-12-04 to add it. **Checked 2026-12-15:** not done — last
  commit is still `61181fe` (0.19.3, 2026-11-25), the commit our spike pins; no PR or branch for it.

**3b. Index: compact Orchard actions by block range (+ mempool)** — drivechain-esplora
- **What:** `GET /orchard/blocks/{start}[/{end}]` (range-capped) and `GET /orchard/mempool`, serving
  each action's nullifier, commitment, ephemeral key and compact ciphertext — lightwalletd-style, so a
  phone can scan without downloading whole ~9 KB transactions. Also: report the bundle's
  `value_balance` in `/tx/{txid}` JSON (a shield currently shows up as a fee).
- **Status:** the operator said they'd look, no commitment. **Checked 2026-12-15:** routes 404 on
  `https://seed.ecash.eu.com/zside`; no repo work.

**3c. Index: the note-commitment tree frontier at a height** — drivechain-esplora (+ node)
- **What:** `GET /orchard/frontier/{height}` → `{height, tree_size, frontier}`, so a wallet can start
  its witness from a recent checkpoint instead of from genesis.
- **⚠️ Not fully asked yet:** the index can't build this on its own — it's written in Go, which has no
  Sinsemilla hash. The node stores a frontier per block but has **no RPC exposing it**. So this needs
  a new node RPC first. We found this 2026-12-08 and haven't told either maintainer.
- **Checked 2026-12-15:** 404.

### 4. Older, nice-to-have asks — drivechain-esplora

From the 2026-09 request (`docs/archive/drivechain-esplora-request.md`), none blocking:
- a batch address route (sync is one request per address today);
- rate limits we should respect;
- whether the enforcer behind `/drivechain/*` is permanent;
- whether a human-facing explorer will exist (`explorerTxTemplate` points at the index's JSON `/tx`).

## Upstream fixes we're waiting for (not our requests)

### zSide mainnet seed stalled — `iwakura-rein/thunder-orchard#54`

- **Issue:** BMM commitments for slot 98 since mainchain block 986,756, but the public seed stayed at
  block 117. Open since 2026-12-04.
- **Checked 2026-12-15:** still open, but the zSide index tip has moved to 285 — check whether the
  seed has recovered.

## Done

### bdk-android 16 KB page alignment — Play uploads unblocked (2026-12-22)

`bitcoindevkit/bdk-ffi#1172`: bdk-android 3.2.0's `libbdkffi.so` was 4 KB-aligned, which Play
rejects. Fixed in **bdk-android 3.2.1** (published 2026-12-16; only the alignment fix + version bump
over 3.2.0, no Rust change). Upgraded 2026-12-22: WalletService + app tests green, all 41 `.so` in
the release APK ≥ 16 KB aligned, installed over 1.5.3 (50) on the Saga — wallets and balances load.
bdk-swift stays 3.2.0 (iOS was never affected).
