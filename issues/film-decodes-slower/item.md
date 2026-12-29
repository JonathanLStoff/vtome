---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: open
priority: normal
---

# A film that decodes slower than real time freezes for good and stalls every other clip

# A film that decodes slower than real time freezes for good and stalls every other clip

## Description

Found by a code read on 2026-12-28 (full scan of OrbitX and its owned crates); not reproduced. Paths starting with OrbitX are in the app; others are in this repository.

`src/playback.rs:123-187` (`tick`), `src/video_source.rs:308-309` (fills to `QUEUE = 30`).

Decoding runs on the engine thread and `advance` refills all 30 pictures before `tick` chooses one. Each picture dropped as late costs one more decode in the next tick, so the backlog grows; once 30 decodes take longer than 30 frame times, all are late, all are dropped, and `Tick::Show` never happens again.

Trigger: 4K or high-bitrate video on software decode, or two monitors (one decoder per monitor).
Actual: the picture freezes while sound plays on. Other clips, fades and Stop update only once per refill. If a refill takes over 1 s, `Controls::pause` times out and returns `false` (`src/engine.rs:1032-1035`), and OrbitX stops the cue instead of pausing it (`src-tauri/src/playback.rs:696-704`). The watchdog stays quiet because frames still advance within 5 s. The same full refill runs on a new clip's first tick, so each video GO briefly stalls what is on screen.

Smallest fix: in `tick` keep the last dropped frame and return `Tick::Show(last_dropped)` if the queue empties without a `Present`; give `advance` a time budget (about half a refresh) once at least one frame is queued. Not measured.

## Design questions

❓ **Q1** - **When a film cannot keep up, drop to a lower picture rate**, instead of skipping ahead to the next keyframe?
➡️ Yes: it is the small change.
