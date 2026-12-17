use aes_gcm::aead::{Aead, KeyInit, Payload};
use aes_gcm::{Aes256Gcm, Nonce};
use base64::{engine::general_purpose::STANDARD as B64, Engine as _};
use hkdf::Hkdf;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use x25519_dalek::{PublicKey, StaticSecret};
use zeroize::Zeroizing;

#[derive(Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct GeneratedIdentityKeypair {
    pub private_key_b64: String,
    pub public_key_b64: String,
}

#[derive(Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct EncryptedEnvelope {
    pub ok: bool,
    pub ciphertext_b64: String,
    pub nonce_b64: String,
    pub error: Option<String>,
}

fn decode_key32(b64: &str) -> Result<Zeroizing<[u8; 32]>, String> {
    let raw = B64
        .decode(b64.trim())
        .map_err(|_| "Некорректная кодировка ключа.".to_string())?;
    if raw.len() != 32 {
        return Err(format!("Некорректная длина ключа: {} байт.", raw.len()));
    }
    let mut arr = Zeroizing::new([0u8; 32]);
    arr.copy_from_slice(&raw);
    Ok(arr)
}

pub fn generate_identity_keypair() -> Result<GeneratedIdentityKeypair, String> {
    let mut secret_bytes = Zeroizing::new([0u8; 32]);
    getrandom::getrandom(&mut *secret_bytes)
        .map_err(|_| "Ошибка генерации случайных байтов.".to_string())?;
    let secret = StaticSecret::from(*secret_bytes);
    let public = PublicKey::from(&secret);
    Ok(GeneratedIdentityKeypair {
        private_key_b64: B64.encode(secret.to_bytes()),
        public_key_b64: B64.encode(public.as_bytes()),
    })
}

pub fn public_key_from_private(private_key_b64: &str) -> Result<String, String> {
    let priv_bytes = decode_key32(private_key_b64)?;
    let secret = StaticSecret::from(*priv_bytes);
    let public = PublicKey::from(&secret);
    Ok(B64.encode(public.as_bytes()))
}

fn derive_chat_aes_key(
    our_priv_b64: &str,
    peer_pub_b64: &str,
    chat_id: &str,
) -> Result<Zeroizing<[u8; 32]>, String> {
    let priv_bytes = decode_key32(our_priv_b64)?;
    let peer_bytes = decode_key32(peer_pub_b64)?;

    let secret = StaticSecret::from(*priv_bytes);
    let peer_pub = PublicKey::from(*peer_bytes);
    let shared = secret.diffie_hellman(&peer_pub);
    let shared_bytes = Zeroizing::new(*shared.as_bytes());

    let mut is_all_zero = true;
    for &b in shared_bytes.iter() {
        if b != 0 {
            is_all_zero = false;
            break;
        }
    }
    if is_all_zero {
        return Err("Некорректный открытый ключ собеседника.".to_string());
    }

    let hk = Hkdf::<Sha256>::new(Some(chat_id.as_bytes()), &*shared_bytes);
    let mut aes_key = Zeroizing::new([0u8; 32]);
    hk.expand(b"azi-player-e2ee-chat-v1", &mut *aes_key)
        .map_err(|_| "Ошибка деривации ключа сессии.".to_string())?;
    Ok(aes_key)
}

pub fn encrypt_chat_payload(
    our_priv_b64: &str,
    peer_pub_b64: &str,
    chat_id: &str,
    plaintext: &[u8],
) -> EncryptedEnvelope {
    if chat_id.trim().is_empty() {
        return EncryptedEnvelope {
            ok: false,
            ciphertext_b64: String::new(),
            nonce_b64: String::new(),
            error: Some("Идентификатор чата пуст.".to_string()),
        };
    }

    let aes_key = match derive_chat_aes_key(our_priv_b64, peer_pub_b64, chat_id) {
        Ok(k) => k,
        Err(err) => {
            return EncryptedEnvelope {
                ok: false,
                ciphertext_b64: String::new(),
                nonce_b64: String::new(),
                error: Some(err),
            }
        }
    };

    let cipher = match Aes256Gcm::new_from_slice(&*aes_key) {
        Ok(c) => c,
        Err(_) => {
            return EncryptedEnvelope {
                ok: false,
                ciphertext_b64: String::new(),
                nonce_b64: String::new(),
                error: Some("Ошибка инициализации AES-256-GCM.".to_string()),
            }
        }
    };

    let mut nonce_bytes = [0u8; 12];
    if getrandom::getrandom(&mut nonce_bytes).is_err() {
        return EncryptedEnvelope {
            ok: false,
            ciphertext_b64: String::new(),
            nonce_b64: String::new(),
            error: Some("Не удалось сгенерировать nonce.".to_string()),
        };
    }
    let nonce = Nonce::from_slice(&nonce_bytes);
    let payload = Payload {
        msg: plaintext,
        aad: chat_id.as_bytes(),
    };

    match cipher.encrypt(nonce, payload) {
        Ok(ciphertext) => EncryptedEnvelope {
            ok: true,
            ciphertext_b64: B64.encode(&ciphertext),
            nonce_b64: B64.encode(nonce_bytes),
            error: None,
        },
        Err(_) => EncryptedEnvelope {
            ok: false,
            ciphertext_b64: String::new(),
            nonce_b64: String::new(),
            error: Some("Сбой шифрования сообщения.".to_string()),
        },
    }
}

pub fn decrypt_chat_payload(
    our_priv_b64: &str,
    peer_pub_b64: &str,
    chat_id: &str,
    ciphertext_b64: &str,
    nonce_b64: &str,
) -> Result<Vec<u8>, String> {
    let aes_key = derive_chat_aes_key(our_priv_b64, peer_pub_b64, chat_id)?;
    let cipher = Aes256Gcm::new_from_slice(&*aes_key)
        .map_err(|_| "Ошибка инициализации AES-256-GCM.".to_string())?;
    let nonce_raw = B64
        .decode(nonce_b64.trim())
        .map_err(|_| "Некорректный nonce.".to_string())?;
    if nonce_raw.len() != 12 {
        return Err("Некорректная длина nonce.".to_string());
    }
    let ciphertext = B64
        .decode(ciphertext_b64.trim())
        .map_err(|_| "Некорректный шифротекст.".to_string())?;

    let nonce = Nonce::from_slice(&nonce_raw);
    let payload = Payload {
        msg: &ciphertext,
        aad: chat_id.as_bytes(),
    };
    cipher
        .decrypt(nonce, payload)
        .map_err(|_| "Не удалось расшифровать сообщение (несовпадение ключей или повреждение данных).".to_string())
}

pub fn compute_safety_fingerprint(pub_a_b64: &str, pub_b_b64: &str) -> Result<String, String> {
    let a = decode_key32(pub_a_b64)?;
    let b = decode_key32(pub_b_b64)?;
    let (first, second) = if &*a <= &*b { (&*a, &*b) } else { (&*b, &*a) };

    let mut hasher = Sha256::new();
    hasher.update(b"AZI-E2EE-FP-V1");
    hasher.update(first);
    hasher.update(second);
    let digest = hasher.finalize();

    let mut blocks = Vec::with_capacity(4);
    for chunk in digest[..16].chunks(4) {
        let val = u32::from_be_bytes([chunk[0], chunk[1], chunk[2], chunk[3]]) % 100_000;
        blocks.push(format!("{val:05}"));
    }
    Ok(blocks.join(" "))
}
