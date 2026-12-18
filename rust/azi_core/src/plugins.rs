use std::collections::HashMap;
use std::sync::{Mutex, OnceLock};

use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::lyrics::{LyricLine, ParsedLyrics};

const MAX_PLUGINS: usize = 64;
const MAX_PLUGIN_JSON_BYTES: usize = 32 * 1024;
const MAX_NAME_LEN: usize = 80;
const MAX_DESC_LEN: usize = 360;
const MAX_ID_LEN: usize = 64;

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct PluginManifest {
    pub id: String,
    pub name: String,
    pub version: String,
    pub author: String,
    /// Allowed categories: "shader" | "audio" | "lyrics" | "filter"
    pub category: String,
    pub enabled: bool,
    pub description: String,
    /// Safe declarative JSON configuration (NO executable code / NO DCL).
    pub config_json: String,
    #[serde(default)]
    pub built_in: bool,
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct ShaderOverrides {
    pub glow_intensity: f64,
    pub speed_multiplier: f64,
    pub warmth_shift: f64,
    pub vignette_strength: f64,
    pub saturation_boost: f64,
}

impl Default for ShaderOverrides {
    fn default() -> Self {
        Self {
            glow_intensity: 0.72,
            speed_multiplier: 1.0,
            warmth_shift: 0.0,
            vignette_strength: 0.52,
            saturation_boost: 1.05,
        }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct AudioEqOverrides {
    pub bass_gain_db: f64,
    pub mid_gain_db: f64,
    pub treble_gain_db: f64,
    pub preamp_db: f64,
}

impl Default for AudioEqOverrides {
    fn default() -> Self {
        Self {
            bass_gain_db: 0.0,
            mid_gain_db: 0.0,
            treble_gain_db: 0.0,
            preamp_db: 0.0,
        }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct FilterRuleResult {
    pub min_duration_sec: i64,
    pub max_duration_sec: i64,
    pub exclude_keywords: Vec<String>,
    pub sort_order: Option<String>,
}

impl Default for FilterRuleResult {
    fn default() -> Self {
        Self {
            min_duration_sec: 0,
            max_duration_sec: 0,
            exclude_keywords: Vec::new(),
            sort_order: None,
        }
    }
}

struct PluginRegistry {
    safe_mode: bool,
    plugins: HashMap<String, PluginManifest>,
    order: Vec<String>,
}

impl PluginRegistry {
    fn with_defaults() -> Self {
        let mut reg = Self {
            safe_mode: false,
            plugins: HashMap::new(),
            order: Vec::new(),
        };
        for p in default_plugins() {
            let id = p.id.clone();
            reg.plugins.insert(id.clone(), p);
            reg.order.push(id);
        }
        reg
    }

    fn list(&self) -> Vec<PluginManifest> {
        self.order
            .iter()
            .filter_map(|id| self.plugins.get(id).cloned())
            .collect()
    }
}

static REGISTRY: OnceLock<Mutex<PluginRegistry>> = OnceLock::new();

fn registry() -> &'static Mutex<PluginRegistry> {
    REGISTRY.get_or_init(|| Mutex::new(PluginRegistry::with_defaults()))
}

pub fn default_plugins() -> Vec<PluginManifest> {
    vec![
        PluginManifest {
            id: "studio_glow_warm".to_string(),
            name: "Тёплый студийный свет".to_string(),
            version: "1.0.0".to_string(),
            author: "Azi Studio".to_string(),
            category: "shader".to_string(),
            enabled: true,
            description: "Мягко усиливает янтарное свечение обложки и сглаживает скорость движения GLSL-облаков.".to_string(),
            config_json: r#"{"glowIntensity":0.82,"speedMultiplier":0.88,"warmthShift":0.16,"vignetteStrength":0.56,"saturationBoost":1.10}"#.to_string(),
            built_in: true,
        },
        PluginManifest {
            id: "karaoke_offset_clean".to_string(),
            name: "SyncLRC: чистый текст".to_string(),
            version: "1.0.0".to_string(),
            author: "Azi Studio".to_string(),
            category: "lyrics".to_string(),
            enabled: true,
            description: "Убирает служебные метки [Verse], (Official), [Припев] и позволяет задать сдвиг тайминга караоке.".to_string(),
            config_json: r#"{"timingOffsetMs":0,"stripBrackets":true,"stripParensTags":true,"uppercaseActive":false,"fadeInactiveAlpha":0.34}"#.to_string(),
            built_in: true,
        },
        PluginManifest {
            id: "bass_focus_eq".to_string(),
            name: "Студийный бас-контур".to_string(),
            version: "1.0.0".to_string(),
            author: "Azi Studio".to_string(),
            category: "audio".to_string(),
            enabled: false,
            description: "Мягкий подъём низких частот (+2.5 дБ) и лёгкая разборчивость вокала для наушников.".to_string(),
            config_json: r#"{"bassGainDb":2.5,"midGainDb":0.6,"trebleGainDb":1.0,"preampDb":-0.5}"#.to_string(),
            built_in: true,
        },
        PluginManifest {
            id: "short_tracks_filter".to_string(),
            name: "Без коротких джинглов".to_string(),
            version: "1.0.0".to_string(),
            author: "Azi Studio".to_string(),
            category: "filter".to_string(),
            enabled: false,
            description: "Скрывает аудиофайлы короче 35 секунд (уведомления, голосовые и обрывки) из списка песен.".to_string(),
            config_json: r#"{"minDurationSec":35,"maxDurationSec":0,"excludeKeywords":["ringtone","voice note","alarm"]}"#.to_string(),
            built_in: true,
        },
    ]
}

fn is_valid_id(id: &str) -> bool {
    !id.is_empty()
        && id.len() <= MAX_ID_LEN
        && id
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-')
}

fn is_valid_category(cat: &str) -> bool {
    matches!(cat, "shader" | "audio" | "lyrics" | "filter")
}

/// Validates a declarative plugin JSON strictly without executing arbitrary code.
pub fn validate_plugin_json(raw_json: &str) -> Result<PluginManifest, String> {
    if raw_json.trim().is_empty() {
        return Err("JSON плагина пуст.".to_string());
    }
    if raw_json.len() > MAX_PLUGIN_JSON_BYTES {
        return Err("Размер плагина превышает безопасный лимит 32 КБ.".to_string());
    }
    // Reject obvious attempts to smuggle executable code or remote script references.
    let lower = raw_json.to_ascii_lowercase();
    for forbidden in [".dex", ".jar", ".so", "eval(", "runtime.exec", "dexclassloader"] {
        if lower.contains(forbidden) {
            return Err(format!(
                "Запрещённый фрагмент '{forbidden}': плагины поддерживают только декларативный JSON."
            ));
        }
    }

    let mut manifest: PluginManifest = serde_json::from_str(raw_json)
        .map_err(|e| format!("Некорректный JSON-манифест плагина: {e}"))?;

    manifest.id = manifest.id.trim().to_ascii_lowercase();
    manifest.name = manifest.name.trim().to_string();
    manifest.version = manifest.version.trim().to_string();
    manifest.author = manifest.author.trim().to_string();
    manifest.category = manifest.category.trim().to_ascii_lowercase();
    manifest.description = manifest.description.trim().to_string();

    if !is_valid_id(&manifest.id) {
        return Err("Поле id: используйте только a-z, 0-9, '_' или '-' (1..64 символа).".to_string());
    }
    if manifest.name.is_empty() || manifest.name.chars().count() > MAX_NAME_LEN {
        return Err("Поле name должно быть длиной от 1 до 80 символов.".to_string());
    }
    if !is_valid_category(&manifest.category) {
        return Err("Поле category: допустимы только shader, audio, lyrics, filter.".to_string());
    }
    if manifest.version.is_empty() {
        manifest.version = "1.0.0".to_string();
    }
    if manifest.author.is_empty() {
        manifest.author = "Пользователь".to_string();
    }
    if manifest.description.chars().count() > MAX_DESC_LEN {
        manifest.description = manifest.description.chars().take(MAX_DESC_LEN).collect();
    }
    if manifest.config_json.trim().is_empty() {
        manifest.config_json = "{}".to_string();
    }

    let cfg_val: Value = serde_json::from_str(&manifest.config_json)
        .map_err(|e| format!("Поле configJson содержит невалидный JSON: {e}"))?;
    if !cfg_val.is_object() {
        return Err("Поле configJson должно быть JSON-объектом {...}.".to_string());
    }

    // Clamp numeric values to safe ranges by category.
    if manifest.category == "shader" {
        if let Some(obj) = cfg_val.as_object() {
            if let Some(g) = obj.get("glowIntensity").and_then(Value::as_f64) {
                if !(0.0..=2.0).contains(&g) {
                    return Err("glowIntensity должен быть в диапазоне 0.0..2.0.".to_string());
                }
            }
            if let Some(s) = obj.get("speedMultiplier").and_then(Value::as_f64) {
                if !(0.0..=3.0).contains(&s) {
                    return Err("speedMultiplier должен быть в диапазоне 0.0..3.0.".to_string());
                }
            }
        }
    } else if manifest.category == "lyrics" {
        if let Some(obj) = cfg_val.as_object() {
            if let Some(off) = obj.get("timingOffsetMs").and_then(Value::as_i64) {
                if !(-10_000..=10_000).contains(&off) {
                    return Err("timingOffsetMs должен быть в диапазоне -10000..10000 мс.".to_string());
                }
            }
        }
    }

    Ok(manifest)
}

pub fn list_plugins() -> Vec<PluginManifest> {
    if let Ok(guard) = registry().lock() {
        return guard.list();
    }
    default_plugins()
}

pub fn is_safe_mode() -> bool {
    registry().lock().map(|g| g.safe_mode).unwrap_or(false)
}

pub fn set_safe_mode(enabled: bool) {
    if let Ok(mut guard) = registry().lock() {
        guard.safe_mode = enabled;
        if enabled {
            for p in guard.plugins.values_mut() {
                p.enabled = false;
            }
        }
    }
}

pub fn disable_all_plugins() -> Vec<PluginManifest> {
    if let Ok(mut guard) = registry().lock() {
        guard.safe_mode = true;
        for p in guard.plugins.values_mut() {
            p.enabled = false;
        }
        return guard.list();
    }
    Vec::new()
}

pub fn upsert_plugin_json(raw_json: &str) -> Result<PluginManifest, String> {
    let mut validated = validate_plugin_json(raw_json)?;
    if let Ok(mut guard) = registry().lock() {
        let is_existing = guard.plugins.contains_key(&validated.id);
        if !is_existing && guard.plugins.len() >= MAX_PLUGINS {
            return Err(format!("Достигнут лимит плагинов ({MAX_PLUGINS})."));
        }
        if let Some(existing) = guard.plugins.get(&validated.id) {
            validated.built_in = existing.built_in;
        }
        if !is_existing {
            guard.order.push(validated.id.clone());
        }
        if validated.enabled {
            guard.safe_mode = false;
        }
        guard.plugins.insert(validated.id.clone(), validated.clone());
        return Ok(validated);
    }
    Err("Реестр плагинов временно недоступен.".to_string())
}

pub fn set_plugin_enabled(id: &str, enabled: bool) -> Result<Vec<PluginManifest>, String> {
    let clean_id = id.trim().to_ascii_lowercase();
    if let Ok(mut guard) = registry().lock() {
        let plugin = guard
            .plugins
            .get_mut(&clean_id)
            .ok_or_else(|| format!("Плагин '{clean_id}' не найден."))?;
        plugin.enabled = enabled;
        if enabled {
            guard.safe_mode = false;
        }
        return Ok(guard.list());
    }
    Err("Реестр плагинов временно недоступен.".to_string())
}

pub fn remove_plugin(id: &str) -> Result<Vec<PluginManifest>, String> {
    let clean_id = id.trim().to_ascii_lowercase();
    if let Ok(mut guard) = registry().lock() {
        if let Some(existing) = guard.plugins.get(&clean_id) {
            if existing.built_in {
                return Err("Встроенный шаблон можно отключить, но не удалить.".to_string());
            }
        }
        guard.plugins.remove(&clean_id);
        guard.order.retain(|item| item != &clean_id);
        return Ok(guard.list());
    }
    Err("Реестр плагинов временно недоступен.".to_string())
}

pub fn export_plugins_json() -> String {
    let items = list_plugins();
    serde_json::to_string_pretty(&items).unwrap_or_else(|_| "[]".to_string())
}

pub fn import_plugins_json(raw_json: &str) -> Result<Vec<PluginManifest>, String> {
    if raw_json.len() > MAX_PLUGIN_JSON_BYTES * 8 {
        return Err("Файл импорта превышает безопасный лимит 256 КБ.".to_string());
    }
    let val: Value = serde_json::from_str(raw_json)
        .map_err(|e| format!("Невалидный JSON импорта: {e}"))?;
    let arr: Vec<Value> = if let Some(a) = val.as_array() {
        a.clone()
    } else if val.is_object() {
        vec![val]
    } else {
        return Err("Ожидался объект плагина или JSON-массив плагинов.".to_string());
    };

    if arr.len() > MAX_PLUGINS {
        return Err(format!("Слишком много плагинов в файле импорта (макс. {MAX_PLUGINS})."));
    }

    let mut last_err: Option<String> = None;
    let mut imported = 0usize;
    for entry in arr {
        let s = serde_json::to_string(&entry).unwrap_or_default();
        match upsert_plugin_json(&s) {
            Ok(_) => imported += 1,
            Err(e) => last_err = Some(e),
        }
    }
    if imported == 0 {
        return Err(last_err.unwrap_or_else(|| "Не найдено ни одного валидного плагина.".to_string()));
    }
    Ok(list_plugins())
}

pub fn active_shader_overrides() -> ShaderOverrides {
    let mut out = ShaderOverrides::default();
    let Ok(guard) = registry().lock() else {
        return out;
    };
    if guard.safe_mode {
        return ShaderOverrides {
            glow_intensity: 0.45,
            speed_multiplier: 0.5,
            warmth_shift: 0.0,
            vignette_strength: 0.6,
            saturation_boost: 0.9,
        };
    }
    for id in &guard.order {
        if let Some(p) = guard.plugins.get(id) {
            if !p.enabled || p.category != "shader" {
                continue;
            }
            if let Ok(Value::Object(map)) = serde_json::from_str::<Value>(&p.config_json) {
                if let Some(v) = map.get("glowIntensity").and_then(Value::as_f64) {
                    out.glow_intensity = v.clamp(0.0, 2.0);
                }
                if let Some(v) = map.get("speedMultiplier").and_then(Value::as_f64) {
                    out.speed_multiplier = v.clamp(0.0, 3.0);
                }
                if let Some(v) = map.get("warmthShift").and_then(Value::as_f64) {
                    out.warmth_shift = v.clamp(-1.0, 1.0);
                }
                if let Some(v) = map.get("vignetteStrength").and_then(Value::as_f64) {
                    out.vignette_strength = v.clamp(0.0, 1.0);
                }
                if let Some(v) = map.get("saturationBoost").and_then(Value::as_f64) {
                    out.saturation_boost = v.clamp(0.0, 2.0);
                }
            }
        }
    }
    out
}

pub fn active_audio_eq_overrides() -> AudioEqOverrides {
    let mut out = AudioEqOverrides::default();
    let Ok(guard) = registry().lock() else {
        return out;
    };
    if guard.safe_mode {
        return out;
    }
    for id in &guard.order {
        if let Some(p) = guard.plugins.get(id) {
            if !p.enabled || p.category != "audio" {
                continue;
            }
            if let Ok(Value::Object(map)) = serde_json::from_str::<Value>(&p.config_json) {
                if let Some(v) = map.get("bassGainDb").and_then(Value::as_f64) {
                    out.bass_gain_db = v.clamp(-12.0, 12.0);
                }
                if let Some(v) = map.get("midGainDb").and_then(Value::as_f64) {
                    out.mid_gain_db = v.clamp(-12.0, 12.0);
                }
                if let Some(v) = map.get("trebleGainDb").and_then(Value::as_f64) {
                    out.treble_gain_db = v.clamp(-12.0, 12.0);
                }
                if let Some(v) = map.get("preampDb").and_then(Value::as_f64) {
                    out.preamp_db = v.clamp(-12.0, 12.0);
                }
            }
        }
    }
    out
}

pub fn active_filter_rules() -> FilterRuleResult {
    let mut out = FilterRuleResult::default();
    let Ok(guard) = registry().lock() else {
        return out;
    };
    if guard.safe_mode {
        return out;
    }
    for id in &guard.order {
        if let Some(p) = guard.plugins.get(id) {
            if !p.enabled || p.category != "filter" {
                continue;
            }
            if let Ok(Value::Object(map)) = serde_json::from_str::<Value>(&p.config_json) {
                if let Some(v) = map.get("minDurationSec").and_then(Value::as_i64) {
                    out.min_duration_sec = out.min_duration_sec.max(v.max(0));
                }
                if let Some(v) = map.get("maxDurationSec").and_then(Value::as_i64) {
                    if v > 0 {
                        out.max_duration_sec = v;
                    }
                }
                if let Some(arr) = map.get("excludeKeywords").and_then(Value::as_array) {
                    for item in arr.iter().take(24) {
                        if let Some(kw) = item.as_str() {
                            let clean = kw.trim().to_lowercase();
                            if !clean.is_empty() && !out.exclude_keywords.contains(&clean) {
                                out.exclude_keywords.push(clean);
                            }
                        }
                    }
                }
                if let Some(sort) = map.get("sortOrder").and_then(Value::as_str) {
                    if !sort.trim().is_empty() {
                        out.sort_order = Some(sort.trim().to_ascii_lowercase());
                    }
                }
            }
        }
    }
    out
}

fn strip_delimited_section(input: &str, open: char, close: char) -> String {
    let mut out = String::with_capacity(input.len());
    let mut depth = 0i32;
    for ch in input.chars() {
        if ch == open {
            depth += 1;
            continue;
        }
        if ch == close && depth > 0 {
            depth -= 1;
            continue;
        }
        if depth == 0 {
            out.push(ch);
        }
    }
    out.split_whitespace().collect::<Vec<_>>().join(" ")
}

/// Applies enabled SyncLRC lyrics plugins safely (timing shift + section tag cleanup).
pub fn apply_lyrics_plugins(mut parsed: ParsedLyrics, extra_offset_ms: i64) -> ParsedLyrics {
    let mut total_offset = extra_offset_ms;
    let mut strip_brackets = false;
    let mut strip_parens = false;

    if let Ok(guard) = registry().lock() {
        if !guard.safe_mode {
            for id in &guard.order {
                if let Some(p) = guard.plugins.get(id) {
                    if !p.enabled || p.category != "lyrics" {
                        continue;
                    }
                    if let Ok(Value::Object(map)) = serde_json::from_str::<Value>(&p.config_json) {
                        if let Some(v) = map.get("timingOffsetMs").and_then(Value::as_i64) {
                            total_offset = total_offset.saturating_add(v.clamp(-10_000, 10_000));
                        }
                        if map.get("stripBrackets").and_then(Value::as_bool).unwrap_or(false) {
                            strip_brackets = true;
                        }
                        if map.get("stripParensTags").and_then(Value::as_bool).unwrap_or(false) {
                            strip_parens = true;
                        }
                    }
                }
            }
        }
    }

    if total_offset == 0 && !strip_brackets && !strip_parens {
        return parsed;
    }

    let mut clean_lines: Vec<LyricLine> = Vec::with_capacity(parsed.lines.len());
    for mut line in parsed.lines {
        if strip_brackets && line.text.contains('[') {
            line.text = strip_delimited_section(&line.text, '[', ']');
        }
        if strip_parens && line.text.contains('(') {
            let lower = line.text.to_lowercase();
            if lower.contains("official")
                || lower.contains("lyrics")
                || lower.contains("adlib")
                || lower.contains("intro")
                || lower.contains("outro")
            {
                line.text = strip_delimited_section(&line.text, '(', ')');
            }
        }
        if line.text.trim().is_empty() {
            continue;
        }
        line.start_ms = (line.start_ms + total_offset).max(0);
        line.end_ms = (line.end_ms + total_offset).max(line.start_ms + 250);
        for w in &mut line.words {
            w.start_ms = (w.start_ms + total_offset).max(0);
            w.end_ms = (w.end_ms + total_offset).max(w.start_ms + 80);
        }
        clean_lines.push(line);
    }
    parsed.lines = clean_lines;
    parsed
}
