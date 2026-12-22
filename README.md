<p align="center">
  <a href="https://ecash.com"><img src="ecash-logo.svg" alt="eCash.com" width="120"></a>
</p>

<h1 align="center">eCash.com Wallet</h1>

<p align="center">A native, self-custodial mobile wallet for <a href="https://ecash.com">eCash</a>.</p>

---

A native mobile wallet for **eCash** — the [Layer Two Labs](https://layertwolabs.com) Bitcoin
hardfork that activates Drivechain (BIP300/301) and airdrops eCash 1:1 to BTC holders. One Swift +
SwiftUI codebase ships as a native SwiftUI app on iOS and native Jetpack Compose on Android via
[Skip](https://skip.dev). All key material, signing, and consensus logic is handled by
[BDK](https://bitcoindevkit.org) (`bdk-swift` / `bdk-android`).

Multi-wallet and multi-network from day one. A wallet is a seed; the network is switched inside it.
Bundled networks: **eCash mainnet** (the default, coin-type `0'`, unit ECX), **Bitcoin mainnet** (`0'`),
and **L2L Signet** (`1'`), with the **Thunder** sidechain nested under eCash in the network switcher;
further eCash / L2L networks slot in as `NetworkRegistry` entries.

## Contributing

We're **not accepting outside code contributions right now.** The codebase is under heavy active
development and changing quickly, and we'd like it in a more stable place before opening it up to pull
requests.

**Feature ideas are very welcome**, though — open an issue describing what you'd like to see and we'll
take it under consideration. Bug reports are appreciated too.

## Stack

| Layer | Choice |
|---|---|
| Language / UI | Swift 6 · SwiftUI → Compose (Skip) |
| Wallet engine | BDK 3.2 (`bdk-swift` 3.2.0 on iOS, `bdk-android` 3.2.1 on Android — same Rust core) |
| Secure storage | SkipKeychain (iOS Keychain / Android Keystore) — mnemonics only |
| Local storage | BDK-owned SQLite (chain data) + JSON wallet-list metadata (no SkipSQL) |
| Min OS | iOS 26+ · Android 9+ (API 28) |

## Project layout

```
./ (repo root)                 ← the Skip Fuse app (native Swift): UI, view models, state
  Sources/ECashWalletMobile/     App/ · DesignSystem/ · Screens/ · Components/ · Resources/
Packages/WalletService/        ← the BDK seam, a SEPARATE transpiled (Skip Lite) package
  Sources/WalletService/         WalletEngine, BDKWalletEngineFactory, NetworkRegistry,
                                 WalletManager, KeyStore, WalletStore, Descriptors, Models…
Darwin/                        ← iOS app target
Android/                       ← generated Compose output + Kotlin glue
```

The app is **Fuse** (native Swift compiled for Android); `WalletService` is **Lite** (transpiled to
Kotlin) so it can call `bdk-android` directly. This split is the one architectural subtlety — see
`CLAUDE.md` §5.

## Prerequisites

Known-good toolchain (2026-12-15):

| Tool | Version |
|---|---|
| macOS | 27 |
| Xcode | 27.2 (Swift 6.4.2) — iOS 27 simulator runtime |
| Skip | 1.9.26 (CLI **and** the SwiftPM `skip` package — keep them in lockstep) |
| Swift Android SDK | 6.4.0 (NDK r30) |
| JDK | Homebrew `openjdk@25` (Gradle) |

- **macOS** with **Xcode**. In Xcode 27 the simulator app is **DeviceHub**
  (`Xcode.app/Contents/Applications/DeviceHub.app`) — there is no `Simulator.app`.
- **Android Studio** + Android SDK, with an **emulator** created (Device Manager) and running
  before you launch the Android app.
- **Skip CLI**: `brew install skiptools/skip/skip`, then verify the toolchain with `skip checkup`.
- **Swift Android SDK**: `skip android sdk install --version 6.4.0` (the full version — `6.4` finds
  nothing). **It must match Xcode's Swift version:** the Android cross-compile still reads Xcode's
  macOS SDK, so an older Android toolchain breaks as soon as Xcode moves a major version. Keep only
  one Android SDK installed (`swift sdk list` / `swift sdk remove`) — with several, SwiftPM refuses
  to pick one ("matched multiple SDKs").
- **JDK** for the Gradle / Robolectric tests: `JAVA_HOME` must point at a real JDK, e.g.
  `export JAVA_HOME=/opt/homebrew/opt/openjdk@25`. Android Studio's bundled JDK isn't used.
- **swiftly users:** the repo pins `.swift-version` = `6.4.0`, because swiftly's 6.3.2 default can't
  compile the package manifests on Xcode 27.2.

## Build & run

> [!WARNING]
> **Building from source isn't recommended yet.** The wallet is under **heavy active development** —
> APIs, storage layout, and screens change frequently, and a new wallet **opens on eCash mainnet —
> real money**. If you build anyway, treat it as a preview: don't put real funds in a wallet built
> from an in-development checkout. (Bitcoin mainnet is one switch away; L2L Signet is the place to
> experiment.)

```bash
# Both platforms at once (iOS Simulator + running Android emulator):
skip app launch

# iOS: open the workspace in Xcode and run the "ECashWalletMobile App" target.
open Project.xcworkspace

# Android only (quick): build the debug APK and install to the running emulator:
skip export --debug
adb install -r .build/skip-export/ECashWalletMobile-debug.apk
```

iOS logs appear in the Xcode console; Android logs in Android Studio's Logcat or `adb logcat`.

### Signing for a physical iOS device

Simulator and Android builds need no signing setup. To run on a **real iPhone**, supply your own
Apple Developer **Team ID** — it's deliberately not committed:

```bash
cp Darwin/DeveloperSettings.xcconfig.example Darwin/DeveloperSettings.xcconfig
# edit the file and set DEVELOPMENT_TEAM = <your team id>   (Xcode → Settings → Accounts)
```

That file is gitignored; the project's xcconfig includes it optionally, so signing then works in
Xcode, `xcodebuild`, and fastlane. With a device connected + trusted, you can build/install/launch
from the command line:

```bash
scripts/run-ios-device.sh          # Debug (default)
scripts/run-ios-device.sh Release  # Release
```

## Testing

```bash
# Host tests for the app view models + Thunder/sidechain crypto (Swift Testing, on the Mac).
# Root `swift test` is BROKEN under SwiftPM 6.4 (see the note below), so these run through a
# gitignored temporary xcodebuild scheme (`AppTestsTmp`, under .swiftpm):
xcodebuild test -scheme AppTestsTmp -destination 'platform=macOS' -skipPackagePluginValidation -skipMacroValidation

# The wallet engine package — host tests + transpiled JUnit on the JVM (Robolectric), both platforms in one run:
cd Packages/WalletService && JAVA_HOME=/opt/homebrew/opt/openjdk@25 xcrun swift test

# Verify the Android build actually transpiles + compiles (the real Android gate):
skip export --debug

# Real-BDK integration on a device runtime:
# (both from Packages/WalletService, with JAVA_HOME set as above)
ANDROID_SERIAL=emulator-5554 xcrun swift test   # Android instrumented
WALLETSERVICE_LIVE=1 xcrun swift test --filter testLiveSignetSync   # opt-in live L2L Signet
```

`swift build` only checks Apple + transpilation; **`skip export --debug` is the real Android check.**
For a release build, `scripts/build-apk.sh` also verifies the Swift runtime is bundled (42 native
libs incl. `libswiftCore.so`).

> [!NOTE]
> **Known issue on Xcode 27:** the root package's `swift build` / `swift test` currently fails with
> "linked as a static library … duplication of library code" (SwiftPM 6.4 is stricter about the Skip
> packages' static products). It is not caused by Skip, and it doesn't affect the Xcode iOS build or
> `skip export`. The `Packages/WalletService` tests are unaffected. The app's own tests therefore run
> via the gitignored temporary xcodebuild scheme shown above.

No change to `WalletService` or a view model merges without tests in the same PR.

## Security model

Your keys stay on your device, and the app is built to keep them exposed as little as possible.

- **Keys never leave the device.** The recovery phrase (and *only* the phrase) is stored in the OS
  secure store — iOS **Keychain** (`WhenUnlockedThisDeviceOnly`, no iCloud sync) / Android
  **Keystore-backed encrypted storage** — keyed per wallet. Everything else (xpub descriptors,
  labels, the transaction cache) is public data.
- **BDK owns all cryptography** for the Bitcoin/eCash wallet. Key derivation, signing, PSBT building,
  and coin selection are handled by the [Bitcoin Dev Kit](https://bitcoindevkit.org) — no hand-rolled
  crypto. *(The one exception is the [Thunder](https://github.com/LayerTwo-Labs/thunder-rust)
  sidechain engine — a non-BDK chain, offered in the network switcher under eCash — whose keys are
  FROST ristretto255 Schnorr over a vendored libsodium subset, with BLAKE3 addresses and derivation and
  serialization pinned to thunder-rust's own test vectors. See the acknowledgements table.)*
- **Watch-only + sign-on-demand.** Day-to-day the wallet runs **watch-only**: balance, address
  derivation, syncing, and even building a transaction use only the *public* descriptors — the
  secret store is never read. Your phrase is loaded for exactly one purpose, at one moment: to
  **sign** a transaction you've confirmed. It's pulled into a transient in-memory signer, used, and
  dropped — so the private key's lifetime in memory is a single signing operation.
- **Nothing secret on disk, nothing secret in logs.** Only public data is persisted. Errors are
  typed and scrubbed before they reach the UI or any log — a signing failure says "signing failed,"
  never the key (enforced by an automated no-leak test).
- **Device-auth gates.** Optional biometric/passcode lock on launch and on returning to the
  foreground (with a configurable grace window so a quick trip to another app doesn't re-prompt),
  plus an independent auth gate on the **confirm-send** step. On a device with no biometric/passcode
  enrolled the gate passes through rather than locking you out.
- **Guarded backup.** Revealing the phrase is behind an explicit gate + device auth, and you confirm
  a few words before it's marked backed up. Screenshots aren't blocked — capturing your own recovery
  phrase is your call (the app advises against it) — though the app-switcher snapshot stays obscured.
- **Spendable balance (0-conf policy).** Every coin the wallet holds is spendable, including payments
  you *received* that are still unconfirmed (since 2026-11-11; before that only confirmed coins + your
  own unconfirmed change were). Coin selection is **two-pass**: a send is first built from confirmed
  coins and your own change only — exactly the old rule — and only if those don't cover it is it
  rebuilt with the unconfirmed incoming coins allowed. When that happens the **review screen warns**
  how much of the payment rides on an unconfirmed payment, because its sender can still double-spend
  or RBF-replace it, which would invalidate your send with it (your coins return; the recipient is
  never paid). Home shows the unconfirmed share of the balance for the same reason. That share
  follows the chain: the change from a send that spent an unconfirmed incoming coin is only as good
  as that coin, so it stays "unconfirmed" (and warned about) until the coin confirms — BDK alone
  would call it trusted the moment it is yours. Bitcoin Core
  refuses such coins outright and Electrum spends them silently; this is the middle. Coin splitting
  and sidechain deposits keep the strict rule (Bitcoin's explorer can't classify an unmined coin; a
  deposit's treasury ordering is delicate enough). BDK gives us the `confirmed` / `trustedPending` /
  `untrustedPending` split; the send path marks the untrusted outpoints unspendable on the first pass
  (`WalletEngine.buildPreferringConfirmed`) and the review's dry run (`previewSend`) reads what got
  selected. A configurable confirmation threshold — possibly **per-network** — remains a planned
  option.
- **Clean removal.** Removing a wallet purges its phrase from the secure store plus all of its
  on-device data.

The decision records behind this live in `docs/key-storage.md` and `docs/key-derivation.md`; the
non-negotiable rules are CLAUDE.md §2 (Golden Rules) and §7 (Security model).

## Splitting eCash from Bitcoin

eCash forked from Bitcoin, so every coin that existed before the fork exists on **both** chains at
the same address — one coin, two ledgers. Spend it carelessly and you can move your BTC along with
your ECX. **Splitting** fixes that: the wallet sends your eCash to a fresh address of the same
wallet in a transaction Bitcoin will not accept (`nLockTime = 499999998` on the real fork —
`499999999` on the test forks; the two are not interchangeable — with non-final inputs, which Bitcoin
reads as a lock ~9,500 years out). Afterwards the two chains hold genuinely separate
coins. Only eCash moves; your Bitcoin is untouched and only an eCash fee is paid.

Working out *which* coins need this means **asking Bitcoin** — there is no block-height shortcut,
because height isn't proof. eCash *permits* the replay marker but
doesn't require it, so an ordinary transaction from any other wallet is valid on both chains, and
its outputs land on both at post-fork heights. Height would call those safe when they aren't.
The app runs the check automatically **once** after an imported wallet's first sync, and otherwise
only from **Settings → Check for splittable coins**. It asks a Bitcoin backend about each coin's exact
outpoint: unknown to Bitcoin means chain-specific; present and unspent means still shared;
already spent there means a replay would be a double-spend, so it's separated regardless of height.

Coins that no check has resolved are reported as **unverified** rather
than safe — the app won't tell you you're separated when it doesn't know. The check is read-only
(HTTP requests to a Bitcoin backend; nothing is signed or broadcast), it's a point-in-time answer,
and it does reveal your addresses to that backend — which is why it isn't run on every sync.

## Docs

- `CLAUDE.md` — architecture bible (the *what* and *why*; wins on conflicts).
- `DESIGN.md` — visual spec (tokens, type, components, voice).
- `docs/release.md` — build / sign / ship to App Store + Google Play.
- `docs/coin-splitting.md` — how shared coins are detected and separated (the money-critical one).
- `docs/seed-container-model.md` — the wallet/network model: a wallet is a seed, the network is switched inside it.
- `docs/waiting-on.md` — what we've asked other teams for (and upstream fixes we need), with how to check each.
- `docs/` — decision records: key storage & derivation, accounts & labels, backends & endpoints, CoinNews, and more.

## Open source & acknowledgements

eCash.com Wallet stands on these projects. The same list is shown in-app under **Settings → About →
Open-source licenses**, sourced from a single array (`OpenSourceLicense.all` in
`Sources/ECashWalletMobile/App/OpenSourceLicense.swift`) — add or edit a credit there and both the
app screen and this table should be kept in sync.

| Project | Use | License |
|---|---|---|
| [Skip](https://skip.tools) | Swift→Kotlin cross-platform toolchain + frameworks | MPL-2.0 |
| [Bitcoin Dev Kit](https://bitcoindevkit.org) (`bdk-swift` / `bdk-android`) | Wallet engine | Apache-2.0 / MIT |
| [swift-crypto](https://github.com/apple/swift-crypto) | SHA-256/512 + HMAC (entropy, sidechain key derivation) and Ed25519 fast-withdrawal quote checks | Apache-2.0 |
| [SwiftBlake3](https://github.com/thecoolwinter/SwiftBlake3) | BLAKE3 hashing (Thunder addresses) | ISC (bundled BLAKE3 C: CC0-1.0 / Apache-2.0) |
| [swift-secp256k1](https://github.com/21-DOT-DEV/swift-secp256k1) (bundles libsecp256k1) | CoinNews BIP-340 signatures (iOS) | MIT |
| [secp256k1-kmp](https://github.com/ACINQ/secp256k1-kmp) (bundles libsecp256k1) | CoinNews BIP-340 signatures (Android) | Apache-2.0 (libsecp256k1: MIT) |
| [Firebase](https://github.com/firebase/firebase-ios-sdk) | Push announcements (Cloud Messaging) | Apache-2.0 |
| [SkipFirebase](https://github.com/skiptools/skip-firebase) | Firebase on both platforms | Apache-2.0 |
| [SkipKeychain](https://source.skip.tools/skip-keychain) | Secure mnemonic storage | LGPL-3.0 |
| [swift-qrcode-generator](https://github.com/fwcd/swift-qrcode-generator) | Receive QR codes | MIT |
| [SkipQRCode](https://source.skip.tools/skip-qrcode) | Send QR scanning (Android camera) | LGPL-3.0 |
| [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono) | Mono / numeric typeface | OFL-1.1 |
| [libsodium](https://github.com/jedisct1/libsodium) (ristretto255 subset, vendored in `Packages/Ristretto255`) | Thunder sidechain keys & signatures | ISC |
| [Satoshi](https://www.fontshare.com/fonts/satoshi) | Display typeface (not in the repo — fetched at build time by `scripts/fetch-fonts.sh`) | ITF Free Font License |
| [Material Symbols](https://github.com/google/material-design-icons) | Icon set (`.symbolset`) | Apache-2.0 |

> Release note: bundling the **full license texts / copyright notices** (required by MIT/Apache/OFL)
> is still TODO — the in-app screen currently links out.

## License

Copyright (C) 2026 LayerTwo Labs and contributors.

This program is free software: you can redistribute it and/or modify it under the
terms of the GNU General Public License as published by the Free Software Foundation,
either version 2 of the License, or (at your option) any later version. See
[LICENSE.txt](LICENSE.txt) for the full text ([SPDX: GPL-2.0-or-later](https://spdx.org/licenses/GPL-2.0-or-later.html)).
</content>
