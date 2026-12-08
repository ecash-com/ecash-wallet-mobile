// Copyright (C) 2026 LayerTwo Labs and contributors
// Licensed under the GNU General Public License v2.0 or later
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import SkipFuse
import ZSideFFI

/// SPIKE ONLY (branch zside-orchard-ffi-spike) — never merge as is. On launch, proves the zSide Orchard
/// Rust library loads and runs inside the real app on this device, and measures Halo2 proving-key cost.
/// Uses the public "abandon … about" test phrase only; logs addresses of THAT phrase, never a user's.
/// Read the result with: `adb logcat | grep ZSIDE-SPIKE` (Android) / Console.app, filter ZSIDE-SPIKE (iOS).
enum ZSideSpikeProbe {
    /// Golden: the zSide node's own wallet code for this phrase, index 0 (thunder-orchard @ 61181fe).
    private static let nodeAddress0 =
        "t-shld1su3e0y9kv7r2u8gcx4m8l94q2g359lum4wwd0z8azprqj7slxqnsg9zr74uee5uj7p5q7fj2s73"

    static func run() {
        Task.detached(priority: .userInitiated) {
            log("start: \(ZSideFFI.version)")
            // Swift computes the BIP39 seed (our existing code), Rust does everything after it.
            let seed = Bip39Seed.seed(mnemonic: Array(repeating: "abandon", count: 11).joined(separator: " ") + " about")
            do {
                let address = try ZSideFFI.shieldedAddress(seed: seed, index: 0)
                let verdict = address == nodeAddress0 ? "PASS" : "FAIL"
                log("address \(verdict): \(address)")
                let ms = try ZSideFFI.buildProvingKeyMillis()
                log("proving key built in \(ms) ms")
                let shield = try ZSideFFI.spikeShield(seed: seed)
                log("shield tx PASS (node verifier): proof \(shield.proofMillis) ms, verify \(shield.verifyMillis) ms, \(shield.txBytes) bytes, \(shield.orchardActions) actions")
            } catch {
                log("FAIL: \(String(describing: error))")
            }
        }
    }

    /// Android's OSLog shim has no `privacy:`; on iOS the test-phrase data must be `.public` to be readable.
    private static func log(_ message: String) {
        #if os(Android)
        logger.info("ZSIDE-SPIKE \(message)")
        #else
        logger.info("ZSIDE-SPIKE \(message, privacy: .public)")
        #endif
    }
}
