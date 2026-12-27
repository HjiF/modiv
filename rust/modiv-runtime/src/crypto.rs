use aes_gcm::{
    aead::{Aead, KeyInit, Payload},
    Aes256Gcm, Nonce,
};
use ed25519_dalek::{Signature, Signer, SigningKey, Verifier, VerifyingKey};
use rand_core::{OsRng, RngCore};
use sha2::{Digest, Sha256};
use thiserror::Error;

#[derive(Debug, Error)]
pub enum CryptoError {
    #[error("sha256 pin mismatch: expected {expected}, actual {actual}")]
    Sha256Mismatch { expected: String, actual: String },
    #[error("invalid ed25519 public key: {0}")]
    InvalidPublicKey(String),
    #[error("ed25519 signature verification failed")]
    SignatureInvalid,
    #[error("vault encryption failed")]
    EncryptFailed,
    #[error("vault decryption failed")]
    DecryptFailed,
    #[error("ciphertext too short")]
    CiphertextTooShort,
}

pub fn sha256_hex(data: &[u8]) -> String {
    let mut hasher = Sha256::new();
    hasher.update(data);
    hex::encode(hasher.finalize())
}

pub fn verify_sha256_pin(data: &[u8], expected_hex: &str) -> Result<String, CryptoError> {
    let actual = sha256_hex(data);
    let expected = expected_hex.trim().to_ascii_lowercase();
    if expected.is_empty() || actual == expected {
        Ok(actual)
    } else {
        Err(CryptoError::Sha256Mismatch { expected, actual })
    }
}

pub fn verify_ed25519_signature(
    public_key_bytes: &[u8; 32],
    message: &[u8],
    signature_bytes: &[u8; 64],
) -> Result<(), CryptoError> {
    let verifying_key = VerifyingKey::from_bytes(public_key_bytes)
        .map_err(|e| CryptoError::InvalidPublicKey(e.to_string()))?;
    let signature = Signature::from_bytes(signature_bytes);
    verifying_key
        .verify(message, &signature)
        .map_err(|_| CryptoError::SignatureInvalid)
}

pub fn ed25519_generate_keypair_hex() -> (String, String) {
    let mut secret = [0u8; 32];
    OsRng.fill_bytes(&mut secret);
    let signing_key = SigningKey::from_bytes(&secret);
    let verifying_key = signing_key.verifying_key();
    (
        hex::encode(verifying_key.as_bytes()),
        hex::encode(signing_key.to_bytes()),
    )
}

pub fn ed25519_sign_hex(secret_key_hex: &str, message: &[u8]) -> Result<String, CryptoError> {
    let raw = hex::decode(secret_key_hex.trim())
        .map_err(|e| CryptoError::InvalidPublicKey(format!("invalid secret key hex: {e}")))?;
    let bytes: [u8; 32] = raw
        .try_into()
        .map_err(|_| CryptoError::InvalidPublicKey("secret key must be 32 bytes".to_string()))?;
    let signing_key = SigningKey::from_bytes(&bytes);
    let sig = signing_key.sign(message);
    Ok(hex::encode(sig.to_bytes()))
}

pub fn ed25519_verify_hex(
    public_key_hex: &str,
    message: &[u8],
    signature_hex: &str,
) -> Result<bool, CryptoError> {
    let pk_raw = hex::decode(public_key_hex.trim())
        .map_err(|e| CryptoError::InvalidPublicKey(format!("invalid public key hex: {e}")))?;
    let pk_bytes: [u8; 32] = pk_raw
        .try_into()
        .map_err(|_| CryptoError::InvalidPublicKey("public key must be 32 bytes".to_string()))?;
    let sig_raw = hex::decode(signature_hex.trim())
        .map_err(|_| CryptoError::SignatureInvalid)?;
    let sig_bytes: [u8; 64] = sig_raw
        .try_into()
        .map_err(|_| CryptoError::SignatureInvalid)?;
    match verify_ed25519_signature(&pk_bytes, message, &sig_bytes) {
        Ok(()) => Ok(true),
        Err(CryptoError::SignatureInvalid) => Ok(false),
        Err(e) => Err(e),
    }
}

pub fn vault_encrypt_aes256_gcm(
    key: &[u8; 32],
    plaintext: &[u8],
    aad: &[u8],
) -> Result<Vec<u8>, CryptoError> {
    let cipher = Aes256Gcm::new_from_slice(key).map_err(|_| CryptoError::EncryptFailed)?;
    let mut nonce_bytes = [0u8; 12];
    OsRng.fill_bytes(&mut nonce_bytes);
    let nonce = Nonce::from_slice(&nonce_bytes);
    let ciphertext = cipher
        .encrypt(nonce, Payload { msg: plaintext, aad })
        .map_err(|_| CryptoError::EncryptFailed)?;
    let mut out = Vec::with_capacity(12 + ciphertext.len());
    out.extend_from_slice(&nonce_bytes);
    out.extend_from_slice(&ciphertext);
    Ok(out)
}

pub fn vault_decrypt_aes256_gcm(
    key: &[u8; 32],
    ciphertext_with_nonce: &[u8],
    aad: &[u8],
) -> Result<Vec<u8>, CryptoError> {
    if ciphertext_with_nonce.len() < 12 {
        return Err(CryptoError::CiphertextTooShort);
    }
    let (nonce_bytes, ciphertext) = ciphertext_with_nonce.split_at(12);
    let cipher = Aes256Gcm::new_from_slice(key).map_err(|_| CryptoError::DecryptFailed)?;
    let nonce = Nonce::from_slice(nonce_bytes);
    cipher
        .decrypt(nonce, Payload { msg: ciphertext, aad })
        .map_err(|_| CryptoError::DecryptFailed)
}
