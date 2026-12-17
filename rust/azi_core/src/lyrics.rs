use serde::{Deserialize, Serialize};

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct LyricWord {
    pub text: String,
    pub start_ms: i64,
    pub end_ms: i64,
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

fn parse_timestamp_token(raw: &str) -> Option<i64> {
    let trimmed = raw.trim();
    let colon_idx = trimmed.find(':')?;
    let mins: i64 = trimmed[..colon_idx].trim().parse().ok()?;
    let rest = trimmed[colon_idx + 1..].trim();
    let (secs_part, frac_part) = if let Some(dot_idx) = rest.find('.') {
        (&rest[..dot_idx], Some(&rest[dot_idx + 1..]))
    } else if let Some(comma_idx) = rest.find(',') {
        (&rest[..comma_idx], Some(&rest[comma_idx + 1..]))
    } else {
        (rest, None)
    };
    let secs: i64 = secs_part.trim().parse().ok()?;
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
    Some(mins * 60_000 + secs * 1_000 + millis)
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
            // Metadata tags like [ar:...], [offset:500], etc.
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

fn parse_enhanced_word_tokens(body: &str, line_start_ms: i64, offset_ms: i64) -> Option<Vec<LyricWord>> {
    if !body.contains('<') || !body.contains('>') {
        return None;
    }

    let mut events: Vec<(i64, String)> = Vec::new();
    let mut i = 0usize;
    let bytes = body.as_bytes();
    let mut current_ts: Option<i64> = None;
    let mut current_text = String::new();
    let mut found_tag = false;

    while i < bytes.len() {
        if bytes[i] == b'<' {
            if let Some(rel_close) = body[i + 1..].find('>') {
                let tag_inner = &body[i + 1..i + 1 + rel_close];
                if let Some(ts) = parse_timestamp_token(tag_inner) {
                    found_tag = true;
                    let adj_ts = (ts + offset_ms).max(0);
                    if !current_text.trim().is_empty() {
                        events.push((current_ts.unwrap_or(line_start_ms), current_text.clone()));
                        current_text.clear();
                    }
                    current_ts = Some(adj_ts);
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
        events.push((current_ts.unwrap_or(line_start_ms), current_text));
    }
    if events.is_empty() {
        return None;
    }

    let mut words = Vec::new();
    for idx in 0..events.len() {
        let seg_start = events[idx].0;
        let next_start = events
            .get(idx + 1)
            .map(|e| e.0)
            .unwrap_or(seg_start + 900);
        let seg_words: Vec<&str> = events[idx].1.split_whitespace().collect();
        if seg_words.is_empty() {
            continue;
        }
        let seg_span = (next_start - seg_start).max(120);
        let step = (seg_span / seg_words.len() as i64).max(60);
        for (w_idx, w_str) in seg_words.iter().enumerate() {
            let ws = seg_start + (w_idx as i64) * step;
            let we = if w_idx + 1 == seg_words.len() {
                next_start.max(ws + 80)
            } else {
                (ws + step).max(ws + 60)
            };
            words.push(LyricWord {
                text: (*w_str).to_string(),
                start_ms: ws,
                end_ms: we,
            });
        }
    }

    if words.is_empty() {
        None
    } else {
        Some(words)
    }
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
        });
        cursor = end;
    }
    words
}

pub fn parse_synclrc_lyrics(
    raw_lrc: &str,
    fallback_plain: &str,
    track_duration_ms: i64,
) -> ParsedLyrics {
    let mut offset_ms = 0i64;
    let mut has_karaoke_words = false;
    let mut raw_entries: Vec<(i64, String, Option<Vec<LyricWord>>)> = Vec::new();

    for line in raw_lrc.lines() {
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
                let clean_text = words
                    .iter()
                    .map(|w| w.text.as_str())
                    .collect::<Vec<&str>>()
                    .join(" ");
                let start = words.first().map(|w| w.start_ms).unwrap_or(line_start);
                raw_entries.push((start, clean_text, Some(words)));
            } else {
                raw_entries.push((line_start, trimmed_body.to_string(), None));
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
            let end_ms = next_start.max(start_ms + 300);
            let text = raw_entries[i].1.clone();
            let words = match raw_entries[i].2.take() {
                Some(mut w) => {
                    if let Some(last) = w.last_mut() {
                        last.end_ms = last.end_ms.max(last.start_ms + 150).min(end_ms.max(last.start_ms + 150));
                    }
                    w
                }
                None => interpolate_line_words(&text, start_ms, end_ms),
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

    // Fallback plain text lines (strip any [tag] if raw_lrc contained plain text)
    let source = if !fallback_plain.trim().is_empty() {
        fallback_plain
    } else {
        raw_lrc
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
        let start_ms = idx as i64 * slice_ms;
        let end_ms = start_ms + slice_ms;
        lines.push(LyricLine {
            start_ms,
            end_ms,
            text: txt.to_string(),
            words: interpolate_line_words(txt, start_ms, end_ms),
        });
    }
    ParsedLyrics {
        mode: "plain".to_string(),
        lines,
    }
}
