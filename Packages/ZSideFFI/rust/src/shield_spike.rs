//! SPIKE: build a complete zSide *shield* transaction (one transparent input -> one Orchard note) with
//! the node's own types crate, then check it with the node's own `verify_authorized_transaction`.
//! Measures what a phone actually pays: the Halo2 proof for a real bundle, plus verification.
//!
//! The transparent input is a made-up deposit UTXO, so the transaction is NOT spendable on any chain:
//! the verifier checks signatures and the proof, not whether the input exists (that's chain state).

use std::time::Instant;

use bip32ish::U31;
use thunder_orchard_types::{
    Authorization, AuthorizedTransaction, OutPoint, Output, OutputContent, PointedOutput, Transaction,
    authorization::{self, BatchVerificationContext, SigningKey, VerifyingKey},
    hash,
    orchard::{Address, Anchor, Builder, BundleFlags, FullViewingKey, NoteValue, Scope},
};

use crate::{THIS_SIDECHAIN, bip32, orchard_spending_key};

#[repr(C)]
#[derive(Debug, Default, Clone, Copy)]
pub struct ShieldReport {
    /// Halo2 proof for the bundle (includes building the proving key on the first call).
    pub proof_millis: i64,
    /// The node's full transaction verification (binding sig, spend auth, proof, transparent sigs).
    pub verify_millis: i64,
    /// Borsh size of the authorized transaction, as `submit_transaction` would receive it.
    pub tx_bytes: i64,
    pub orchard_actions: i32,
}

/// Transparent signing key `index`, as thunder-orchard `Wallet::get_tx_signing_key`.
fn transparent_signing_key(bip39_seed: &[u8], index: u32) -> Result<SigningKey, String> {
    let mut xpriv = bip32::new_master_xpriv(bip39_seed);
    for level in [43, 1899, 0, THIS_SIDECHAIN, 0] {
        xpriv = xpriv
            .derive_hardened(U31::new(level).ok_or("level")?)
            .map_err(|e| format!("derive: {e:?}"))?;
    }
    xpriv = xpriv
        .derive_non_hardened(U31::new(index).ok_or("index")?)
        .map_err(|e| format!("derive: {e:?}"))?;
    SigningKey::from_scalar(xpriv.secret_scalar).map_err(|e| format!("signing key: {e:?}"))
}

pub fn shield(bip39_seed: &[u8], value_in_sats: u64, shield_sats: u64) -> Result<ShieldReport, String> {
    let mut rng = rand::rng();

    // The coin being shielded: a deposit to transparent address 0.
    let signing_key = transparent_signing_key(bip39_seed, 0)?;
    let verifying_key = VerifyingKey::from(&signing_key);
    let outpoint = OutPoint::Deposit(bitcoin::OutPoint::null());
    let spent = Output {
        address: authorization::get_address(verifying_key),
        content: OutputContent::Value(bitcoin::Amount::from_sat(value_in_sats)),
    };
    let utxo_hash = hash(&PointedOutput { outpoint, output: spent });

    // The Orchard bundle: no spends (like the node's shield without consolidation), one note to
    // shielded address 0; the builder pads to two actions.
    let sk = orchard_spending_key(bip39_seed).map_err(|e| format!("{e:?}"))?;
    let fvk = FullViewingKey::from(&sk);
    let ovk = fvk.to_ovk(Scope::Internal);
    let recipient = Address(fvk.address_at(0u32, Scope::External));
    let mut builder = Builder::new(BundleFlags::SPENDS_DISABLED, true, Anchor::empty_tree());
    builder
        .add_output(Some(ovk.clone()), recipient, NoteValue::from_raw(shield_sats), [0u8; 512])
        .map_err(|e| format!("add_output: {e:?}"))?;
    let (bundle, _meta) = builder
        .build(&mut rng, Some(ovk))
        .map_err(|e| format!("build: {e:?}"))?
        .ok_or("no bundle")?;

    let started = Instant::now();
    let bundle = bundle.create_proof(&mut rng).map_err(|e| format!("prove: {e:?}"))?;
    let proof_millis = started.elapsed().as_millis() as i64;
    let orchard_actions = bundle.actions().len() as i32;

    let transaction = Transaction {
        inputs: vec![(outpoint, utxo_hash)].into(),
        proof: Default::default(),
        outputs: Vec::new().into(),
        orchard_bundle: Some(bundle),
    };
    // Orchard binding signature over the txid (no spends, so no spend-auth keys), then the
    // transparent input's FROST signature over borsh(transaction) — the node's own two signing steps.
    let transaction = authorization::sign_orchard(&mut rng, &[], transaction)
        .map_err(|e| format!("sign_orchard: {e:?}"))?;
    let signature =
        authorization::sign(&mut rng, &signing_key, &transaction).map_err(|e| format!("sign: {e:?}"))?;
    let authorized = AuthorizedTransaction {
        transaction,
        authorizations: vec![Authorization { verifying_key, signature }],
    };

    let started = Instant::now();
    authorization::verify_authorized_transaction(&BatchVerificationContext::new(&mut rng), &authorized)
        .map_err(|e| format!("node verifier rejected it: {e:?}"))?;
    let verify_millis = started.elapsed().as_millis() as i64;

    let tx_bytes = borsh::to_vec(&authorized).map_err(|e| format!("borsh: {e}"))?.len() as i64;
    Ok(ShieldReport { proof_millis, verify_millis, tx_bytes, orchard_actions })
}
