#!/usr/bin/env bash
# SPIKE: build the zside_ffi Rust library for every platform the app ships on, into artifacts/ (gitignored).
#   Apple   -> artifacts/ZSideFFIRust.xcframework (iOS device, iOS simulator, macOS host for `swift test`)
#   Android -> artifacts/ZSideFFIAndroid.artifactbundle: a static-library artifact bundle (SE-0482) with
#              one library per ABI the APK ships (arm64-v8a, x86_64, armeabi-v7a).
#
# Needs: rustup targets aarch64-apple-ios aarch64-apple-ios-sim aarch64-linux-android x86_64-linux-android
# armv7-linux-androideabi, and the Android NDK.
set -euo pipefail
cd "$(dirname "$0")"
# Cargo's output lives under .build/ (also set in rust/.cargo/config.toml for hand-run cargo): Skip
# copies each package into the Android Gradle project but skips .build folders. With rust/target,
# `skip export` archived ~5 GB of Rust build output.
export CARGO_TARGET_DIR="$PWD/.build/rust"

NDK_ROOT="${ANDROID_NDK_ROOT:-$(ls -d "$HOME"/Library/Android/sdk/ndk/* | sort -V | tail -1)}"
NDK_BIN="$NDK_ROOT/toolchains/llvm/prebuilt/darwin-x86_64/bin"
# API 28 = the app's minSdk (Skip Fuse floor).
export CC_aarch64_linux_android="$NDK_BIN/aarch64-linux-android28-clang"
export CC_x86_64_linux_android="$NDK_BIN/x86_64-linux-android28-clang"
export CC_armv7_linux_androideabi="$NDK_BIN/armv7a-linux-androideabi28-clang"
export AR_aarch64_linux_android="$NDK_BIN/llvm-ar" AR_x86_64_linux_android="$NDK_BIN/llvm-ar"
export AR_armv7_linux_androideabi="$NDK_BIN/llvm-ar"
export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$CC_aarch64_linux_android"
export CARGO_TARGET_X86_64_LINUX_ANDROID_LINKER="$CC_x86_64_linux_android"
export CARGO_TARGET_ARMV7_LINUX_ANDROIDEABI_LINKER="$CC_armv7_linux_androideabi"

export IPHONEOS_DEPLOYMENT_TARGET=26.0
# NOT exported: with MACOSX_DEPLOYMENT_TARGET in the environment, cargo's HOST proc-macro dylibs link
# broken on macOS 27 / Xcode 27 ("mis-aligned LINKEDIT string pool" -> "can't find crate for
# `zeroize_derive`" etc.). The macOS slice only serves host `swift test`, so rustc's default is fine;
# the value is used for the `ld -r` step below only.
MACOS_MIN=14.0

# Rust target -> Swift triple, for the Android ABIs. Default arm64 only: the app ships arm64-v8a alone
# (Android/app/build.gradle.kts abiFilters) and Skip's `--arch all` is broken (scripts/build-apk.sh).
# Opt in to more with ZSIDE_ANDROID_ABIS="aarch64 x86_64 armv7" (all three verified to build).
android_abi() {   # (macOS bash 3.2: no associative arrays)
  case "$1" in
    aarch64) echo aarch64-linux-android:aarch64-unknown-linux-android ;;
    x86_64)  echo x86_64-linux-android:x86_64-unknown-linux-android ;;
    armv7)   echo armv7-linux-androideabi:armv7-unknown-linux-androideabi ;;
    *) echo "unknown ABI: $1" >&2; exit 1 ;;
  esac
}
ANDROID=()
for abi in ${ZSIDE_ANDROID_ABIS:-aarch64}; do ANDROID+=("$(android_abi "$abi")"); done
TARGETS=(aarch64-apple-ios aarch64-apple-ios-sim aarch64-apple-darwin "${ANDROID[@]%%:*}")
for t in "${TARGETS[@]}"; do
  echo "▸ cargo build --release --target $t"
  (cd rust && cargo build --release --lib --target "$t")
done

