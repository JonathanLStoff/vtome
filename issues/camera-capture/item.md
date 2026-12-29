---
created: 2026-12-28
updated: 2026-12-28
type: feature
status: open
priority: normal
blocked_by: ['@test-arm64-and-x86']
---

# Capture live camera video

**TLDR:** Show a camera as a video source.

## Scope

- [ ] Media Foundation, AVFoundation, V4L2 or PipeWire, and Camera2
- [ ] List cameras and their sizes, start, stop and handle removal
- [ ] Frames in the same type that the renderer draws

## Facts

- Needs a camera on each platform to check.
- SYRUP needs this in `camera-capture`.

## Design questions

❓ **Q1** - **Permission**: Should vtome report a refused camera permission as its own error?

➡️ Yes. The app can then tell the user what to change.

## Decided

- 2026-12-28, Q1: yes, the recommended answer, chosen by the agent under the owner's standing approval.
