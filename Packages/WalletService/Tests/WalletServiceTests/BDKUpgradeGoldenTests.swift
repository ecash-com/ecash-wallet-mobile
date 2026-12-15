// Copyright (C) 2026 LayerTwo Labs and contributors
// Licensed under the GNU General Public License v2.0 or later
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import XCTest
@testable import WalletService

// Real-BDK, host only: bdk-swift doesn't load under Robolectric. The Rust core is the same one
// bdk-android ships, so what this pins holds on Android too.
#if !SKIP
import BitcoinDevKit

/// Golden vectors for a BDK upgrade: everything a user's money depends on, recorded from the
/// version we ship and compared exactly against the one we're moving to.
///
/// - every address and public descriptor a seed derives, per network and script type;
/// - entropy-grid wallets, WIF keys, and the CoinNews identity key;
/// - a signed spend per script type: replay-protection lock time and sequences, fee, outputs, and
///   that folding it back into the wallet (`applyBroadcast`) is accepted;
/// - a chain-data store written by the old version, opened by the new one through the real
///   `engine(for:)` path.
///
/// Every value is recorded as text, errors included, so a changed error is a difference too.
/// Expected values live in `Fixtures/bdk-golden.json` (recorded under bdk 2.3.1) next to the 2.3.1
/// store in `Fixtures/bdk-2.3.1-store/`. Set `BDK_GOLDEN_RECORD=<dir>` to write a fresh recording
/// (JSON + store) there instead of comparing.
final class BDKUpgradeGoldenTests: XCTestCase {

    private static let mnemonics: [String: String] = [
        "m12": "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about",
        "m24": "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon "
            + "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon art",
    ]
    private static let networks: [WalletNetwork] = [.ecashMainnet, .ecashBeta, .bitcoin, .signet]
    private static let scriptTypes: [ScriptType] = [.bip44, .bip49, .bip84, .bip86]
    private static let wifs: [String: (String, [WalletNetwork])] = [
        "compressed": ("Kzjzb4aapsgaqrrVuDe6DongJbMxrq7pyLTwRWoeGJU5hHKUekWj", [.ecashMainnet, .bitcoin]),
        "key1-compressed": ("KwDiBf89QgGbjEhKnhXJuH7LrciVrZi3qYjgd9M7rFU73sVHnoWn", [.ecashMainnet, .bitcoin]),
        "key1-uncompressed": ("5HpHagT65TZzG1PH3CSu63k8DbpvD8s5ip4nEB3kEsreAnchuDf", [.ecashMainnet, .bitcoin]),
        "testnet-key1": ("cMahea7zqjxrtgAbB7LSGbcQUr1uX1ojuat9jZodMN87JcbXMTcA", [.signet]),
    ]
    private static let recipient = "bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4"
    private static let signetRecipient = "tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx"
    private static let fundingSats: UInt64 = 5_000_000

    private var record: [String: String] = [:]