# Hide every symbol except our zside_* entry points. A Rust staticlib exports far more than its API:
# the blake3 crate's C-named `blake3_*` functions collided with our vendored SwiftBlake3 at link time
# (duplicate symbol), and Rust std itself would collide with any other Rust staticlib (bdk-swift's).
# So: prelink the whole archive into ONE relocatable object, demote everything but the API to local
# symbols, and re-archive that single object.
EXPORTS=(zside_ffi_version zside_shielded_address zside_build_proving_key_millis zside_spike_shield)
WORK=$CARGO_TARGET_DIR/localized && rm -rf "$WORK" && mkdir -p "$WORK"

localize_apple() {   # $1 = rust target, $2 = ld platform, $3 = min OS
  local dir="$WORK/$1" && mkdir -p "$dir"
  printf '_%s\n' "${EXPORTS[@]}" > "$dir/exports.txt"
  # -r keeps it relocatable; private externs become local (no -keep_private_externs).
  xcrun ld -r -arch arm64 -platform_version "$2" "$3" "$3" -exported_symbols_list "$dir/exports.txt" \
    -all_load "$CARGO_TARGET_DIR/$1/release/libzside_ffi.a" -o "$dir/zside_ffi.o"
  xcrun libtool -static -o "$dir/libzside_ffi.a" "$dir/zside_ffi.o"
}

localize_android() {   # $1 = rust target
  local dir="$WORK/$1" && mkdir -p "$dir"
  "$NDK_BIN/ld.lld" -r --whole-archive "$CARGO_TARGET_DIR/$1/release/libzside_ffi.a" -o "$dir/zside_ffi.o"
  local keep=() && for s in "${EXPORTS[@]}"; do keep+=(--keep-global-symbol="$s"); done
  "$NDK_BIN/llvm-objcopy" "${keep[@]}" "$dir/zside_ffi.o"
  "$NDK_BIN/llvm-ar" rcs "$dir/libzside_ffi.a" "$dir/zside_ffi.o"
}

localize_apple aarch64-apple-ios ios "$IPHONEOS_DEPLOYMENT_TARGET"
localize_apple aarch64-apple-ios-sim ios-simulator "$IPHONEOS_DEPLOYMENT_TARGET"
localize_apple aarch64-apple-darwin macos "$MACOS_MIN"
for pair in "${ANDROID[@]}"; do localize_android "${pair%%:*}"; done

LIB=$WORK/%s/libzside_ffi.a
rm -rf artifacts && mkdir -p artifacts
# Libraries only, no headers: the header + module map live in the CZSideFFI target, so the xcframework
# can't define a second clashing module.
xcodebuild -create-xcframework \
  -library "$(printf "$LIB" aarch64-apple-ios)" \
  -library "$(printf "$LIB" aarch64-apple-ios-sim)" \
  -library "$(printf "$LIB" aarch64-apple-darwin)" \
  -output artifacts/ZSideFFIRust.xcframework

# Android: one static library per ABI. Each variant names the triple with and without the API level
# (Skip builds for `…-android28`; matching both keeps a minSdk bump from silently dropping a variant).
BUNDLE=artifacts/ZSideFFIAndroid.artifactbundle
mkdir -p "$BUNDLE"
variants=()
for pair in "${ANDROID[@]}"; do
  rust="${pair%%:*}" swift="${pair##*:}"
  mkdir -p "$BUNDLE/$rust" && cp "$(printf "$LIB" "$rust")" "$BUNDLE/$rust/"
  variants+=("{ \"path\": \"$rust/libzside_ffi.a\", \"supportedTriples\": [\"$swift\", \"${swift}28\"] }")
done
joined="$(IFS=,; echo "${variants[*]}")"
cat > "$BUNDLE/info.json" <<JSON
{
  "schemaVersion": "1.0",
  "artifacts": {
    "ZSideFFIAndroid": { "type": "staticLibrary", "version": "0.0.1", "variants": [ $joined ] }
  }
}
JSON
echo "✓ artifacts/ ready"
du -sh artifacts/*
