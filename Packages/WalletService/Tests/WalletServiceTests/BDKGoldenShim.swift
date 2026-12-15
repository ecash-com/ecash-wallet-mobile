// Copyright (C) 2026 LayerTwo Labs and contributors
// Licensed under the GNU General Public License v2.0 or later
// SPDX-License-Identifier: GPL-2.0-or-later

#if !SKIP
import BitcoinDevKit

/// The one BDK constructor `BDKUpgradeGoldenTests` needs whose signature changed between bdk-ffi
/// 2.3 (`network: Network`) and 3.x (`networkKind: NetworkKind`). Kept apart so the golden test
/// itself is byte-identical on both versions.
enum BDKGoldenShim {
    static let bdkVersion = "3.2.0"

    static func descriptor(_ string: String, _ network: Network) throws -> Descriptor {
        try Descriptor(descriptor: string, networkKind: network == .bitcoin ? .main : .test)
    }
}
#endif
