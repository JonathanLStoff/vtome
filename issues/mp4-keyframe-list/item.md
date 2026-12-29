---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: testing
priority: low
---

# MP4 keyframe list grows unbounded across backward seeks

## Description

Severity: low (memory + speed leak over a session). Found 2026-12-28 by audit (vtome scout), code-read, confidence medium.

demux/mp4.rs:300-310 (fill) pushes every sync sample it reads into cursor.keyframes with no check against scanned_to. seek (:390) resets next_sample to a landing point at or before scanned_to, so playing forward re-reads and re-appends the same (sample,pts) pairs on each pass. keyframe_before (:351-357) then scans a list that grows without bound, linearly, on every seek. The frame chosen stays correct (next_back picks the same sample), so this is a leak, not wrong output.

Repro: loop or seek-back-and-play-forward a video repeatedly in one session; keyframes vec and per-seek scan time grow.

Suggested fix: dedupe on insert, or skip pushing samples at/below scanned_to.

## Design questions
None: a cache that only grows is a leak; dedupe is the obvious fix, no product choice.

## Comments

### 2026-12-29T02:52:36Z · @claude

2026-12-28: src/demux/mp4.rs fill() records a sync sample only when its number is past scanned_to, so replaying after a seek back adds nothing. Checked: cargo check on Windows.
