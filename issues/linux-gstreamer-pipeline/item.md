---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: open
priority: high
---

# On Linux the GStreamer pipeline has no backpressure and a drain that times out counts as success

# On Linux the GStreamer pipeline has no backpressure and a drain that times out counts as success

## Description

Found by a code read on 2026-12-28 (full scan of OrbitX and its owned crates); not reproduced. Paths starting with OrbitX are in the app; others are in this repository.

- `src/gstreamer.rs:681-683`, `:871-872`: `appsrc` and `appsink` have no limits.
- `:771-785`, `:1056-1062`: push, then pull with a zero timeout.
- `:787-800`, `:1065-1078`: a fixed 30 s deadline, then `Ok` with whatever arrived.
- `src/media_codec.rs:614-619`, `:868-873`: the same "deadline passed, return Ok" at 10 s (input is throttled there, so much less exposed).

Transcode (import or Compress media): `src/transcode.rs:385-397` decodes and scales faster than software `x264enc` encodes. Raw NV12 frames (about 3 MB each at 1080p) queue in `appsrc`. Either memory runs out, or at EOF more than 30 s of encoding is still queued: the loop exits, `take_output(0)` finds no error and the muxer closes a valid but truncated MP4.

Playback and thumbnails: `VideoSource::advance` (`src/video_source.rs:308-352`) can push a short clip whole while the decoder warms up; `flush()` then decodes the entire clip inside one `advance()` call, blocking up to 30 s.

What the user loses: in OrbitX Compress media, a truncated file passes the `smaller()` check (`src-tauri/src/project/compress.rs:383`), `commit` records it and `drop_replaced` (`:464-477`) deletes the original entry. The end of the video is gone from the project with no error. Also reached from import (`project/actions.rs:350`) and thumbnails (`project/thumbnail.rs:119-125`). OrbitX ships Linux builds.

Smallest fix: after each push, loop `take_output(10 ms)` while `appsrc`'s `current-level-bytes` is above about one packet (decoder) or about 4 frames (encoder). In `finish` and `flush`, restart the deadline whenever a sample arrives; if it expires before EOS return `Err`. Same `Err` change in MediaCodec.

Confirm on a real Linux machine with a clip of several minutes and software x264. How long a video must be depends on CPU speed.

## Design questions

❓ **Q1** - **A drain that times out fails the file**, instead of keeping the partial with a warning?
➡️ Yes: Compress then keeps the original.
