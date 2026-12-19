use serde::{Deserialize, Serialize};
use serde_json::Value;

fn default_true() -> bool {
    true
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct LyricWord {
    pub text: String,
    pub start_ms: i64,
    pub end_ms: i64,
    #[serde(default = "default_true")]
    pub space_before: bool,
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct LyricLine {
    pub start_ms: i64,
    pub end_ms: i64,
    pub text: String,
    pub words: Vec<LyricWord>,
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct ParsedLyrics {
    pub mode: String, // "karaoke" | "synced" | "plain"
    pub lines: Vec<LyricLine>,
}

fn strip_bom_and_normalize(input: &str) -> String {
    let trimmed = input.strip_prefix('\u{feff}').unwrap_or(input);
    trimmed.replace("\r\n", "\n").replace('\r', "\n")
}

/// Parses `mm:ss`, `mm:ss.xx`, `mm:ss,xxx`, `hh:mm:ss.xxx`, or `hh:mm:ss,xxx`.
fn parse_timestamp_token(raw: &str) -> Option<i64> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return None;
    }
    let parts: Vec<&str> = trimmed.split(':').collect();
    let (hours, mins, sec_raw) = match parts.len() {
        2 => (0i64, parts[0].trim().parse::<i64>().ok()?, parts[1].trim()),
        3 => (
            parts[0].trim().parse::<i64>().ok()?,
            parts[1].trim().parse::<i64>().ok()?,
            parts[2].trim(),
        ),
        _ => return None,
    };
    if hours < 0 || mins < 0 {
        return None;
    }
    let (secs_part, frac_part) = if let Some(dot_idx) = sec_raw.find('.') {
        (&sec_raw[..dot_idx], Some(&sec_raw[dot_idx + 1..]))
    } else if let Some(comma_idx) = sec_raw.find(',') {
        (&sec_raw[..comma_idx], Some(&sec_raw[comma_idx + 1..]))
    } else {
        (sec_raw, None)
    };
    let secs: i64 = secs_part.trim().parse().ok()?;
    if secs < 0 {
        return None;
    }
    let millis: i64 = match frac_part {
        None => 0,
        Some(f) if f.is_empty() => 0,
        Some(f) => {
            let digits: String = f.chars().take_while(|c| c.is_ascii_digit()).collect();
            match digits.len() {
                0 => 0,
                1 => digits.parse::<i64>().unwrap_or(0) * 100,
                2 => digits.parse::<i64>().unwrap_or(0) * 10,
                _ => digits[..3].parse::<i64>().unwrap_or(0),
            }
        }
    };
    Some(hours * 3_600_000 + mins * 60_000 + secs * 1_000 + millis)
}

fn strip_markup_tags(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    let mut in_tag = false;
    for ch in input.chars() {
        if ch == '<' {
            in_tag = true;
            continue;
        }
        if ch == '>' && in_tag {
            in_tag = false;
            continue;
        }
        if !in_tag {
            out.push(ch);
        }
    }
    out.split_whitespace().collect::<Vec<_>>().join(" ")
}

fn extract_leading_line_timestamps(line: &str) -> (Vec<i64>, &str, Option<i64>) {
    let mut rest = line.trim();
    let mut times = Vec::new();
    let mut offset_ms: Option<i64> = None;

    while rest.starts_with('[') {
        if let Some(close_idx) = rest.find(']') {
            let inside = &rest[1..close_idx];
            if let Some(ts) = parse_timestamp_token(inside) {
                times.push(ts);
                rest = rest[close_idx + 1..].trim_start();
                continue;
            }
            if let Some(colon_idx) = inside.find(':') {
                let tag = inside[..colon_idx].trim().to_ascii_lowercase();
                let val = inside[colon_idx + 1..].trim();
                if tag == "offset" {
                    if let Ok(parsed) = val.parse::<i64>() {
                        offset_ms = Some(parsed);
                    }
                }
                rest = rest[close_idx + 1..].trim_start();
                continue;
            }
        }
        break;
    }
    (times, rest, offset_ms)
}

/// Parses inline word/syllable timestamps (`<mm:ss.xx>`, `{mm:ss.xx}`, or inline `[mm:ss.xx]`),
/// preserving `space_before` so intra-word syllables render seamlessly together.
fn parse_enhanced_word_tokens(
    body: &str,
    line_start_ms: i64,
    offset_ms: i64,
) -> Option<Vec<LyricWord>> {
    let has_angle = body.contains('<') && body.contains('>');
    let has_curly = body.contains('{') && body.contains('}');
    let has_bracket = body.contains('[') && body.contains(']');
    if !has_angle && !has_curly && !has_bracket {
        return None;
    }

    let mut events: Vec<(i64, String, bool)> = Vec::new();
    let mut i = 0usize;
    let bytes = body.as_bytes();
    let mut current_ts: Option<i64> = None;
    let mut current_text = String::new();
    let mut leading_space_for_seg = true;
    let mut found_tag = false;

    while i < bytes.len() {
        let open = bytes[i];
        let close_char = match open {
            b'<' => Some('>'),
            b'{' => Some('}'),
            b'[' => Some(']'),
            _ => None,
        };
        if let Some(cc) = close_char {
            if let Some(rel_close) = body[i + 1..].find(cc) {
                let tag_inner = &body[i + 1..i + 1 + rel_close];
                if let Some(ts) = parse_timestamp_token(tag_inner) {
                    found_tag = true;
                    let adj_ts = (ts + offset_ms).max(0);
                    let had_trailing_ws = current_text
                        .chars()
                        .last()
                        .map(|c| c.is_whitespace())
                        .unwrap_or(false);
                    if !current_text.trim().is_empty() {
                        events.push((
                            current_ts.unwrap_or(line_start_ms),
                            current_text.clone(),
                            leading_space_for_seg,
                        ));
                        current_text.clear();
                        leading_space_for_seg = had_trailing_ws;
                    } else if !events.is_empty() {
                        leading_space_for_seg = leading_space_for_seg || had_trailing_ws;
                        current_text.clear();
                    } else {
                        leading_space_for_seg = true;
                        current_text.clear();
                    }
                    current_ts = Some(adj_ts);
                    i = i + 1 + rel_close + 1;
                    continue;
                } else if open == b'<' {
                    // Non-timestamp HTML/VTT cue tag like <i>, </v>, <c.color> — skip cleanly.
                    i = i + 1 + rel_close + 1;
                    continue;
                }
            }
        }
        if let Some(ch) = body[i..].chars().next() {
            current_text.push(ch);
            i += ch.len_utf8();
        } else {
            break;
        }
    }

    if !found_tag {
        return None;
    }
    if !current_text.trim().is_empty() {
        events.push((
            current_ts.unwrap_or(line_start_ms),
            current_text,
            leading_space_for_seg,
        ));
    }
    if events.is_empty() {
        return None;
    }

    let mut words = Vec::new();
    for idx in 0..events.len() {
        let seg_start = events[idx].0;
        let next_start = events.get(idx + 1).map(|e| e.0).unwrap_or(seg_start + 900);
        let seg_starts_with_ws = events[idx]
            .1
            .chars()
            .next()
            .map(|c| c.is_whitespace())
            .unwrap_or(false);
        let seg_space_before = if words.is_empty() {
            false
        } else {
            events[idx].2 || seg_starts_with_ws
        };
        let seg_words: Vec<&str> = events[idx].1.split_whitespace().collect();
        if seg_words.is_empty() {
            continue;
        }
        let seg_span = (next_start - seg_start).max(110);
        let step = (seg_span / seg_words.len() as i64).max(55);
        for (w_idx, w_str) in seg_words.iter().enumerate() {
            let ws = seg_start + (w_idx as i64) * step;
            let we = if w_idx + 1 == seg_words.len() {
                next_start.max(ws + 75)
            } else {
                (ws + step).max(ws + 55)
            };
            words.push(LyricWord {
                text: (*w_str).to_string(),
                start_ms: ws,
                end_ms: we,
                space_before: if w_idx == 0 { seg_space_before } else { true },
            });
        }
    }

    if words.is_empty() {
        None
    } else {
        Some(words)
    }
}

fn join_words_text(words: &[LyricWord]) -> String {
    let mut out = String::new();
    for (idx, w) in words.iter().enumerate() {
        if idx > 0 && w.space_before {
            out.push(' ');
        }
        out.push_str(&w.text);
    }
    out
}

fn interpolate_line_words(text: &str, start_ms: i64, end_ms: i64) -> Vec<LyricWord> {
    let tokens: Vec<&str> = text.split_whitespace().collect();
    if tokens.is_empty() {
        return Vec::new();
    }
    let total_chars: usize = tokens.iter().map(|w| w.chars().count().max(1)).sum();
    let total_span = (end_ms - start_ms).max(tokens.len() as i64 * 120);
    let mut cursor = start_ms;
    let mut words = Vec::with_capacity(tokens.len());
    for (idx, token) in tokens.iter().enumerate() {
        let weight = token.chars().count().max(1) as i64;
        let slice = if idx + 1 == tokens.len() {
            (start_ms + total_span - cursor).max(80)
        } else {
            ((total_span * weight) / total_chars.max(1) as i64).max(80)
        };
        let end = cursor + slice;
        words.push(LyricWord {
            text: (*token).to_string(),
            start_ms: cursor,
            end_ms: end,
            space_before: idx > 0,
        });
        cursor = end;
    }
    words
}

fn try_parse_json_lyrics(raw: &str, track_duration_ms: i64) -> Option<ParsedLyrics> {
    let trimmed = raw.trim();
    if !trimmed.starts_with('{') && !trimmed.starts_with('[') {
        return None;
    }
    let val: Value = serde_json::from_str(trimmed).ok()?;
    let arr = if let Some(a) = val.as_array() {
        a
    } else if let Some(obj) = val.as_object() {
        obj.get("lines")
            .or_else(|| obj.get("lyrics"))
            .or_else(|| obj.get("items"))
            .and_then(Value::as_array)?
    } else {
        return None;
    };

    let mut has_karaoke = false;
    let mut lines = Vec::new();
    for entry in arr {
        let obj = entry.as_object()?;
        let start_ms = obj
            .get("startMs")
            .or_else(|| obj.get("start_ms"))
            .or_else(|| obj.get("timeMs"))
            .or_else(|| obj.get("start"))
            .and_then(Value::as_i64)
            .or_else(|| {
                obj.get("startTime")
                    .or_else(|| obj.get("startSec"))
                    .and_then(Value::as_f64)
                    .map(|s| (s * 1000.0).round() as i64)
            })?;
        let end_ms_opt = obj
            .get("endMs")
            .or_else(|| obj.get("end_ms"))
            .or_else(|| obj.get("end"))
            .and_then(Value::as_i64)
            .or_else(|| {
                obj.get("endTime")
                    .or_else(|| obj.get("endSec"))
                    .and_then(Value::as_f64)
                    .map(|s| (s * 1000.0).round() as i64)
            });
        let raw_text = obj
            .get("text")
            .or_else(|| obj.get("words_text"))
            .and_then(Value::as_str)
            .unwrap_or("")
            .trim()
            .to_string();

        let mut words = Vec::new();
        if let Some(w_arr) = obj.get("words").or_else(|| obj.get("syllables")).and_then(Value::as_array) {
            for (idx, wv) in w_arr.iter().enumerate() {
                if let Some(wo) = wv.as_object() {
                    let wt = wo
                        .get("text")
                        .or_else(|| wo.get("word"))
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .trim();
                    if wt.is_empty() {
                        continue;
                    }
                    let ws = wo
                        .get("startMs")
                        .or_else(|| wo.get("start_ms"))
                        .and_then(Value::as_i64)
                        .unwrap_or(start_ms);
                    let we = wo
                        .get("endMs")
                        .or_else(|| wo.get("end_ms"))
                        .and_then(Value::as_i64)
                        .unwrap_or(ws + 260);
                    let sb = wo
                        .get("spaceBefore")
                        .or_else(|| wo.get("space_before"))
                        .and_then(Value::as_bool)
                        .unwrap_or(idx > 0);
                    words.push(LyricWord {
                        text: wt.to_string(),
                        start_ms: ws.max(0),
                        end_ms: we.max(ws.max(0) + 50),
                        space_before: sb,
                    });
                }
            }
            if !words.is_empty() {
                has_karaoke = true;
            }
        }

        let text = if raw_text.is_empty() && !words.is_empty() {
            join_words_text(&words)
        } else {
            raw_text
        };
        if text.is_empty() {
            continue;
        }
        let end_ms = end_ms_opt
            .or_else(|| words.last().map(|w| w.end_ms))
            .unwrap_or(start_ms + 3_200)
            .max(start_ms + 250);
        if words.is_empty() {
            words = interpolate_line_words(&text, start_ms.max(0), end_ms);
        }
        lines.push(LyricLine {
            start_ms: start_ms.max(0),
            end_ms: end_ms.min(track_duration_ms.max(end_ms)),
            text,
            words,
        });
    }

    if lines.is_empty() {
        return None;
    }
    lines.sort_by_key(|l| l.start_ms);
    Some(ParsedLyrics {
        mode: if has_karaoke {
            "karaoke".to_string()
        } else {
            "synced".to_string()
        },
        lines,
    })
}

/// Parses SRT and WebVTT cue blocks (preserving explicit cue end times so long pauses trigger 3 dots).
fn try_parse_srt_or_vtt(raw: &str) -> Option<ParsedLyrics> {
    if !raw.contains("-->") {
        return None;
    }
    let mut has_karaoke = false;
    let mut lines_out = Vec::new();
    let lines: Vec<&str> = raw.lines().collect();
    let mut i = 0usize;

    while i < lines.len() {
        let cur = lines[i].trim();
        if let Some(arrow_idx) = cur.find("-->") {
            let left = cur[..arrow_idx].trim();
            let right = cur[arrow_idx + 3..]
                .split_whitespace()
                .next()
                .unwrap_or("")
                .trim();
            if let (Some(start_ms), Some(end_ms)) =
                (parse_timestamp_token(left), parse_timestamp_token(right))
            {
                let safe_start = start_ms.max(0);
                let safe_end = end_ms.max(safe_start + 250);
                i += 1;
                let mut body_parts = Vec::new();
                while i < lines.len() && !lines[i].trim().is_empty() {
                    body_parts.push(lines[i].trim());
                    i += 1;
                }
                let raw_body = body_parts.join(" ");
                if !raw_body.is_empty() {
                    if let Some(mut words) = parse_enhanced_word_tokens(&raw_body, safe_start, 0) {
                        has_karaoke = true;
                        if let Some(last) = words.last_mut() {
                            last.end_ms = last.end_ms.max(last.start_ms + 120).min(safe_end);
                        }
                        let text = join_words_text(&words);
                        if !text.trim().is_empty() {
                            lines_out.push(LyricLine {
                                start_ms: safe_start,
                                end_ms: safe_end,
                                text,
                                words,
                            });
                        }
                    } else {
                        let cleaned = strip_markup_tags(&raw_body);
                        if !cleaned.is_empty() {
                            let words = interpolate_line_words(&cleaned, safe_start, safe_end);
                            lines_out.push(LyricLine {
                                start_ms: safe_start,
                                end_ms: safe_end,
                                text: cleaned,
                                words,
                            });
                        }
                    }
                }
                continue;
            }
        }
        i += 1;
    }

    if lines_out.is_empty() {
        return None;
    }
    lines_out.sort_by_key(|l| l.start_ms);
    Some(ParsedLyrics {
        mode: if has_karaoke {
            "karaoke".to_string()
        } else {
            "synced".to_string()
        },
        lines: lines_out,
    })
}

pub fn parse_synclrc_lyrics(
    raw_lrc: &str,
    fallback_plain: &str,
    track_duration_ms: i64,
) -> ParsedLyrics {
    let normalized_raw = strip_bom_and_normalize(raw_lrc);
    let normalized_plain = strip_bom_and_normalize(fallback_plain);

    // 1. JSON word/line-level lyrics format
    if let Some(json_parsed) = try_parse_json_lyrics(&normalized_raw, track_duration_ms) {
        return json_parsed;
    }

    // 2. SRT / WebVTT cue format
    if let Some(cue_parsed) = try_parse_srt_or_vtt(&normalized_raw) {
        return cue_parsed;
    }

    // 3. Enhanced LRC / Syllable LRC / Standard LRC
    let mut offset_ms = 0i64;
    let mut has_karaoke_words = false;
    let mut raw_entries: Vec<(i64, String, Option<Vec<LyricWord>>)> = Vec::new();

    for line in normalized_raw.lines() {
        let (times, body, found_offset) = extract_leading_line_timestamps(line);
        if let Some(off) = found_offset {
            offset_ms = off;
        }
        if times.is_empty() {
            continue;
        }
        let trimmed_body = body.trim();
        if trimmed_body.is_empty() {
            continue;
        }
        for raw_ts in times {
            let line_start = (raw_ts + offset_ms).max(0);
            let enhanced = parse_enhanced_word_tokens(trimmed_body, line_start, offset_ms);
            if let Some(words) = enhanced {
                has_karaoke_words = true;
                let clean_text = join_words_text(&words);
                let start = words.first().map(|w| w.start_ms).unwrap_or(line_start);
                raw_entries.push((start, clean_text, Some(words)));
            } else {
                let clean_text = strip_markup_tags(trimmed_body);
                if !clean_text.is_empty() {
                    raw_entries.push((line_start, clean_text, None));
                }
            }
        }
    }

    if !raw_entries.is_empty() {
        raw_entries.sort_by_key(|e| e.0);
        let fallback_end = track_duration_ms.max(
            raw_entries.last().map(|e| e.0 + 4_000).unwrap_or(4_000),
        );
        let mut lines = Vec::with_capacity(raw_entries.len());
        for i in 0..raw_entries.len() {
            let start_ms = raw_entries[i].0;
            let next_start = raw_entries
                .get(i + 1)
                .map(|n| n.0)
                .unwrap_or(fallback_end);
            let gap_end = next_start.max(start_ms + 300);
            let text = raw_entries[i].1.clone();
            let (words, end_ms) = match raw_entries[i].2.take() {
                Some(mut w) => {
                    let computed_end = if let Some(last) = w.last_mut() {
                        last.end_ms = last
                            .end_ms
                            .max(last.start_ms + 140)
                            .min(gap_end.max(last.start_ms + 140));
                        last.end_ms
                    } else {
                        gap_end
                    };
                    // Keep natural vocal end so long instrumental gaps can display 3 animated dots.
                    (w, computed_end.max(start_ms + 250))
                }
                None => {
                    // Cap synthetic line duration on huge instrumental gaps so 3 dots appear.
                    let estimated_dur = (text.chars().count() as i64 * 115).clamp(1_600, 6_500);
                    let line_end = gap_end.min(start_ms + estimated_dur).max(start_ms + 300);
                    (interpolate_line_words(&text, start_ms, line_end), line_end)
                }
            };
            lines.push(LyricLine {
                start_ms,
                end_ms,
                text,
                words,
            });
        }
        return ParsedLyrics {
            mode: if has_karaoke_words {
                "karaoke".to_string()
            } else {
                "synced".to_string()
            },
            lines,
        };
    }

    // 4. Fallback plain text lines (strip metadata headers)
    let source = if !normalized_plain.trim().is_empty() {
        normalized_plain.as_str()
    } else {
        normalized_raw.as_str()
    };
    let plain_lines: Vec<&str> = source
        .lines()
        .map(|l| l.trim())
        .filter(|l| !l.is_empty() && !l.starts_with('['))
        .collect();
    if plain_lines.is_empty() {
        return ParsedLyrics {
            mode: "plain".to_string(),
            lines: Vec::new(),
        };
    }

    let safe_dur = track_duration_ms.max(plain_lines.len() as i64 * 3_000);
    let slice_ms = (safe_dur / plain_lines.len() as i64).max(1_500);
    let mut lines = Vec::with_capacity(plain_lines.len());
    for (idx, txt) in plain_lines.into_iter().enumerate() {
        let cleaned = strip_markup_tags(txt);
        if cleaned.is_empty() {
            continue;
        }
        let start_ms = idx as i64 * slice_ms;
        let end_ms = start_ms + slice_ms;
        let words = interpolate_line_words(&cleaned, start_ms, end_ms);
        lines.push(LyricLine {
            start_ms,
            end_ms,
            text: cleaned,
            words,
        });
    }
    ParsedLyrics {
        mode: "plain".to_string(),
        lines,
    }
}
