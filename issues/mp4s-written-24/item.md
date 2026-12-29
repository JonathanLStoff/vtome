---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: testing
priority: high
---

# MP4s written at 24, 29.97, 30, 59.94 or 60 fps state a length 1-4% too short, and read frame rates are rounded down

# MP4s written at 24, 29.97, 30, 59.94 or 60 fps state a length 1-4% too short, and read frame rates are rounded down

## Description

Found by a code read on 2026-12-28 (full scan of OrbitX and its owned crates); not reproduced. Paths starting with OrbitX are in the app; others are in this repository.

1. **Movie length too short, so untrimmed looping videos wrap early.** `src/mux/mp4.rs:14`, `:69-74` (`MOVIE_TIMESCALE = 1000`), `src/demux/mp4.rs:140`. The writer adds `dur * movie_timescale / track_timescale` per sample and truncates each time (mp4 0.14.0 `track.rs:753-754`); the sum becomes the `tkhd` and `mvhd` duration.

| Rate | ms per frame, real / stored | Shortfall |
| --- | --- | --- |
| 60 | 16.67 / 16 | 4% (2.4 s per minute) |
| 30 | 33.33 / 33 | 1% |
| 24 | 41.67 / 41 | 1.6% |
| 25 | 40 / 40 | none |

The demuxer reports `mvhd` as `info.duration`. For a loop with no out point vtome uses it as the out point (`src/engine.rs:679-683`), and OrbitX sends none when the cue is untrimmed (`src-tauri/src/playback.rs:2110-2115`). A 60 s, 60 fps loop turns at about 57.6 s: the end is never shown. The sound's loop length was not traced.
Fix: in `mux/mp4.rs` use the track timescale in `Mp4Config` instead of `MOVIE_TIMESCALE`; in `demux/mp4.rs:140` use the longest track duration (`mdhd` is exact), which also repairs videos already stored in shows.

2. **Frame rates are rounded down: 29.97 becomes 29, 23.976 becomes 23, 59.94 becomes 59.** `src/demux/mp4.rs:118-121`, `:226-246`: mp4 `track.rs:166-173` uses integer division, so `rational_from`'s 1000/1001 branch never matches. Imports are encoded and labeled at 29 fps; OrbitX `run_seconds` (`playback.rs:1640`) divides exact `frames` by 29, so a 60 s clip reports about 62 s. Picture timestamps are not affected. Fix at line 121: `f64::from(track.sample_count()) * f64::from(track.timescale()) / track.trak.mdia.mdhd.duration as f64`.

Low, same area: `src/demux/matroska.rs:52` `1_000_000_000 / scale` truncates (a scale above 1e9 gives 0).

## Design questions

None: both replace a truncated value with the exact one.

## Comments

### 2026-12-29T02:52:36Z · @claude

2026-12-28: src/mux/mp4.rs writes the movie header on the track timescale (MOVIE_TIMESCALE removed), so tkhd and mvhd are exact. src/demux/mp4.rs: info.duration is the longer of mvhd and the longest track (mdhd), which repairs files already written; the frame rate is samples x timescale / mdhd duration, so 29.97, 23.976 and 59.94 are no longer floored. src/demux/matroska.rs: timestamps are ticks x timestamp scale in nanoseconds instead of dividing by a truncated ticks-per-second. Checked: cargo check on Windows. Not checked: no file written or read back; the sound loop length in OrbitX was not traced.
