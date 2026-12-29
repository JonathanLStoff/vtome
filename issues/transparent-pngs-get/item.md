---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: testing
priority: low
---

# Transparent PNGs get a dark or colored edge when scaled

# Transparent PNGs get a dark or colored edge when scaled

## Description

Found by a code read on 2026-12-28 (full scan of OrbitX and its owned crates); not reproduced. Paths starting with OrbitX are in the app; others are in this repository.

`src/render/present.wgsl:90-93`, `:288`; `src/still.rs:91-106`; `src/render.rs:357-366`.

Stills are uploaded with straight alpha and sampled with a linear filter, then multiplied by alpha. At an edge between opaque white and transparent black the halfway sample is (0.5, 0.5, 0.5, 0.5) and the shader outputs color 0.25 where 0.5 is correct.

Trigger: any logo or cut-out PNG not drawn at exactly 1:1. It reaches the crate through OrbitX `decode_still_for_output` (`src-tauri/src/playback.rs:2262-2281`).

Smallest fix: premultiply RGBA in `upload_into` for RGBA/BGRA (OrbitX builds its own frame, so not in `still.rs`) and divide by the sampled alpha in `picture()` before the color controls, guarding alpha 0. Doing only one of the two breaks the grade or the key.

Not reachable from OrbitX, noted only: `Compositor::insert_still` always sets generation 1 (`compositor.rs:189`); `Matrix::Identity` (`color.rs:255-265`) is documented as G, B, R but passes planes through as R, G, B.

## Design questions

None: standard premultiplied-alpha sampling.

## Comments

### 2026-12-29T02:52:36Z · @claude

2026-12-28: src/render.rs upload_into premultiplies an RGBA/BGRA plane that has any alpha below 255 (opaque pictures are uploaded as before, after one scan of the alpha bytes); src/render/present.wgsl picture() divides the sampled color by the sampled alpha (0 guarded) before the color controls. Checked: cargo check, and one render test (opacity_reaches_the_alpha_channel) so wgpu compiled the edited shader. Not checked: no scaled PNG was looked at. Not touched: Compositor::insert_still generation and Matrix::Identity notes.
