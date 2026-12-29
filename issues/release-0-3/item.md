---
created: 2026-12-28
updated: 2026-12-28
type: task
status: done
priority: normal
closed: 2026-12-28
---

# Release 0.3.16: ship the unreleased video fixes

## Description

The working tree holds finished, uncommitted fixes in the CHANGELOG 'Done' section, pinned by crates.io at 0.3.15. Not deployed in OrbitX until vtome is committed, released (make release v=0.3.16), published, and OrbitX's src-tauri/Cargo.toml is raised to 0.3.16.

Unreleased 'Done' items:
- Crop/Zoom/tile that shrinks a picture below its area no longer shows the cut-away part (shader clip to the box).
- Android: a video the device codec refuses falls back to Google's software codec; a codec that stops working reports it instead of hanging the import.
- A looping video can start part-way through its loop (Clip::first_from); Controls::resume_at(id, position).
- decode::set_playback_hardware to disable hardware decoders for playback.
- Phone videos come out upright (MP4/MOV rotation matrix -> TrackInfo::rotation, Frame::rotated).

No OrbitX tickets are known to be gated specifically on these, but confirm against the OrbitX tracker before release.

## Design questions

❓ **Q1** - **Deploy mechanism**: Same choice as atome's release ticket — (a) make release v=0.3.16 + cargo publish, then raise OrbitX Cargo.toml to 0.3.16; (b) local [patch]/path for dev now (breaks CI); (c) owner runs cargo publish. ➡️ (a). "yes" = publish 0.3.16 and pin OrbitX to it. Owner must confirm before any publish/commit.

## Comments

### 2026-12-28T14:14:49Z · @claude

Published: committed to rel-0.3.16 (incl new tests/section.rs), make release v=0.3.16, pushed origin/rel-0.3.16 -> publish workflow uploaded vtome 0.3.16 (confirmed max_version=0.3.16). OrbitX Cargo.toml raised to 0.3.16 and builds.

## Resolution

### 2026-12-28T14:14:49Z · @issuectl

vtome 0.3.16 published to crates.io and deployed in OrbitX (cargo check --lib green).
