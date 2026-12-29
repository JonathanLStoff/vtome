---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: open
priority: normal
---

# Matroska and WebM seek lands mid-GOP instead of on a keyframe, and can land on nothing

# Matroska and WebM seek lands mid-GOP instead of on a keyframe, and can land on nothing

## Description

Found by a code read on 2026-12-28 (full scan of OrbitX and its owned crates); not reproduced. Paths starting with OrbitX are in the app; others are in this repository.

`src/demux/matroska.rs:217-225`. The comment says the crate lands on the cue at or before the target. It does not: after the cue lookup, `seek_narrow_phase` skips every block earlier than the target (matroska-demuxer `lib.rs:1793-1831`). This breaks the `Demuxer::seek` contract (`src/demux.rs:53-58`); `VideoSource::reposition` then resets the decoder and feeds it a P-frame.

Second case: a target before the first cluster's timestamp returns offset 0 (`lib.rs:1735`, `:1766-1767`); with a known-size Segment the next read is end of file. `VideoSource::origin()` always seeks to zero, so a file whose first cluster starts above 0 plays no pictures when trimmed or looped.

Trigger: an .mkv (OBS, for example) or .webm linked in place, with an in point, a trim or a loop.
Actual: missing or corrupt pictures until the next keyframe, or "decoded to no pictures".

Smallest fix in `MatroskaDemuxer::seek`: seek to `target - back` (1 s, then 4x each try, floor 0); read forward with `next_frame`, remembering the last video keyframe at or before the target; seek to that keyframe's timestamp; for targets before the first cluster, seek to the first frame's timestamp recorded at open.

Library only (OrbitX never calls `vtome::import()`): `src/import.rs:537-582` accepts `output == input`, losing the original; `:607-638` a panic kills the lane's only worker and `wait()` blocks forever.

## Design questions

❓ **Q1** - **Files using only BlockGroups (no keyframe flag)**: decode from the start, instead of detecting keyframes from the bitstream?
➡️ Yes for now: always correct, only slow.
