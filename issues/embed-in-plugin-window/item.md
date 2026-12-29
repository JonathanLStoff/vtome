---
created: 2026-12-28
updated: 2026-12-28
type: feature
status: open
priority: normal
blocked_by: ['@test-arm64-and-x86']
---

# Draw video inside plugin windows

**TLDR:** Play video in a plugin editor inside a DAW.

## Scope

- [ ] The `embed` feature drawing in a window that a DAW owns
- [ ] Several plugin copies in one process
- [ ] Clean removal when the editor closes

## Facts

- The `embed` feature draws in windows vtome does not own, but nobody has tried it in a DAW.
- SYRUP needs this in `video-playback`.

## Design questions

❓ **Q1** - **Shared graphics device**: Should an application be able to give vtome its own `wgpu` device?

➡️ Yes. SYRUP and vtome then share pictures without copying them.

## Decided

- 2026-12-28, Q1: yes, the recommended answer, chosen by the agent under the owner's standing approval.