    private var fixturesDir: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")
    }

    // MARK: - The test

    func testUpgradeChangesNothing() throws {
        recordDerivation()
        try recordEntropyWallets()
        recordWifs()
        recordCoinNewsIdentity()
        for scriptType in Self.scriptTypes { recordSeedSpend(network: .ecashMainnet, scriptType: scriptType) }
        recordSeedSpend(network: .ecashBeta, scriptType: .bip84)
        recordSeedSpend(network: .bitcoin, scriptType: .bip84)
        recordSeedSpend(network: .signet, scriptType: .bip84)
        recordSeedSpend(network: .signet, scriptType: .bip86)
        recordWifSpend(name: "compressed", network: .ecashMainnet)
        recordWifSpend(name: "key1-uncompressed", network: .ecashMainnet)

        if let out = ProcessInfo.processInfo.environment["BDK_GOLDEN_RECORD"] {
            let dir = URL(fileURLWithPath: out)
            let store = dir.appendingPathComponent("bdk-\(BDKGoldenShim.bdkVersion)-store")
            try writeStore(into: store)
            try recordLoadedStore(from: store)
            try write(record, to: dir.appendingPathComponent("bdk-golden-\(BDKGoldenShim.bdkVersion).json"))
            return
        }

        // Compare: the store written by 2.3.1, opened by this version, must read back exactly as
        // 2.3.1 read it back.
        let oldStore = fixturesDir.appendingPathComponent("bdk-2.3.1-store")
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("golden-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: scratch) }
        try FileManager.default.copyItem(at: oldStore, to: scratch)   // never let a test write the fixture
        try recordLoadedStore(from: scratch)

        let data = try Data(contentsOf: fixturesDir.appendingPathComponent("bdk-golden.json"))
        let expected = try JSONDecoder().decode([String: String].self, from: data)
        XCTAssertEqual(Set(record.keys), Set(expected.keys), "the set of recorded values changed")
        for key in expected.keys.sorted() {
            XCTAssertEqual(record[key], expected[key], key)
        }
    }

    // MARK: - Derivation

    private func recordDerivation() {
        let factory = makeFactory()
        for (name, phrase) in Self.mnemonics {
            for network in Self.networks {
                for scriptType in Self.scriptTypes {
                    let key = "derive/\(name)/\(network.rawValue)/\(scriptType.rawValue)"
                    capture(key) {
                        let keys = try factory.restore(network: network, mnemonic: phrase, scriptType: scriptType)
                        self.record["\(key)/ext"] = keys.externalDescriptor
                        self.record["\(key)/int"] = keys.internalDescriptor
                        self.record["\(key)/preview"] = try factory.previewAddress(
                            forSeed: phrase, scriptType: scriptType, network: network)
                        try self.recordAddresses(key, keys: keys, network: network, count: 5)
                    }
                }
            }
        }
    }

    private func recordAddresses(_ key: String, keys: WalletKeys, network: WalletNetwork, count: UInt32) throws {
        let net = BDKSeam.network(network)
        let ext = try BDKGoldenShim.descriptor(keys.externalDescriptor, net)
        let int = try BDKGoldenShim.descriptor(keys.internalDescriptor, net)
        let wallet = try Wallet(descriptor: ext, changeDescriptor: int, network: net,
                                persister: try Persister.newInMemory())
        for i in 0..<count {
            record["\(key)/ext/\(i)"] = "\(wallet.peekAddress(keychain: .external, index: i).address)"
            record["\(key)/int/\(i)"] = "\(wallet.peekAddress(keychain: .internal, index: i).address)"
        }
    }

    // MARK: - Entropy grid, WIF, CoinNews

    private func recordEntropyWallets() throws {
        let factory = makeFactory()
        for wordCount in [12, 24] {
            let field = EntropyDerivation.field(wordCount: wordCount, systemHex: String(repeating: "5a", count: 32),
                                                timestampMillis: 1_750_000_000_000, userInput: "ABC123")
            capture("entropy/\(wordCount)") {
                self.record["entropy/\(wordCount)/phrase"] = try factory.previewMnemonic(entropyField: field,
                                                                                         wordCount: wordCount)
                for network in [WalletNetwork.ecashMainnet, .signet] {
                    let keys = try factory.create(network: network, entropyField: field, wordCount: wordCount)
                    self.record["entropy/\(wordCount)/\(network.rawValue)/secret"] = keys.secret
                    self.record["entropy/\(wordCount)/\(network.rawValue)/ext"] = keys.externalDescriptor
                    self.record["entropy/\(wordCount)/\(network.rawValue)/int"] = keys.internalDescriptor
                }
            }
        }
    }

    private func recordWifs() {
        let factory = makeFactory()
        for (name, (wif, networks)) in Self.wifs {
            for network in networks {
                let key = "wif/\(name)/\(network.rawValue)"
                capture(key) {
                    let keys = try factory.restorePrivateKey(network: network, wif: wif)
                    self.record["\(key)/ext"] = keys.externalDescriptor
                    self.record["\(key)/int"] = keys.internalDescriptor
                    self.record["\(key)/preview"] = try factory.previewAddress(forWIF: wif, network: network)
                }
            }
        }
    }

    private func recordCoinNewsIdentity() {
        for (name, phrase) in Self.mnemonics {
            for network in [WalletNetwork.ecashMainnet, .bitcoin, .signet] {
                capture("coinnews/\(name)/\(network.rawValue)") {
                    let key = try CoinNewsIdentity.privateKey(mnemonicPhrase: phrase, network: network)
                    self.record["coinnews/\(name)/\(network.rawValue)/key"] = key.map { String(format: "%02x", $0) }.joined()
                }
            }
        }
    }

    // MARK: - Signed spends

    /// A seed wallet holding one confirmed coin, spent through the engine's real build and the
    /// factory's real sign-on-demand signer.
    private func recordSeedSpend(network: WalletNetwork, scriptType: ScriptType) {
        let key = "spend/\(network.rawValue)/\(scriptType.rawValue)"
        capture(key) {
            let factory = self.makeFactory()
            let phrase = Self.mnemonics["m12"]!
            let keys = try factory.restore(network: network, mnemonic: phrase, scriptType: scriptType)
            let managed = ManagedWallet(id: "golden-\(UUID().uuidString)", label: "g", network: network,
                                        externalDescriptor: keys.externalDescriptor,
                                        internalDescriptor: keys.internalDescriptor, scriptType: scriptType)
            try self.recordSpend(key, factory: factory, managed: managed, keys: keys, secret: phrase, single: false)
        }
    }

    private func recordWifSpend(name: String, network: WalletNetwork) {
        let key = "spend/\(network.rawValue)/wif-\(name)"
        capture(key) {
            let factory = self.makeFactory()
            let wif = Self.wifs[name]!.0
            let keys = try factory.restorePrivateKey(network: network, wif: wif)
            let managed = ManagedWallet(id: "golden-\(UUID().uuidString)", label: "g", network: network,
                                        externalDescriptor: keys.externalDescriptor,
                                        internalDescriptor: keys.internalDescriptor, keyType: .wif)
            try self.recordSpend(key, factory: factory, managed: managed, keys: keys, secret: wif, single: true)
        }
    }

    private func recordSpend(_ key: String, factory: BDKWalletEngineFactory, managed: ManagedWallet,
                             keys: WalletKeys, secret: String, single: Bool) throws {
        let network = managed.network
        let net = BDKSeam.network(network)
        let ext = try BDKGoldenShim.descriptor(keys.externalDescriptor, net)
        let int = try BDKGoldenShim.descriptor(keys.internalDescriptor, net)

        // The production signer: built by the factory exactly as the app builds it.
        let real = try factory.engine(for: managed, backendKind: "esplora", backendURL: "https://example.invalid",
                                      backendProxy: nil, loadSecret: { secret })
        guard let realEngine = real as? WalletEngine else { throw WalletError.signingFailed }

        let wallet = try fundedWallet(external: ext, change: single ? nil : int, net: net)
        let engine = WalletEngine(wallet: wallet, persister: try Persister.newInMemory(), network: network,
                                  backend: WalletBackend(kind: .esplora, url: "https://example.invalid"),
                                  signPsbt: realEngine.signPsbt)
        let to = network == .signet ? Self.signetRecipient : Self.recipient
        let script = try Address(address: to, network: net).scriptPubkey()
        let psbt = try engine.buildSend(to: script, amount: Amount(sats: 1_234_567),
                                        feeRate: FeeRate(satPerVByte: 3))
        record["\(key)/finalized"] = "\(try engine.signPsbt(psbt))"
        let tx = try psbt.extractTx()

        record["\(key)/version"] = "\(tx.version())"
        record["\(key)/locktime"] = "\(tx.lockTime())"
        record["\(key)/sequences"] = tx.input().map { String($0.sequence) }.joined(separator: ",")
        record["\(key)/inputs"] = "\(tx.input().count)"
        record["\(key)/witness-items"] = tx.input().map { "\($0.witness.count)" }.joined(separator: ",")
        record["\(key)/scriptsig-empty"] = tx.input().map { "\($0.scriptSig.toBytes().isEmpty)" }.joined(separator: ",")
        record["\(key)/outputs"] = tx.output()
            .map { "\($0.value.toSat()):\($0.scriptPubkey.toBytes().map { String(format: "%02x", $0) }.joined())" }
            .sorted().joined(separator: " ")
        record["\(key)/fee"] = "\(try wallet.calculateFee(tx: tx).toSat())"
        record["\(key)/vsize"] = "\(tx.vsize())"

        // `applyBroadcast`: the wallet must accept its own signed spend, or the next send reselects
        // the coin it just spent (bdk_wallet 3.2.1 started verifying signatures here).
        wallet.applyUnconfirmedTxs(unconfirmedTxs: [UnconfirmedTx(tx: tx, lastSeen: 1_790_000_100)])
        record["\(key)/after/balance"] = "\(wallet.balance().total.toSat())"
        record["\(key)/after/has-spend"] = "\(wallet.transactions().contains { $0.transaction.computeTxid() == tx.computeTxid() })"
        record["\(key)/after/utxos"] = "\(wallet.listUnspent().count)"
    }

    /// A watch-only wallet with one coin of `fundingSats`, confirmed in a block at height 970,000.
    private func fundedWallet(external: Descriptor, change: Descriptor?, net: Network) throws -> Wallet {
        let scratch = change == nil
            ? try Wallet.createSingle(descriptor: external, network: net, persister: try Persister.newInMemory())
            : try Wallet(descriptor: external, changeDescriptor: change!, network: net,
                         persister: try Persister.newInMemory())
        let receive = scratch.revealNextAddress(keychain: .external).address.scriptPubkey().toBytes()
        let funding = try Transaction(transactionBytes: Self.rawTransaction(
            inputs: [(Data(repeating: 0x11, count: 32), 0)], outputs: [(Self.fundingSats, receive)]))
        let genesis = try BlockHash.fromString(hex: net == .signet
            ? "00000008819873e925422c1ff0f99f7cc9bbb232af63a077a480a3633bee1ef6"
            : "000000000019d6689c085ae165831e934ff763ae46a2a6c172b3f1b60a8ce26f")
        let tip = try BlockHash.fromString(hex: String(repeating: "ab", count: 32))
        let changeSet = ChangeSet.fromAggregate(
            descriptor: external, changeDescriptor: change, network: net,
            localChain: LocalChainChangeSet(changes: [ChainChange(height: 0, hash: genesis),
                                                      ChainChange(height: 970_000, hash: tip)]),
            txGraph: TxGraphChangeSet(
                txs: [funding], txouts: [:],
                anchors: [Anchor(confirmationBlockTime: ConfirmationBlockTime(
                    blockId: BlockId(height: 970_000, hash: tip), confirmationTime: 1_790_000_000),
                                 txid: funding.computeTxid())],
                lastSeen: [:], firstSeen: [:], lastEvicted: [:]),
            indexer: IndexerChangeSet(lastRevealed: [external.descriptorId(): 0]))
        let persister = Persister.custom(persistence: FixedChangeSet(changeSet))
        return change == nil
            ? try Wallet.loadSingle(descriptor: external, persister: persister)
            : try Wallet.load(descriptor: external, changeDescriptor: change!, persister: persister)
    }

    // MARK: - Chain-data store across versions

    private static let storeWalletId = "golden-store-wallet"

    private func storeWallet(keys: WalletKeys) -> ManagedWallet {
        ManagedWallet(id: Self.storeWalletId, label: "g", network: .ecashMainnet,
                      externalDescriptor: keys.externalDescriptor, internalDescriptor: keys.internalDescriptor)
    }

    /// Write a store the way a user's phone holds one: revealed addresses on both keychains, an
    /// incoming payment, and our own signed spend of it folded back in.
    private func writeStore(into dir: URL) throws {
        try? FileManager.default.removeItem(at: dir)
        let factory = BDKWalletEngineFactory(chainDataDirectory: dir)
        let phrase = Self.mnemonics["m12"]!
        let keys = try factory.restore(network: .ecashMainnet, mnemonic: phrase)
        let managed = storeWallet(keys: keys)
        let net = BDKSeam.network(.ecashMainnet)
        let ext = try BDKGoldenShim.descriptor(keys.externalDescriptor, net)
        let int = try BDKGoldenShim.descriptor(keys.internalDescriptor, net)

        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let persister = try Persister.newSqlite(path: dir.appendingPathComponent(managed.selectedAccount.storeName).path)
        let wallet = try Wallet(descriptor: ext, changeDescriptor: int, network: net, persister: persister)
        _ = wallet.revealAddressesTo(keychain: .external, index: 7)
        _ = wallet.revealAddressesTo(keychain: .internal, index: 2)
        let receive = wallet.peekAddress(keychain: .external, index: 3).address.scriptPubkey().toBytes()
        let incoming = try Transaction(transactionBytes: Self.rawTransaction(
            inputs: [(Data(repeating: 0x44, count: 32), 1)], outputs: [(Self.fundingSats, receive)]))
        wallet.applyUnconfirmedTxs(unconfirmedTxs: [UnconfirmedTx(tx: incoming, lastSeen: 1_790_000_000)])

        // The signer comes from a factory over a SEPARATE directory: `engine(for:)` opens a store, and
        // it must not touch the one being written.
        let real = try makeFactory().engine(for: managed, backendKind: "esplora", backendURL: "https://example.invalid",
                                            backendProxy: nil, loadSecret: { phrase })
        guard let realEngine = real as? WalletEngine else { throw WalletError.signingFailed }
        let engine = WalletEngine(wallet: wallet, persister: persister, network: .ecashMainnet,
                                  backend: WalletBackend(kind: .esplora, url: "https://example.invalid"),
                                  signPsbt: realEngine.signPsbt)
        let psbt = try engine.buildSend(to: try Address(address: Self.recipient, network: net).scriptPubkey(),
                                        amount: Amount(sats: 1_000_000), feeRate: FeeRate(satPerVByte: 2))
        XCTAssertTrue(try engine.signPsbt(psbt))
        wallet.applyUnconfirmedTxs(unconfirmedTxs: [UnconfirmedTx(tx: try psbt.extractTx(), lastSeen: 1_790_000_100)])
        _ = try wallet.persist(persister: persister)
    }

    /// Open the store through the app's own path (`engine(for:)` → `Wallet.load`) and read back
    /// what the UI shows.
    private func recordLoadedStore(from dir: URL) throws {
        let factory = BDKWalletEngineFactory(chainDataDirectory: dir)
        let phrase = Self.mnemonics["m12"]!
        let keys = try factory.restore(network: .ecashMainnet, mnemonic: phrase)
        capture("store") {
            let engine = try factory.engine(for: self.storeWallet(keys: keys), backendKind: "esplora",
                                            backendURL: "https://example.invalid", backendProxy: nil,
                                            loadSecret: { phrase })
            self.record["store/balance"] = "\(try engine.balance().sats)"
            self.record["store/pending"] = "\(try engine.pendingBalance().sats)"
            self.record["store/unconfirmed"] = "\(try engine.unconfirmedBalance().sats)"
            self.record["store/next-unused"] = try engine.nextUnusedAddress().address
            self.record["store/utxos"] = try engine.listUtxos()
                .map { "\($0.txid):\($0.vout):\($0.amount.sats)" }.sorted().joined(separator: " ")
            self.record["store/txs"] = try engine.transactions()
                .map { "\($0.txid):\($0.netSats):\($0.feeSats.map { String($0) } ?? "-"):\($0.confirmations)" }
                .sorted().joined(separator: " ")
        }
    }

    // MARK: - Helpers

    private func capture(_ key: String, _ body: () throws -> Void) {
        do { try body() } catch { record["\(key)/error"] = "\(error)" }
    }

    private func makeFactory() -> BDKWalletEngineFactory {
        BDKWalletEngineFactory(chainDataDirectory: FileManager.default.temporaryDirectory
            .appendingPathComponent("golden-\(UUID().uuidString)", isDirectory: true))
    }

    private func write(_ record: [String: String], to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(record).write(to: url)
    }

    private final class FixedChangeSet: Persistence, @unchecked Sendable {
        let changeSet: ChangeSet
        init(_ changeSet: ChangeSet) { self.changeSet = changeSet }
        func initialize() throws -> ChangeSet { changeSet }
        func persist(changeset: ChangeSet) throws {}
    }

    /// Version-2 legacy tx with empty scriptSigs, final sequences and lock time 0.
    private static func rawTransaction(inputs: [(Data, UInt32)], outputs: [(UInt64, Data)]) -> Data {
        var bytes = Data([0x02, 0x00, 0x00, 0x00])
        bytes.append(UInt8(inputs.count))
        for (txid, vout) in inputs {
            bytes.append(txid)
            bytes.append(contentsOf: withUnsafeBytes(of: vout.littleEndian) { Array($0) })
            bytes.append(0x00)
            bytes.append(contentsOf: [0xff, 0xff, 0xff, 0xff])
        }
        bytes.append(UInt8(outputs.count))
        for (value, script) in outputs {
            bytes.append(contentsOf: withUnsafeBytes(of: value.littleEndian) { Array($0) })
            bytes.append(UInt8(script.count))
            bytes.append(script)
        }
        bytes.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        return bytes
    }
}
#endif
