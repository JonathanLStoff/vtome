---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: open
priority: high
---

# A looping video section that yields no picture spins the engine thread forever and the app locks up

# A looping video section that yields no picture spins the engine thread forever and the app locks up

## Description

Found by a code read on 2026-12-28 (full scan of OrbitX and its owned crates); not reproduced. Paths starting with OrbitX are in the app; others are in this repository.

`src/video_source.rs:285-300` (`end_pass`), looped from `:308-352` (`advance`); drop rules at `:473-494` (`take`) and `:432`. The published 0.3.16 that OrbitX's lockfile resolves has the same condition, so a fix needs a release and a lockfile bump.

`end_pass` wraps whenever `wraps` is set and the pass length is non-zero; it never checks that the pass queued a picture. If none was queued, `advance` seeks back, decodes, discards everything, reaches the end and wraps again: `frame_queue.len() < QUEUE` stays true and `advance` never returns. `take` keeps only pictures in `[start - half frame, end - half frame)`, so a section shorter than one frame can hold none.

Triggers for a looping video cue:
- A trim shorter than a frame (at 25 fps, start 10.000 and end 10.005). OrbitX `check_trim` (`src-tauri/src/plugins.rs:2014-2025`) only requires `end > start`.
- A start inside the last half frame, or after the pictures end but before the container duration (a sound track longer than the picture; `add_with` uses the longest track as the end, `src/engine.rs:680`).
- A load point (OrbitX turns it into `cut.start` for looping videos, `src-tauri/src/playback.rs:1512-1520`).
- A file whose packets all decode to `Ok(None)`.

Actual:
1. Every output on every monitor freezes; `Stop` and `Close` are never read.
2. After 5 s the OrbitX watchdog rebuilds. `close_video_engine` (OrbitX `src-tauri/src/engines.rs:505-512`) takes the `state.video_engine` lock and calls `video.close()`, which joins the spinning thread (`src/tauri_host.rs:424-426`) and never returns.
3. `outputs()` (OrbitX `playback.rs:1387`, used by every GO) and `stop()` (`:862`) need that lock, so GO and Stop block for sound cues too, until the app is killed.

Expected: the clip ends with an error and everything else keeps playing.
Smallest fix: add `empty_passes: u8` to `VideoSource`; set it to 0 where `take` and `serve_from_cache` push a frame and in `set_section`; in `end_pass` increment it, and at 2 set `eof_reached = true` and return instead of wrapping (two, because a `first_from` near the end can make only the first pass empty). `Playback::tick` (`src/playback.rs:138-144`) then returns its existing "no pictures" error.

To reproduce: a looping video cue trimmed to 10.000-10.005 s at 25 fps; expect to have to kill the app. Related OrbitX ticket: `start-typed-past`.

## Design questions

❓ **Q1** - **A sub-frame loop fails with the error**, instead of showing its one picture?
➡️ Yes: smallest fix now; a 0.1 s minimum in `check_trim` belongs with `start-typed-past`.
