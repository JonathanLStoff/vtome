---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: testing
priority: high
---

# On Windows a hardware encoder or decoder that stops responding blocks forever and Cancel cannot stop it

# On Windows a hardware encoder or decoder that stops responding blocks forever and Cancel cannot stop it

## Description

Found by a code read on 2026-12-28 (full scan of OrbitX and its owned crates); not reproduced. Paths starting with OrbitX are in the app; others are in this repository.

`src/media_foundation.rs:225-230` (feed), `:267-280` (drain), `:300-328` (`next_event`).

Both waits use blocking `GetEvent(0)` with no timeout. Every event other than NeedInput, HaveOutput and DrainComplete falls into `_ => {}`; `event.GetStatus()` is never read, so an `MEError` event is thrown away and the loop waits for an event that never comes.

Trigger: import or Compress on a PC with a hardware H.264 encoder (`Hardware::Prefer` tries hardware first), then a GPU driver reset or an encoder failure mid-stream. `src/transcode.rs:386` checks `cancel` only between packets, so Cancel does nothing.

What the user loses: the import hangs until the app is killed. In OrbitX Compress the call runs inside `write_entry`, which holds the global write lock (OrbitX `compress-media-stalls`), so every later save blocks too.

Smallest fix: one helper that polls `GetEvent(MF_EVENT_FLAG_NO_WAIT)` with a 1-2 ms sleep and fails after about 10 s without an event, and returns an error if `event.GetStatus()` is a failure or the type is `MEError`; use it in `next_event(true)` and `drain`. `src/media_codec.rs:601-603`, `:610-612`, `:716-718`, `:864-866` have the same unbounded shape (`while !try_queue`) and need the same limit.

## Design questions

None: a missing timeout and a discarded error.

## Comments

### 2026-12-29T02:52:36Z · @claude

2026-12-28: src/media_foundation.rs: one Transform::event helper polls GetEvent(MF_EVENT_FLAG_NO_WAIT) (yield for the first millisecond, then 1 ms sleeps), fails after 10 s without an event, and returns an error for a failed GetStatus or an MEError event; feed and drain both use it. src/media_codec.rs: the four 'while !try_queue' loops fail after 10 s without an input buffer. Checked: cargo check on Windows. Not checked: no hardware encoder was run, so the cost of polling on encode speed is not measured; media_codec.rs is Android only and was not compiled. Cancel still waits for the timeout (up to 10 s) because transcode checks it between packets.
