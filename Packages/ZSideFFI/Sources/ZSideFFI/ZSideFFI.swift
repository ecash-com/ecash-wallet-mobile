// Copyright (C) 2026 LayerTwo Labs and contributors
// Licensed under the GNU General Public License v2.0 or later
// SPDX-License-Identifier: GPL-2.0-or-later

import CZSideFFI

/// SPIKE: Swift face of the zside_ffi Rust library (zSide Orchard). Same code on iOS and Android — under
/// Skip Fuse this is native Swift on both, calling the Rust library through its C interface.
public enum ZSideFFI {
    public enum Error: Swift.Error, Equatable {
        case badArgument
        case derivation
        case bufferTooSmall
        case panic
        case unknown(Int64)

        init(code: Int64) {
            switch code {
            case Int64(ZSIDE_ERR_BAD_ARGUMENT): self = .badArgument
            case Int64(ZSIDE_ERR_DERIVATION): self = .derivation
            case Int64(ZSIDE_ERR_BUFFER_TOO_SMALL): self = .bufferTooSmall
            case Int64(ZSIDE_ERR_PANIC): self = .panic
            default: self = .unknown(code)
            }
        }
    }

    public static var version: String { String(cString: zside_ffi_version()) }

    /// External shielded (Orchard) address `index` for a 64-byte BIP39 seed, as the zSide node prints it.
    public static func shieldedAddress(seed: [UInt8], index: UInt32) throws -> String {
        var out = [UInt8](repeating: 0, count: 256)
        let count = seed.withUnsafeBufferPointer { seedPtr in
            out.withUnsafeMutableBufferPointer { outPtr in
                zside_shielded_address(seedPtr.baseAddress, seedPtr.count, index, outPtr.baseAddress, outPtr.count)
            }
        }
        guard count > 0 else { throw Error(code: Int64(count)) }
        return String(decoding: out[0..<Int(count)], as: UTF8.self)
    }

    public struct ShieldReport: Equatable, Sendable {
        public let proofMillis: Int64
        public let verifyMillis: Int64
        public let txBytes: Int64
        public let orchardActions: Int32
    }

    /// SPIKE: build, prove, sign and verify (with the node's own verifier) one shield transaction.
    public static func spikeShield(seed: [UInt8]) throws -> ShieldReport {
        var report = ZSideShieldReport()
        let code = seed.withUnsafeBufferPointer { zside_spike_shield($0.baseAddress, $0.count, &report) }
        guard code == 0 else { throw Error(code: Int64(code)) }
        return ShieldReport(proofMillis: report.proof_millis, verifyMillis: report.verify_millis,
                            txBytes: report.tx_bytes, orchardActions: report.orchard_actions)
    }

    /// Builds the Halo2 proving key and returns how long it took, in milliseconds. Spike measurement.
    public static func buildProvingKeyMillis() throws -> Int64 {
        let ms = zside_build_proving_key_millis()
        guard ms >= 0 else { throw Error(code: ms) }
        return ms
    }
}
