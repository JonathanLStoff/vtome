---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: open
priority: low
---

# set_opacity during fade_out cancels the stop and leaves a picture nobody owns

# set_opacity during fade_out cancels the stop and leaves a picture nobody owns

## Description

Found by a code read on 2026-12-28 (full scan of OrbitX and its owned crates); not reproduced. Paths starting with OrbitX are in the app; others are in this repository.

`src/engine.rs:1454-1466` (`Command::Opacity`), `:1467-1482` (`FadeOut`): both write the same `fades` entry, so an `Opacity` arriving after a `FadeOut` replaces `then_stop: true` with `false`. The clip fades back up and is never removed.

Reach: OrbitX `playback::set_opacity` (`src-tauri/src/playback.rs:2047-2059`) filters on `!action.finished`, not `adjustable()`; it is called by mute, unmute and solo (`mix.rs:134`). The window runs from `Playing::stop` until the cue's thread calls `finish`: usually milliseconds, up to 2 s inside `wait_first_frame`.
Actual: a still, a looping video or a held last picture stays on the output with no cue left to stop it, until the engine is rebuilt.

Smallest fix: here, in `Command::Opacity`, skip the insert if `self.fades.get(&id).is_some_and(|fade| fade.then_stop)`. In OrbitX, use `action.adjustable()` in `set_opacity`. The same shape exists in atome (`level-change-during`).

## Design questions

❓ **Q1** - **A level change never rescues a clip that is fading out to stop**?
➡️ Yes: a stop is final.
