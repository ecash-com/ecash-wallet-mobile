//! SPIKE: the smallest useful zSide Orchard surface, behind a plain C ABI so native Swift can call it on
//! iOS AND on Android (Skip Fuse compiles Swift natively there, so no Kotlin/JNI layer is needed).
//!
//! It answers two questions:
//! 1. Does an Orchard + Halo2 Rust library link into the app and run on a real device?
//!    -> `zside_shielded_address` (derivation identical to thunder-orchard's wallet).
//! 2. How heavy is proving on a phone? -> `zside_build_proving_key_millis` (the Halo2 proving key every
//!    shielded spend needs; built in memory, no parameter download).
//!
//! No panic may cross the FFI boundary: every entry point catches unwinds and returns an error code.

#[allow(dead_code)] // copied verbatim from the node; not every alias is used here
mod bip32;
mod shield_spike;
pub use shield_spike::ShieldReport;

use std::{ffi::c_char, panic::catch_unwind, time::Instant};

use bip32ish::U31;

/// thunder-orchard `THIS_SIDECHAIN`.
const THIS_SIDECHAIN: u32 = 98;

/// thunder-orchard `ShieldedAddress::BECH32M_HRP`.
const SHIELDED_HRP: bech32::Hrp = bech32::Hrp::parse_unchecked("t-shld");

/// Error codes (negative). Positive returns are byte counts / milliseconds.
pub const ZSIDE_ERR_BAD_ARGUMENT: i32 = -1;
pub const ZSIDE_ERR_DERIVATION: i32 = -2;
pub const ZSIDE_ERR_BUFFER_TOO_SMALL: i32 = -3;
pub const ZSIDE_ERR_PANIC: i32 = -99;

#[derive(Debug)]
pub enum Error {
    Derivation,
}

/// The wallet's Orchard spending key, exactly as thunder-orchard `Wallet::get_orchard_spending_key`:
/// ristretto bip32ish master from the BIP39 seed, then `m/43'/1899'/0'/98'/2'/0'`, then the account
/// scalar's bytes as the ZIP-32 seed (coin type 0, account 0).
pub fn orchard_spending_key(bip39_seed: &[u8]) -> Result<orchard::keys::SpendingKey, Error> {
    let mut xpriv = bip32::new_master_xpriv(bip39_seed);
    for level in [43, 1899, 0, THIS_SIDECHAIN, 2, 0] {
        let index = U31::new(level).ok_or(Error::Derivation)?;
        xpriv = xpriv.derive_hardened(index).map_err(|_| Error::Derivation)?;
    }
    orchard::keys::SpendingKey::from_zip32_seed(
        &xpriv.secret_scalar.to_bytes(),
        0,
        zip32::AccountId::ZERO,
    )
    .map_err(|_| Error::Derivation)
}

/// External shielded address `index` (thunder-orchard `get_new_orchard_address` hands out 0, 1, 2, …),
/// Bech32m-encoded as the node prints it.
pub fn shielded_address(bip39_seed: &[u8], index: u32) -> Result<String, Error> {
    let sk = orchard_spending_key(bip39_seed)?;
    let fvk = orchard::keys::FullViewingKey::from(&sk);
    let address = fvk.address_at(index, zip32::Scope::External);
    bech32::encode::<bech32::Bech32m>(SHIELDED_HRP, &address.to_raw_address_bytes())
        .map_err(|_| Error::Derivation)
}

/// Static, NUL-terminated version string.
#[unsafe(no_mangle)]
pub extern "C" fn zside_ffi_version() -> *const c_char {
    c"zside_ffi 0.0.1 (thunder-orchard 61181fe, orchard 0.14.0)".as_ptr()
}

/// Write external shielded address `index` for a 64-byte BIP39 seed into `out` (not NUL-terminated).
/// Returns the number of bytes written, or a negative `ZSIDE_ERR_*`.
///
/// # Safety
/// `seed` must point to `seed_len` readable bytes and `out` to `out_cap` writable bytes.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zside_shielded_address(
    seed: *const u8,
    seed_len: usize,
    index: u32,
    out: *mut u8,
    out_cap: usize,
) -> i32 {
    if seed.is_null() || out.is_null() || seed_len != 64 {
        return ZSIDE_ERR_BAD_ARGUMENT;
    }
    // SAFETY: caller contract above; copied out so nothing borrowed crosses the unwind boundary.
    let seed_bytes = unsafe { std::slice::from_raw_parts(seed, seed_len) }.to_vec();
    let result = catch_unwind(move || shielded_address(&seed_bytes, index));
    match result {
        Err(_) => ZSIDE_ERR_PANIC,
        Ok(Err(_)) => ZSIDE_ERR_DERIVATION,
        Ok(Ok(address)) => {
            let bytes = address.as_bytes();
            if bytes.len() > out_cap {
                return ZSIDE_ERR_BUFFER_TOO_SMALL;
            }
            // SAFETY: bounds checked against out_cap.
            unsafe { std::ptr::copy_nonoverlapping(bytes.as_ptr(), out, bytes.len()) };
            bytes.len() as i32
        }
    }
}

