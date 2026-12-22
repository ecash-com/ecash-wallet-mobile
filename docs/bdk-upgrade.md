# BDK upgrades: 2.3.1 → 3.2.0, and the gate for the next one

**Status:** ✅ upgraded to **bdk-swift / bdk-android 3.2.0** (bdk_wallet 3.2.1, uniffi 0.31.2),
2026-12-14 — merged to `main` (`ff164c7`; dependency follow-up `f909333`) and shipped to TestFlight
in 1.5.3 (50–52). Golden vectors, WalletService (host + Kotlin) and app suites green. **bdk-android
moved to 3.2.1 on 2026-12-22** — an Android-only packaging release (two commits over 3.2.0: the 16 KB
alignment fix and the version bump; no Rust change), so bdk-swift stays at 3.2.0. **Still open before
a full release:** the on-device send in the Gate below.

## Where we're pinned

| | Pin | File |
|---|---|---|
| bdk-swift | `exact: "3.2.0"` | `Packages/WalletService/Package.swift` |
| bdk-android | `3.2.1` | `Packages/WalletService/Sources/WalletService/Skip/skip.yml` |

Both move together: same Rust core, and the seam assumes identical APIs on both sides. (A patch
release that touches only one platform's packaging, like bdk-android 3.2.1, can move alone — check
the bdk-ffi diff contains no Rust change first.)

## How it was proven safe: golden vectors

`BDKUpgradeGoldenTests` (host only, real BDK) records everything a user's money depends on, as text,
and compares it exactly against a recording made under the previous version:

- every public descriptor and the first five receive and change addresses a seed derives, for two
  seeds (12 and 24 words) × eCash mainnet, betanet, Bitcoin, Signet × BIP44/49/84/86;
- entropy-grid wallets (phrase and descriptors), four WIF keys, and the CoinNews identity key;
- a signed spend per script type (and WIF compressed/uncompressed) through the engine's real build
  and the factory's real sign-on-demand signer: lock time, sequences, version, fee, vsize, outputs,
  and that folding the signed spend back into the wallet (`applyBroadcast`) is accepted;
- a chain-data store **written by 2.3.1** (`Fixtures/bdk-2.3.1-store/`), opened through the app's own
  `engine(for:)` path: balance, pending and unconfirmed shares, next unused address, UTXOs, history.

Expected values: `Packages/WalletService/Tests/WalletServiceTests/Fixtures/bdk-golden.json` (593
values, recorded under 2.3.1). The only version-dependent line lives in `BDKGoldenShim.swift`.

**For the next upgrade:** record under the current version first (`BDK_GOLDEN_RECORD=<dir>`, see the
test's header), bump, compare. A difference is a stop, not a re-record. Re-record only once a
difference is understood and intended, and say why in this file.

## What changed for us in 3.x

1. **`Descriptor` and `DescriptorSecretKey` take a `NetworkKind`** (bdk-ffi #986). All of ours go
   through `BDKSeam.networkKind(_:)`, which derives it from the BDK `Network` (mainnet and eCash →
   main, Signet → test), so a wallet's descriptors and its `Wallet` can't disagree. `Wallet`,
   `Address` and the rest still take a `Network`.
2. **`DescriptorSecretKey::new` no longer adds a wildcard** (#853). Harmless for us, as the golden
   vectors prove: the BIP templates add their own `/0/*` and `/1/*`, and `CoinNewsIdentity` derives a
   path and reads the key's bytes, which no wildcard affects.
3. **`Wallet.cancelTx` was removed** (bdk_wallet #393). Only the deposit retry loop used it. The loop
   is gone: `buildDepositPsbt` sets **`TxOrdering.untouched`** (new in 3.0) and deposits build once
   (`docs/sidechain-deposits.md` §4a).
4. **Taproot signing needed a fix (caught by the golden test).** bdk_wallet 3.2.1 checks each input's
   amount against the parent transaction held in the *signing* wallet. Our signer is a transient
   in-memory wallet with no history (sign-on-demand), so every BIP86 send failed with
   `MissingNonWitnessUtxo`. The factory's signer now sets `trustWitnessUtxo` for BIP86 wallets only
   (`BDKSeam.taprootSignOptions()`), which is what 2.3.1 did. It's safe there because the PSBT is our
   own watch-only wallet's, and a BIP341 signature commits to every input's amount and script. Other
   script types keep BDK's full default check; their PSBTs carry `non_witness_utxo`.
5. **`applyUnconfirmedTxs` now verifies the signatures of a transaction's wallet-owned inputs** and
   drops one that fails (bdk_wallet 3.2.1, forged-transaction protection). Our real path folds in
   signed transactions, and the golden test confirms they're accepted. Two test fixtures that folded
   in *unsigned* hand-made spends now sign them (`OwnChangeBalanceTests`, `UnconfirmedSpendTests`).
6. **Persistence:** bdk_wallet 3.0 adds a `bdk_wallet_locked_outpoints` table by a backwards-compatible
   migration. A 2.3.1 store opens and reads back identically (golden test). There is no going back:
   once 3.x writes a store, 2.3.1 has not been tested against it, so don't ship a downgrade.

Also new and unused so far: `Wallet.signWithSigners` and `Psbt.sign` (bdk_wallet 3.2 deprecates the
wallet-owned signing we use; it still works), Electrum/Esplora client timeouts, locked outpoints,
`Wallet.checkpoints`, `TxBuilder.coinSelection`, Kyoto (CBF) fixes.

## Gate (all green before merging an upgrade)

- [x] `BDKUpgradeGoldenTests`: every value identical to the previous version.
- [x] Full WalletService suite: host and the Kotlin/Robolectric pass (`XCSkipTests`), which compiles
      the transpiled engine against the new bdk-android.
- [x] App suite (626 tests, the gitignored `AppTestsTmp` scheme under xcodebuild).
- [x] `skip export --release` for Android (release APK + AAB, arm64, `libbdkffi.so` from bdk-android 3.2.0).
- [ ] **Every `lib/*/*.so` in the release APK is 16 KB aligned** (Google Play requirement): unzip the
      APK and check each LOAD `p_align` ≥ `0x4000` with `llvm-readelf -lW`. **bdk-android 3.2.0 FAILS
      this** (`libbdkffi.so` is `0x1000` on every ABI; 2.2.0–3.1.1 were `0x4000`): upstream regression
      bdk-ffi #1172, fixed in source 2026-12-14 but not yet released. Don't upload an Android build to
      Play until a fixed bdk-android is out and this check passes. iOS is unaffected.
- [ ] A real send from an existing (pre-upgrade) wallet on iOS and Android, on eCash mainnet or
      L2L Signet, after installing the upgraded build over the old one (never a fresh install).
