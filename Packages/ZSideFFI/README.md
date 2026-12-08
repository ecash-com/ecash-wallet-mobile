# ZSideFFI — SPIKE

Branch `zside-orchard-ffi-spike`. Question: can the zSide node's own Rust code (Zcash Orchard + Halo2,
which only exist in Rust) be bundled into the Skip Fuse app and **run** on iOS and Android?
**Answer: yes.** The app derives the node's exact shielded addresses, and it builds a shield transaction
that the node's own verifier accepts, on both platforms.

## Layout

- `rust/` — crate `zside_ffi`: a small C ABI over the node's **`thunder_orchard_types`** crate (git
  dependency pinned to thunder-orchard @ `61181fe`, lockfile seeded from the node's). `src/bip32.rs` is
  the node's key derivation, copied verbatim (MIT) because it lives in the node's `lib`, not `types`.
  `src/shield_spike.rs` builds/proves/signs/verifies a shield transaction.
- `build-rust.sh` — builds every slice, hides every symbol except `zside_*`, writes `artifacts/`
  (gitignored): `ZSideFFIRust.xcframework` (iOS, iOS sim, macOS) and `ZSideFFIAndroid.artifactbundle`
  (SE-0482 static-library bundle, one library per Android ABI). Default ABI is arm64 only, matching the
  app's `abiFilters`; `ZSIDE_ANDROID_ABIS="aarch64 x86_64 armv7"` builds all three (verified).
- `Sources/CZSideFFI` — the C header (module). `Sources/ZSideFFI` — the Swift wrapper. Both platforms
  call the same C interface from the same Swift (Fuse = native Swift on Android too).
- The app calls it from `Sources/ECashWalletMobile/Sidechain/ZSideSpikeProbe.swift` at launch (spike
  only, never merge as is).

Run `./build-rust.sh` before building the app. Tests: `cd rust && cargo test --release`, and
`/usr/bin/swift test` in this folder. The swiftly 6.3 `swift` first on PATH doesn't match Xcode 27.

## Results (2026-12-02)

| | Mac host | iOS sim (iPhone 18 Pro, app) | Android emulator (arm64, release APK) |
|---|---|---|---|
| Library loads in the app | n/a | ✅ | ✅ |
| Shielded address = node's golden | ✅ | ✅ | ✅ |
| Shield tx accepted by the node's `verify_authorized_transaction` | ✅ | ✅ | ✅ |
| Halo2 proving key build | 1.7 s | 1.8 s | 2.9–3.2 s |
| Shield proof (first, incl. the node's own key build) | 2.6 s | 2.7 s | 4.1–4.5 s |
| Node verifier | 1.1 s | 1.2 s | 1.5 s |
| Transaction size | 9,359 B | 9,359 B | 9,359 B |

- **Golden:** "abandon … about" → `t-shld1su3e0y9kv7…uj7p5q7fj2s73` (index 0) and index 1, produced by
  running the node's own `Wallet::get_new_orchard_address`. Pinned in both the Rust and Swift tests.
- **The size checks out:** real mainnet shield transactions are 9,219–9,357 bytes.
- **The shield transaction** spends a made-up deposit, so it isn't valid on any chain. The verifier checks
  the proof and signatures (binding, spend-auth, transparent FROST), not chain state.
- **APK:** 84.8 → 87.6 MB (+2.7 MB, arm64), with the node's whole `types` crate linked in.
- **Priority matters:** at `.background` priority the same proving key took 158 s on the simulator.
  Proving must run at user-initiated priority.

## What broke, and the fixes (keep these)

1. **Duplicate symbols.** A Rust staticlib exports far more than its API. The `blake3` crate's C-named
   `blake3_compress_in_place_portable` collided with our vendored SwiftBlake3. Rust std would collide
   the same way with another Rust staticlib (bdk-swift's `libbdkffi.a`). `build-rust.sh` prelinks
   the archive into one object and demotes everything except `zside_*` to local symbols (`ld -r
   -exported_symbols_list` on Apple; `ld.lld -r` + `llvm-objcopy --keep-global-symbol` on Android).
2. **`MACOSX_DEPLOYMENT_TARGET` breaks Rust builds on macOS 27 / Xcode 27.** With it in the
   environment, cargo's host macro crates link as broken dylibs ("mis-aligned LINKEDIT string pool"),
   which shows up as `can't find crate for zeroize_derive` (or `serde_derive`, `curve25519_dalek_derive`…).
   Don't export it. The script passes the version to `ld -r` only.
3. **Skip copies every package into the Android Gradle project and archives it**, skipping only `.build`
   folders. `rust/target` put ~5 GB into `ECashWalletMobile-project.zip`. Cargo output now goes to
   `.build/rust` (`rust/.cargo/config.toml`).
4. **Skip's Android build can keep a stale SwiftPM build plan** after a *dependency's* `Package.swift`
   changes. It kept linking with the old flags (and once reused the old `.so` outright). Fix: delete
   `.build/plugins/outputs/ecash-wallet-mobile/ECashWalletMobile/destination/skipstone/ECashWalletMobile/build/swift/release.yaml`
   (generated) and re-export. Check the `.so`/APK timestamps after any manifest change.
5. **Android linking.** Linker flags (`unsafeFlags -L`) work but can't vary by ABI. The SE-0482
   static-library artifact bundle does, and works with the Swift 6.4 toolchain under Skip's
   `--build-system native` (verified both in a scratch package and in the app). It needs `libm`
   declared (`.linkedLibrary("m")`).
6. **zSide keys ≠ Thunder keys.** zSide's ristretto bip32ish uses keyed BLAKE3 (master context
   `"zSide seed"`), not Thunder's HMAC-SHA512, for transparent AND shielded keys. Our Swift
   `RistrettoBip32` can't derive zSide keys; the Rust crate does.
7. `skip export --no-ios` still links an iOS **device** build first, and Android's OSLog shim rejects
   `privacy:` in log messages.

## Not yet proven

- A **real phone** (Saga, an iPhone). The emulator and simulator run on the Mac's CPU.
- CI: the release workflows need the Rust toolchain, its targets and the NDK.
- A real **shielded spend** (note scanning, witnesses, a spend proof against a live anchor). Blocked on
  chain data the index doesn't serve; see `docs/zside-shielded-backend-request.md` (draft, not sent).
  - A shield with a real deposit would also need `submit_transaction` (the index's `POST /tx`) to accept
    an Orchard bundle, which we haven't tried; nothing has been broadcast.
