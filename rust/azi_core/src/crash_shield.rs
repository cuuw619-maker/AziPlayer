use std::collections::VecDeque;
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::sync::{Mutex, OnceLock};
use std::time::{SystemTime, UNIX_EPOCH};

use serde::{Deserialize, Serialize};

const MAX_CRASH_ENTRIES: usize = 50;
const MAX_MESSAGE_LEN: usize = 2_000;
const MAX_STACK_LEN: usize = 8_000;

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct CrashEntry {
    pub id: u64,
    pub timestamp_ms: i64,
    pub source: String,
    pub message: String,
    pub stack_trace: String,
    pub fatal: bool,
}

#[derive(Default)]
struct CrashBuffer {
    next_id: u64,
    entries: VecDeque<CrashEntry>,
}

static CRASH_BUFFER: OnceLock<Mutex<CrashBuffer>> = OnceLock::new();

fn buffer() -> &'static Mutex<CrashBuffer> {
    CRASH_BUFFER.get_or_init(|| Mutex::new(CrashBuffer::default()))
}

fn now_ms() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as i64)
        .unwrap_or(0)
}

fn truncate_str(input: &str, max_chars: usize) -> String {
    let mut out = String::new();
    for (idx, ch) in input.chars().enumerate() {
        if idx >= max_chars {
            out.push('…');
            break;
        }
        out.push(ch);
    }
    out
}

pub fn record_crash(source: &str, message: &str, stack_trace: &str, fatal: bool) -> CrashEntry {
    let clean_source = truncate_str(source.trim(), 80);
    let clean_msg = truncate_str(message.trim(), MAX_MESSAGE_LEN);
    let clean_stack = truncate_str(stack_trace.trim(), MAX_STACK_LEN);

    let fallback = CrashEntry {
        id: 0,
        timestamp_ms: now_ms(),
        source: if clean_source.is_empty() {
            "rust".to_string()
        } else {
            clean_source.clone()
        },
        message: clean_msg.clone(),
        stack_trace: clean_stack.clone(),
        fatal,
    };

    if let Ok(mut guard) = buffer().lock() {
        guard.next_id = guard.next_id.saturating_add(1);
        let entry = CrashEntry {
            id: guard.next_id,
            ..fallback
        };
        if guard.entries.len() >= MAX_CRASH_ENTRIES {
            guard.entries.pop_front();
        }
        guard.entries.push_back(entry.clone());
        return entry;
    }
    fallback
}

pub fn get_crash_logs() -> Vec<CrashEntry> {
    if let Ok(guard) = buffer().lock() {
        return guard.entries.iter().rev().cloned().collect();
    }
    Vec::new()
}

pub fn clear_crash_logs() {
    if let Ok(mut guard) = buffer().lock() {
        guard.entries.clear();
    }
}

pub fn guard_panic<T, F>(source: &str, f: F) -> Result<T, String>
where
    F: FnOnce() -> T,
{
    match catch_unwind(AssertUnwindSafe(f)) {
        Ok(val) => Ok(val),
        Err(payload) => {
            let msg = if let Some(s) = payload.downcast_ref::<&str>() {
                (*s).to_string()
            } else if let Some(s) = payload.downcast_ref::<String>() {
                s.clone()
            } else {
                "Неизвестная паника Rust-ядра".to_string()
            };
            let entry = record_crash(source, &msg, "Captured by std::panic::catch_unwind", false);
            Err(format!("[{}] {}", entry.source, entry.message))
        }
    }
}

pub fn guard_panic_or<T, F>(source: &str, fallback: T, f: F) -> T
where
    F: FnOnce() -> T,
{
    guard_panic(source, f).unwrap_or(fallback)
}
