// Copyright (C) 2026 LayerTwo Labs and contributors
// Licensed under the GNU General Public License v2.0 or later
// SPDX-License-Identifier: GPL-2.0-or-later

import Testing
import Foundation
import Crypto
import Blake3

/// The vendored BLAKE3 (`Packages/SwiftBlake3`, C forced to the portable path) against the official
/// BLAKE3 test vectors (`lib/blake3/test_vectors/test_vectors.json`, the default-mode `hash` field,
/// first 32 bytes). Thunder addresses hash with it, so a vendored update that changed a single output
/// would move every address. Input is the vectors' pattern: byte i = i % 251.
@Suite struct Blake3VectorTests {
    private static let vectors: [(length: Int, hash: String)] = [
        (0, "af1349b9f5f9a1a6a0404dea36dcc9499bcb25c9adc112b7cc9a93cae41f3262"),
        (1, "2d3adedff11b61f14c886e35afa036736dcd87a74d27b5c1510225d0f592e213"),
        (64, "4eed7141ea4a5cd4b788606bd23f46e212af9cacebacdc7d1f4c6dc7f2511b98"),
        (1023, "10108970eeda3eb932baac1428c7a2163b0e924c9a9e25b35bba72b28f70bd11"),
        (1024, "42214739f095a406f3fc83deb889744ac00df831c10daa55189b5d121c855af7"),
        (1025, "d00278ae47eb27b34faecf67b4fe263f82d5412916c1ffd97c8cb7fb814b8444"),
        (31744, "62b6960e1a44bcc1eb1a611a8d6235b6b4b78f32e7abc4fb4c6cdcce94895c47"),
    ]

    @Test func officialVectors() {
        for vector in Self.vectors {
            let input = (0..<vector.length).map { UInt8($0 % 251) }
            let digest = Blake3.hash(data: input)
            let hex = digest.withUnsafeBytes { $0.map { String(format: "%02x", $0) }.joined() }
            #expect(hex == vector.hash, "BLAKE3 of \(vector.length) bytes")
        }
    }
}
