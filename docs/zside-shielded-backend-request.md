# zSide shielded balances — what a mobile wallet needs from the index (and one node ask)

**To:** drivechain-esplora maintainer (`github.com/octobocto/drivechain-esplora`), and the
thunder-orchard maintainer for one small item
**From:** eCash.com Wallet (mobile) · **Drafted:** 2026-12-02 · **Against:** thunder-orchard @ `61181fe`
(0.19.3); the index deployed at `https://seed.ecash.eu.com/zside`

> **Status (2026-12-04):** the node half (Ask 1 + Questions 1–3) was sent to the thunder-orchard
> maintainer and **answered**, see "Node maintainer's answers" at the end. The index half (Asks 2–3,
> Question 4, plus whether the mempool snapshot can show two transactions spending the same nullifier)
> was sent too; on 2026-12-04 the operator said they'd look into it, with no commitment yet. Written during the Orchard FFI spike (branch `zside-orchard-ffi-spike`,
> `Packages/ZSideFFI/README.md`).

## Where we are

We can already build zSide transactions on the phone. The wallet links the node's own
`thunder_orchard_types` crate (Rust, through a C interface). On an Android emulator and the iOS simulator it
derives the same shielded addresses as the node's wallet, and builds and proves a shield transaction
that the node's `verify_authorized_transaction` accepts. A warm proof takes ~1.5–2.5 s.

**Building a shielded transaction is solved. Reading the chain is the blocker.** A light wallet has to:

1. **Find its notes:** trial-decrypt every Orchard action on the chain with its incoming viewing key.
2. **See its notes spent:** know every nullifier the chain has revealed.
3. **Prove a note exists when it spends it:** keep a Merkle witness against an anchor the node accepts.
   The node accepts any end-of-block root it has recorded (`validate_orchard_anchor` /
   `historical_roots`). A client gets those by appending every `cmx` in chain order (blocks in order,
   transactions in block order, actions in bundle order, as `connect_orchard` does) to its own tree.
4. **Do it on mobile data:** not by downloading whole transactions. A 2-action transaction is ~9.2 KB,
   and almost all of that is the proof, which a wallet never needs to scan.

The transparent side needs nothing new: the current address routes already cover it.

## What exists today

- `/tx/{txid}` JSON **drops the Orchard bundle**. A shield transaction therefore shows its whole shielded
  amount as `fee` (block 10: 100,000,000 sats "fee"), and an unshield looks like an output with no
  inputs. Worth fixing for every client, not just ours (see Ask 2's last point).
- `/tx/{txid}/hex` **does** carry the full bundle (9,219 bytes for `b4f6d0d1…`, the node's Borsh).
  So in principle a client can scan today with `/block/{hash}/txids` plus one `/hex` per transaction.
  Two problems: it downloads every proof, and it needs a Borsh **decoder** for the bundle (Ask 1).

## Ask 1 (node, small): Borsh decoding for `Transaction`

`thunder_orchard_types::Transaction` and the Orchard `Bundle` derive `BorshSerialize` but not
`BorshDeserialize`. With a decoder (a derive, or a single public `Transaction::from_canonical_bytes`), any
client could read `/tx/{txid}/hex` with the node's own code instead of re-implementing the bundle
layout. That alone gives us a correct (if heavy) scanning path with no index change.

## Ask 2 (index, the real one): compact Orchard actions by block range

Lightwalletd's compact-block idea, in this API's style (JSON over HTTPS, no gRPC needed):

```
GET /orchard/blocks/{start_height}[/{end_height}]      (cap the range, e.g. 1,000 blocks)

[
  {
    "height": 21, "hash": "…", "time": …,
    "orchard_tree_size": 42,          // commitments in the tree after this block
    "orchard_root": "…",              // end-of-block root (an anchor the node accepts)
    "txs": [
      {
        "txid": "…", "index": 0,
        "actions": [
          { "nullifier": "…", "cmx": "…", "ephemeral_key": "…",
            "ciphertext": "…" }       // first 52 bytes of enc_ciphertext only
        ]
      }
    ]
  }
]
```

- **52 bytes of ciphertext** is enough to trial-decrypt (note plaintext without the memo). A matched
  transaction is then fetched whole through `/tx/{txid}/hex`, for the memo and to show it in history.
- Only blocks with at least one action need to carry `txs`. Sending `orchard_tree_size` and
  `orchard_root` for every block lets a client check its own tree against yours block by block.
- **Mempool:** `GET /orchard/mempool` in the same action shape. It shows an incoming shielded payment
  before it confirms, the same thing the transparent routes already do.
- **While you're in there:** have `/tx/{txid}` JSON report the bundle's `value_balance`, so a shield
  stops looking like a fee. Every client would benefit.

**Privacy:** this route takes no address and no key. Every client downloads the same data and the
matching happens on the phone, so the index learns nothing about which notes belong to whom. That is
better than the transparent side, where each address query identifies the wallet's addresses.

## Ask 3 (index, smaller): the tree frontier at a height

```
GET /orchard/frontier/{height}   →  { "height": …, "tree_size": …, "frontier": "<hex>" }
```

A wallet restored from a seed whose birthday is known can then start scanning at that height instead of
block 0. Not urgent while the chain is ~70 blocks long, and important once it isn't. The frontier
serialization should be whatever `incrementalmerkletree`/the node already persists, documented once.

## Questions

1. **Anchors:** is every historical root accepted for good, or will there be a window (e.g. last N
   blocks)? Our wallet will anchor a few blocks behind the tip, as the node wallet does
   (`ANCHOR_CHECKPOINT_DEPTH = 3`). We'd like to know if old anchors can stop working. Also: are roots
   from blocks that were later disconnected removed (`rollback.rs`)?
2. **Commitment order:** can we rely on "blocks in order → transactions in block order → actions in
   bundle order" as the whole rule? Do coinbases, deposits or bundle returns ever add Orchard
   commitments? (We read `connect_orchard` as no.)
3. **Mempool conflicts:** with two mempool transactions revealing the same nullifier, which one does
   `get_block_template` keep, and does the index's mempool snapshot ever show both?
4. **Rate limits / range caps** you'd want on a block-range route.

## Node maintainer's answers (2026-12-04)

- **Ask 1:** they'll add a `BorshDeserialize` impl. Once it lands: move the pin in
  `Packages/ZSideFFI/rust/Cargo.toml` and decode `/tx/{txid}/hex` with it, never our own parser.
- **Q1, anchors:** any valid historical anchor is accepted, with no window. Not answered: whether a root
  from a later-disconnected block stays valid. Re-witness after a reorg rather than rely on it.
- **Q2, commitment order:** confirmed as blocks in order, then transactions in block order, then actions
  in bundle order. Coinbases, deposits and failed bundles add no Orchard commitments.
- **Q3, mempool conflicts:** the transaction with the highest fee rate wins ("for now", so it may
  change). A pending shielded spend can be replaced by a conflicting higher-fee one, so the wallet
  should show unconfirmed shielded transactions as replaceable until they confirm.
