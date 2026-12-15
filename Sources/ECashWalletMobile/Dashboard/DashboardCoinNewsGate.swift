// Copyright (C) 2026 LayerTwo Labs and contributors
// Licensed under the GNU General Public License v2.0 or later
// SPDX-License-Identifier: GPL-2.0-or-later

import WalletService

/// Whether the Dashboard shows its Coin News section, which follows the SELECTED WALLET's network.
///
/// - Shown wherever that network has a CoinNews board (`CoinNewsAvailability`): L2L Signet today,
///   eCash mainnet as soon as the remote config publishes an indexer URL for it. The section header
///   names the network, so a Signet board can't be read as mainnet's.
/// - Also shown on the Dashboard's own network (eCash mainnet) when it has no board yet, as a short
///   "isn't live on eCash yet" note — that's the network the rest of the Dashboard describes.
/// - Hidden everywhere else (Bitcoin, Thunder, retired forks without a board).
///
/// Until 2026-12-15 it was shown ONLY on the Dashboard's network, so with no mainnet indexer it was
/// never more than the placeholder, and Signet — the one network with a board — never saw it.
enum DashboardCoinNewsGate {
    static func shows(walletNetwork: WalletNetwork?,
                      dashboardNetwork: WalletNetwork?,
                      isAvailable: (WalletNetwork) -> Bool = CoinNewsAvailability.isAvailable(on:)) -> Bool {
        guard let walletNetwork else { return false }
        return isAvailable(walletNetwork) || walletNetwork == dashboardNetwork
    }
}
