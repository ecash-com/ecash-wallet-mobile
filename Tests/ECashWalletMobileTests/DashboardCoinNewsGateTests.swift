// Copyright (C) 2026 LayerTwo Labs and contributors
// Licensed under the GNU General Public License v2.0 or later
// SPDX-License-Identifier: GPL-2.0-or-later

import Testing
import WalletService
@testable import ECashWalletMobile

/// Availability is injected, so these don't depend on the remote config cached in `UserDefaults`.
@Suite struct DashboardCoinNewsGateTests {
    /// Today's world: only Signet has a board.
    private let signetOnly: (WalletNetwork) -> Bool = { $0 == .signet }

    @Test func signetWalletSeesItsBoard() {
        #expect(DashboardCoinNewsGate.shows(walletNetwork: .signet, dashboardNetwork: .ecashMainnet,
                                            isAvailable: signetOnly))
    }

    @Test func mainnetWalletSeesTheNotLiveNoteWithoutABoard() {
        #expect(DashboardCoinNewsGate.shows(walletNetwork: .ecashMainnet, dashboardNetwork: .ecashMainnet,
                                            isAvailable: signetOnly))
    }

    @Test func mainnetBoardShowsOnceTheConfigPublishesOne() {
        #expect(DashboardCoinNewsGate.shows(walletNetwork: .ecashMainnet, dashboardNetwork: .ecashMainnet,
                                            isAvailable: { $0 == .ecashMainnet }))
    }

    @Test func hiddenWhereThereIsNoBoardAndItIsNotTheDashboardNetwork() {
        for network in [WalletNetwork.bitcoin, .thunderMainnet, .thunder, .ecashBeta] {
            #expect(!DashboardCoinNewsGate.shows(walletNetwork: network, dashboardNetwork: .ecashMainnet,
                                                 isAvailable: signetOnly), "\(network)")
        }
    }

    @Test func hiddenWithNoSelectedWallet() {
        #expect(!DashboardCoinNewsGate.shows(walletNetwork: nil, dashboardNetwork: .ecashMainnet,
                                             isAvailable: { _ in true }))
    }

    /// The real rule never offers CoinNews on Bitcoin, whatever the config says.
    @Test func bitcoinNeverHasABoard() {
        #expect(!CoinNewsAvailability.isAvailable(on: .bitcoin))
        #expect(!DashboardCoinNewsGate.shows(walletNetwork: .bitcoin, dashboardNetwork: .ecashMainnet))
    }
}
