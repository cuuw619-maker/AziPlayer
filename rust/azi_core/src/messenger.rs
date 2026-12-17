use std::collections::HashMap;

use serde::{Deserialize, Serialize};

use crate::crypto::{compute_safety_fingerprint, decrypt_chat_payload, encrypt_chat_payload};

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RawEncryptedMessageInput {
    pub message_id: String,
    pub sender_uid: String,
    pub kind: String, // "text" | "voice" | "video"
    pub ciphertext_b64: String,
    pub nonce_b64: String,
    pub sender_pub_key_b64: String,
    pub media_duration_ms: i64,
    pub created_at_ms: i64,
    #[serde(default)]
    pub reactions: HashMap<String, String>,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DecryptedMessageOutput {
    pub message_id: String,
    pub sender_uid: String,
    pub is_mine: bool,
    pub kind: String,
    pub text: String,
    pub media_b64: String,
    pub media_mime_type: String,
    pub media_duration_ms: i64,
    pub created_at_ms: i64,
    pub decrypt_error: Option<String>,
    pub reactions: HashMap<String, String>,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct InnerWirePayload {
    pub kind: String,
    #[serde(default)]
    pub text: String,
    #[serde(default)]
    pub media_b64: String,
    #[serde(default)]
    pub media_mime_type: String,
    #[serde(default)]
    pub media_duration_ms: i64,
}

pub fn canonical_chat_id(uid_a: &str, uid_b: &str) -> String {
    let a = uid_a.trim();
    let b = uid_b.trim();
    if a <= b {
        format!("{a}_{b}")
    } else {
        format!("{b}_{a}")
    }
}

pub fn sanitize_reaction_id(raw: &str) -> Option<String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() || trimmed.len() > 64 {
        return None;
    }
    Some(trimmed.to_string())
}

pub fn seal_chat_message(
    our_priv_b64: &str,
    peer_pub_b64: &str,
    chat_id: &str,
    kind: &str,
    text: &str,
    media_b64: &str,
    media_mime_type: &str,
    media_duration_ms: i64,
) -> String {
    let safe_kind = match kind.trim() {
        "voice" => "voice",
        "video" => "video",
        _ => "text",
    };
    let safe_text = if text.len() > 4096 {
        text.chars().take(2048).collect::<String>()
    } else {
        text.to_string()
    };
    let inner = InnerWirePayload {
        kind: safe_kind.to_string(),
        text: safe_text,
        media_b64: media_b64.to_string(),
        media_mime_type: media_mime_type.to_string(),
        media_duration_ms: media_duration_ms.max(0),
    };
    let serialized = match serde_json::to_vec(&inner) {
        Ok(v) => v,
        Err(_) => {
            return r#"{"ok":false,"ciphertextB64":"","nonceB64":"","error":"Ошибка сериализации."}"#
                .to_string();
        }
    };
    let env = encrypt_chat_payload(our_priv_b64, peer_pub_b64, chat_id, &serialized);
    serde_json::to_string(&env).unwrap_or_else(|_| {
        r#"{"ok":false,"ciphertextB64":"","nonceB64":"","error":"Ошибка JSON."}"#.to_string()
    })
}

pub fn open_chat_messages_batch(
    my_uid: &str,
    our_priv_b64: &str,
    peer_pub_b64: &str,
    chat_id: &str,
    messages: Vec<RawEncryptedMessageInput>,
) -> Vec<DecryptedMessageOutput> {
    let mut out = Vec::with_capacity(messages.len());
    for msg in messages {
        let is_mine = msg.sender_uid == my_uid;
        let peer_key_for_dh = if peer_pub_b64.trim().is_empty() {
            msg.sender_pub_key_b64.as_str()
        } else {
            peer_pub_b64
        };

        let decrypted = decrypt_chat_payload(
            our_priv_b64,
            peer_key_for_dh,
            chat_id,
            &msg.ciphertext_b64,
            &msg.nonce_b64,
        );

        let reactions: HashMap<String, String> = msg
            .reactions
            .into_iter()
            .filter_map(|(uid, emoji)| sanitize_reaction_id(&emoji).map(|clean| (uid, clean)))
            .collect();

        match decrypted {
            Ok(bytes) => {
                if let Ok(inner) = serde_json::from_slice::<InnerWirePayload>(&bytes) {
                    out.push(DecryptedMessageOutput {
                        message_id: msg.message_id,
                        sender_uid: msg.sender_uid,
                        is_mine,
                        kind: inner.kind,
                        text: inner.text,
                        media_b64: inner.media_b64,
                        media_mime_type: inner.media_mime_type,
                        media_duration_ms: inner.media_duration_ms.max(msg.media_duration_ms),
                        created_at_ms: msg.created_at_ms,
                        decrypt_error: None,
                        reactions,
                    });
                } else {
                    let utf8 = String::from_utf8_lossy(&bytes).to_string();
                    out.push(DecryptedMessageOutput {
                        message_id: msg.message_id,
                        sender_uid: msg.sender_uid,
                        is_mine,
                        kind: msg.kind,
                        text: utf8,
                        media_b64: String::new(),
                        media_mime_type: String::new(),
                        media_duration_ms: msg.media_duration_ms,
                        created_at_ms: msg.created_at_ms,
                        decrypt_error: None,
                        reactions,
                    });
                }
            }
            Err(err) => {
                out.push(DecryptedMessageOutput {
                    message_id: msg.message_id,
                    sender_uid: msg.sender_uid,
                    is_mine,
                    kind: msg.kind,
                    text: String::new(),
                    media_b64: String::new(),
                    media_mime_type: String::new(),
                    media_duration_ms: msg.media_duration_ms,
                    created_at_ms: msg.created_at_ms,
                    decrypt_error: Some(err),
                    reactions,
                });
            }
        }
    }

    out.sort_by(|a, b| {
        a.created_at_ms
            .cmp(&b.created_at_ms)
            .then_with(|| a.message_id.cmp(&b.message_id))
    });
    out
}

pub fn build_session_security_summary(our_pub_b64: &str, peer_pub_b64: &str) -> String {
    compute_safety_fingerprint(our_pub_b64, peer_pub_b64).unwrap_or_default()
}
