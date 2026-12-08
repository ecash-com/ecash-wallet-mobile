// C interface of the zside_ffi Rust crate (rust/src/lib.rs). Keep in step with it by hand: SPIKE.
#ifndef ZSIDE_FFI_H
#define ZSIDE_FFI_H

#include <stddef.h>
#include <stdint.h>

#define ZSIDE_ERR_BAD_ARGUMENT (-1)
#define ZSIDE_ERR_DERIVATION (-2)
#define ZSIDE_ERR_BUFFER_TOO_SMALL (-3)
#define ZSIDE_ERR_PANIC (-99)

/// Static, NUL-terminated version string.
const char *zside_ffi_version(void);

/// External shielded address `index` for a 64-byte BIP39 seed, Bech32m, written to `out` without a NUL.
/// Returns the byte count, or a negative ZSIDE_ERR_*.
int32_t zside_shielded_address(const uint8_t *seed, size_t seed_len, uint32_t index,
                               uint8_t *out, size_t out_cap);

/// Builds the Orchard (Halo2) proving key; returns milliseconds taken, or a negative ZSIDE_ERR_*.
int64_t zside_build_proving_key_millis(void);

/// Spike measurement of one shield transaction (rust/src/shield_spike.rs).
typedef struct {
    int64_t proof_millis;
    int64_t verify_millis;
    int64_t tx_bytes;
    int32_t orchard_actions;
} ZSideShieldReport;

/// Builds, proves, signs and node-verifies a shield transaction for a 64-byte BIP39 seed (a made-up
/// deposit; not spendable anywhere). Fills `report`; returns 0 or a negative ZSIDE_ERR_*.
int32_t zside_spike_shield(const uint8_t *seed, size_t seed_len, ZSideShieldReport *report);

#endif
