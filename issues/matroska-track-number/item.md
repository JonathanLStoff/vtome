---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: testing
priority: normal
---

# Matroska track number and dimensions truncated to u32

## Description

Severity: normal (wrong track attribution). Found 2026-12-28 by audit (vtome scout), code-read, confidence medium.

demux/matroska.rs:63 (track_number().get() as u32), :93-94 (pixel_width/pixel_height as u32), :202 (scratch.track as u32). Matroska track numbers and dimensions are u64 in the spec. A WebM/MKV whose track number is 0x1_0000_0001 alongside a track 1 wraps onto track 1, so Packet.track_id for the odd track is misattributed to track 1 (the serious one). A PixelWidth of 2^32+1920 wraps silently to 1920.

Repro: a crafted MKV with a track number that collides under u32 truncation.

Suggested fix: keep track numbers as u64 (or reject/validate numbers that don't fit u32), and widen or validate pixel dimensions.

## Design questions
None: track identity must not collide via silent truncation; validate or widen, no product choice.

## Comments

### 2026-12-29T02:52:36Z · @claude

2026-12-28: src/demux/matroska.rs: a track number or a picture size that does not fit u32 is a Demux error at open instead of being truncated; a block whose track number does not fit u32 is skipped (it cannot belong to a declared track). Checked: cargo check on Windows. Not checked: no crafted file was read.
