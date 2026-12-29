---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: open
priority: high
---

# An output wider or taller than 8192 px crashes the app, and again at every start

# An output wider or taller than 8192 px crashes the app, and again at every start

## Description

Found by a code read on 2026-12-28 (full scan of OrbitX and its owned crates); not reproduced. Paths starting with OrbitX are in the app; others are in this repository.

- `src/render.rs:111-114`: the device is requested with default limits.
- `src/render.rs:964-989`: `formats[0]` and `alpha_modes[0]` are indexed unguarded.
- `src/engine.rs:1202-1233`: `Screen::new` calls `surface.configure` and cannot return an error.
- `src/tauri_host.rs:566-571`: called on the main thread.

Sequence:
1. OrbitX `src/settings/sections/Screens.tsx:438-444` accepts a width or height from 1 to 100,000.
2. `save_settings` writes it to disk (OrbitX `src-tauri/src/cmd/settings.rs:108`), then rebuilds the video engine. `engine::plan` rejects only zero or non-u32 sizes.
3. `configure` checks the size against the requested limit; `Limits::default()` is 8192 even on GPUs that support 16384. It returns `ConfigureSurfaceError::TooLarge`, a Validation error.
4. No `on_uncaptured_error` is set, so wgpu's default handler panics. The closure runs inside Tauri's `run_on_main_thread`; tao resumes the unwind and the app exits.
5. The setting is already saved and the engine starts at launch, so the next start panics too, until settings are edited by hand.

Other triggers: a typo such as 19200; a display wall presented as one display (3 x 3840). Second trigger in the same function (medium confidence, needs a multi-GPU machine): the adapter is chosen for `surfaces.first()` only; an incompatible second surface returns empty capabilities and `formats[0]` panics.

Smallest fix:
- `Gpu::from_instance`: `required_limits: wgpu::Limits::default().using_resolution(adapter.limits())`.
- `Screen::new` returns `Result`; `Error::Render` when a side exceeds `gpu.max_texture_size()` or `formats` / `alpha_modes` is empty. Update both callers (`tauri_host.rs:570`, `standalone.rs:328`).
- `device.on_uncaptured_error` logs instead of panicking (a failed reconfigure at `engine.rs:1560` then takes the existing `Err` path).

Land with the ticket "A failed start or an engine panic leaves always-on-top windows open", or the new `Err` leaves windows behind. OrbitX `monitor-output-size` recommends clamping to 16384; without the limits change, 8193 to 16384 still crashes.

## Design questions

❓ **Q1** - **Oversize output**: skip only that output and list it in `skipped` with the reason, instead of clamping it to the GPU limit?
➡️ Yes: the other monitors still open and the user sees why.
