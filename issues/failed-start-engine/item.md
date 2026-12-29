---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: testing
priority: high
---

# A failed start or an engine panic leaves always-on-top windows open and video cannot start again

# A failed start or an engine panic leaves always-on-top windows open and video cannot start again

## Description

Found by a code read on 2026-12-28 (full scan of OrbitX and its owned crates); not reproduced. Paths starting with OrbitX are in the app; others are in this repository.

- `src/tauri_host.rs:542-573`: `open_on_main_thread` returns early with `?`.
- `:373-380`: `Core::new` failing. `:385-398`: a panic skips the `destroy` calls and `controls.close()`.
- `:417-433`: `close` drains the window list without destroying anything. `:464-468`: the ten-second timeout.
- OrbitX `src-tauri/src/engines.rs:513-520`: the cleanup that never matches.

Each window is shown (`:634`) before the surface, adapter and device exist. Dropping a `tauri::Window` does not close it (Tauri's manager holds another copy). The only `destroy()` is on the normal exit path of the engine thread.

Triggers: no usable adapter or device (remote session, VM, broken driver); the second monitor's window or surface failing; any panic on the engine thread; the main thread busy for more than 10 s (the queued job still opens the windows later and nobody owns them).

Why recovery fails: OrbitX cleans up with `app.webview_windows()`, which never finds these windows (no webview). The next `start` builds a window with the same label `vtome-<monitor>` and Tauri returns `WindowLabelAlreadyExists`. The watchdog and "reset video engine" both go through this path.

What the user loses: a dead topmost window covers the monitor and swallows clicks (`click_through(false)`, `cover_menu_bar(true)`, `engines.rs:206-207`), and all video output is gone until the app restarts.

Smallest fix here: push each window into `opened` as soon as it is built; in `close()` take the list, join the engine thread, then `window.destroy()` every entry; in `open`, if `reply.send(...)` fails because the caller timed out, destroy that job's windows; release windows inside `start` on error.
OrbitX side: change `engines.rs:513` to `app.windows()` (the `unstable` feature is already on).

## Design questions

None: windows the crate opens are windows it must close.

## Comments

### 2026-12-29T02:52:36Z · @claude

2026-12-28: src/tauri_host.rs. Each window goes into the opened list as soon as it is built; a window that fails after build (position, size, menu bar, click hook, show) is destroyed; open_on_main_thread destroys every opened window if a later window, a surface or the GPU fails; start() destroys them if Core::new or the thread spawn fails; close() now joins the engine thread and then destroys every window in the list (covers an engine panic); a main-thread job whose caller already timed out destroys its own windows. OrbitX side: src-tauri/src/engines.rs close_video_engine now walks app.windows() instead of app.webview_windows(). Checked: cargo check on Windows with the OrbitX feature set, and cargo check of OrbitX. Not checked: not run in the app; the macOS branch (see_through inside the new closure) was not compiled. Known gap left: if the main-thread job replies in the instant between the 10 s timeout and the receiver being dropped, its windows stay in the list until the next close().
