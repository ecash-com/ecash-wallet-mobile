import Testing
@testable import ZSideFFI

/// BIP39 seed of "abandon abandon … about", empty passphrase.
private let abandonSeed: [UInt8] = {
    let hex = "5eb00bbddcf069084889a8ab9155568165f5c453ccb85e70811aaed6f6da5fc19a5ac40b389cd370d086206dec8aa6c43daea6690f20ad3d8d48b2d2ce9e38e4"
    var bytes: [UInt8] = []
    var i = hex.startIndex
    while i < hex.endIndex {
        let j = hex.index(i, offsetBy: 2)
        bytes.append(UInt8(hex[i..<j], radix: 16)!)
        i = j
    }
    return bytes
}()

@Suite struct ZSideFFITests {
    /// Same golden as the Rust test — produced by the zSide node's own wallet code.
    @Test func addressesMatchTheNode() throws {
        #expect(try ZSideFFI.shieldedAddress(seed: abandonSeed, index: 0)
            == "t-shld1su3e0y9kv7r2u8gcx4m8l94q2g359lum4wwd0z8azprqj7slxqnsg9zr74uee5uj7p5q7fj2s73")
        #expect(try ZSideFFI.shieldedAddress(seed: abandonSeed, index: 1)
            == "t-shld1ur40h6l82usl6j8h9kk3sdhu906ygrazm7vln9pw9ev937xaswax85a2750xw6mqeqvjg4gfea8")
    }

    @Test func rejectsAShortSeed() {
        #expect(throws: ZSideFFI.Error.badArgument) {
            try ZSideFFI.shieldedAddress(seed: Array(abandonSeed.prefix(32)), index: 0)
        }
    }

    /// The whole Swift -> C -> Rust path for a shield transaction the node's verifier accepts.
    @Test func shieldTransactionPassesTheNodeVerifier() throws {
        let report = try ZSideFFI.spikeShield(seed: abandonSeed)
        #expect(report.orchardActions == 2)
        #expect(report.txBytes > 9000)
    }

    @Test func versionIsReadable() {
        #expect(ZSideFFI.version.hasPrefix("zside_ffi"))
    }
}
