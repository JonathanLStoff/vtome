---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: open
priority: high
---

# Bad MP4 sample tables or a zero timescale panic in release builds and kill the engine thread for every output

# Bad MP4 sample tables or a zero timescale panic in release builds and kill the engine thread for every output

## Description

Found by a code read on 2026-12-28 (full scan of OrbitX and its owned crates); not reproduced. Paths starting with OrbitX are in the app; others are in this repository.

`src/demux/mp4.rs:80-140` (open), `:250-291` (`read`). No validation between `read_header` and use. In mp4 0.14.0:

| Input | Panic site | Reached from |
| --- | --- | --- |
| `mdhd` timescale 0 | `track.rs:209`, divide by zero | `mp4.rs:90`, `:121` |
| `mvhd` timescale 0 | `reader.rs:145`, divide by zero | `mp4.rs:140` |
| `stts` covers fewer samples than `stsz` | `track.rs:553`, `unwrap` | `mp4.rs:263` |
| `stsc` samples_per_chunk 0 | `track.rs:456`, divide by zero | `mp4.rs:263` |
| fragmented file, fewer samples than fragments | `track.rs:522-523` | `mp4.rs:263` |

`track.rs:549` also allocates the declared sample size (up to 4 GiB) before checking it against the file. A short `stts` can come from a damaged file, not only a crafted one.

Impact: opening runs on OrbitX's cue thread, which catches panics (`src-tauri/src/playback.rs:1560`). Later packets are read on the engine thread (`src/playback.rs:124` via `compositor.rs:344`), which has no `catch_unwind` (`src/tauri_host.rs:385-398`). That thread dies without `controls.close()`, so every output stops until OrbitX's watchdog rebuilds the engine; all playing video is lost.

Smallest fix, after `read_header`: refuse `mdhd.timescale == 0`, any `samples_per_chunk == 0`, and fragmented files; store `last_sample = min(sample_count, sum of stts counts)` per cursor and have `read` return `Ok(None)` past it; refuse a sample larger than the file; stop calling `reader.duration()`.

Related small items: `src/demux/mp4.rs:178-187` rebuilds `avcC` with a fixed 4-byte NAL length and only the first SPS and PPS (build `AvcConfig` from the public `avc1.avcc` fields); `src/bitstream.rs:222` `length.to_be_bytes()[8 - n..]` assumes 64-bit `usize` (armv7 ships; use `length as u64`). Note for `mp4-keyframe-list`: its claim that the chosen frame stays correct is wrong; `keyframe_before` takes the last entry in insertion order, so after a replay a seek can land on sample 1 and decode everything from there (use `max` by sample number and dedupe; worth normal priority).

## Design questions

❓ **Q1** - **`stts` shorter than `stsz`**: play up to the last timed sample, instead of refusing the file?
➡️ Yes: a slightly damaged file still plays.