/// Build the Orchard (Halo2) proving key and return how long it took in milliseconds, or a negative
/// `ZSIDE_ERR_*`. Spike-only measurement of the one-off cost before a phone's first shielded spend.
#[unsafe(no_mangle)]
pub extern "C" fn zside_build_proving_key_millis() -> i64 {
    let result = catch_unwind(|| {
        let start = Instant::now();
        let pk = orchard::circuit::ProvingKey::build();
        std::hint::black_box(&pk);
        start.elapsed().as_millis() as i64
    });
    result.unwrap_or(ZSIDE_ERR_PANIC as i64)
}

/// Build, prove, sign and node-verify a shield transaction for a 64-byte BIP39 seed (a made-up
/// 100,000-sat deposit, 90,000 sats shielded). Fills `report` and returns 0, or a negative
/// `ZSIDE_ERR_*`. Spike measurement.
///
/// # Safety
/// `seed` must point to `seed_len` readable bytes and `report` to a writable `ShieldReport`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zside_spike_shield(
    seed: *const u8,
    seed_len: usize,
    report: *mut ShieldReport,
) -> i32 {
    if seed.is_null() || report.is_null() || seed_len != 64 {
        return ZSIDE_ERR_BAD_ARGUMENT;
    }
    // SAFETY: caller contract above.
    let seed_bytes = unsafe { std::slice::from_raw_parts(seed, seed_len) }.to_vec();
    match catch_unwind(move || shield_spike::shield(&seed_bytes, 100_000, 90_000)) {
        Err(_) => ZSIDE_ERR_PANIC,
        Ok(Err(_)) => ZSIDE_ERR_DERIVATION,
        Ok(Ok(r)) => {
            // SAFETY: caller contract above.
            unsafe { *report = r };
            0
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// BIP39 seed of "abandon abandon … about" with an empty passphrase (the canonical vector).
    const ABANDON_SEED_HEX: &str = "5eb00bbddcf069084889a8ab9155568165f5c453ccb85e70811aaed6f6da5fc19a5ac40b389cd370d086206dec8aa6c43daea6690f20ad3d8d48b2d2ce9e38e4";

    fn seed() -> Vec<u8> {
        (0..ABANDON_SEED_HEX.len())
            .step_by(2)
            .map(|i| u8::from_str_radix(&ABANDON_SEED_HEX[i..i + 2], 16).unwrap())
            .collect()
    }

    /// GOLDEN: produced by the node itself — thunder-orchard @ 61181fe `Wallet::set_seed_from_mnemonic`
    /// ("abandon … about") then `get_new_orchard_address` twice, Bech32m-encoded (2026-12-02).
    const NODE_ADDRESS_0: &str = "t-shld1su3e0y9kv7r2u8gcx4m8l94q2g359lum4wwd0z8azprqj7slxqnsg9zr74uee5uj7p5q7fj2s73";
    const NODE_ADDRESS_1: &str = "t-shld1ur40h6l82usl6j8h9kk3sdhu906ygrazm7vln9pw9ev937xaswax85a2750xw6mqeqvjg4gfea8";

    #[test]
    fn addresses_match_the_node() {
        assert_eq!(shielded_address(&seed(), 0).unwrap(), NODE_ADDRESS_0);
        assert_eq!(shielded_address(&seed(), 1).unwrap(), NODE_ADDRESS_1);
    }

    /// A whole shield transaction built with the node's types crate passes the node's own verifier.
    #[test]
    fn shield_transaction_passes_the_node_verifier() {
        let report = shield_spike::shield(&seed(), 100_000, 90_000).unwrap();
        println!("{report:?}");
        assert_eq!(report.orchard_actions, 2);
        assert!(report.tx_bytes > 0);
    }

    #[test]
    fn ffi_round_trip_and_bad_arguments() {
        let s = seed();
        let mut buf = [0u8; 128];
        let n = unsafe { zside_shielded_address(s.as_ptr(), s.len(), 0, buf.as_mut_ptr(), buf.len()) };
        assert!(n > 0);
        assert_eq!(std::str::from_utf8(&buf[..n as usize]).unwrap(), shielded_address(&s, 0).unwrap());
        let short = unsafe { zside_shielded_address(s.as_ptr(), 32, 0, buf.as_mut_ptr(), buf.len()) };
        assert_eq!(short, ZSIDE_ERR_BAD_ARGUMENT);
        let tiny = unsafe { zside_shielded_address(s.as_ptr(), s.len(), 0, buf.as_mut_ptr(), 8) };
        assert_eq!(tiny, ZSIDE_ERR_BUFFER_TOO_SMALL);
    }
}
