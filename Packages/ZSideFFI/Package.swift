// swift-tools-version: 6.1

import PackageDescription

// SPIKE (branch zside-orchard-ffi-spike): zSide's shielded pool (Zcash Orchard + Halo2) only exists in
// Rust, so this package links a prebuilt Rust static library (rust/, built by build-rust.sh into the
// gitignored artifacts/) and exposes it to native Swift through a C module. Under Skip Fuse the app is
// native Swift on Android too, so the SAME Swift wrapper calls the SAME C interface on both platforms.
//
// The prebuilt library arrives as one binary target per platform family:
// - Apple: an xcframework (iOS device, iOS simulator, macOS host for `swift test`).
// - Android: a static-library artifact bundle (SE-0482), one library per ABI, chosen by target triple.
//   Needs the Swift 6.4 toolchain Skip builds Android with; verified with `swift build --swift-sdk`.

let package = Package(
    name: "ZSideFFI",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "ZSideFFI", targets: ["ZSideFFI"]),
    ],
    targets: [
        .binaryTarget(name: "ZSideFFIRust", path: "artifacts/ZSideFFIRust.xcframework"),
        .binaryTarget(name: "ZSideFFIAndroid", path: "artifacts/ZSideFFIAndroid.artifactbundle"),
        .target(
            name: "CZSideFFI",
            dependencies: [
                .target(name: "ZSideFFIRust", condition: .when(platforms: [.iOS, .macOS])),
                .target(name: "ZSideFFIAndroid", condition: .when(platforms: [.android])),
            ],
            // Rust's float math calls libm; the app gets it through Foundation, a bare binary doesn't.
            linkerSettings: [.linkedLibrary("m", .when(platforms: [.android]))]
        ),
        .target(name: "ZSideFFI", dependencies: ["CZSideFFI"]),
        .testTarget(name: "ZSideFFITests", dependencies: ["ZSideFFI"]),
    ]
)
