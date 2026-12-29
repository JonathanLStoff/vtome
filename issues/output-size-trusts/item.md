---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: open
priority: normal
---

# output_size trusts a forged container dimension when settings are unbounded

## Description

Found 2026-12-28 by OrbitX QA audit (video-FFI hunter, read-only). vtome/src/transcode.rs output_size (:278-299): width/height come from track.display_size() (container metadata). If settings.max_size is None AND settings.level is None, neither branch clamps, so a forged display size flows to scale::resize (:453) and the encoder, allocating from an attacker-chosen dimension (`& !1` only forces even, not small). Hostile input: an MP4/MOV with an enormous declared display size, transcoded with settings leaving both max_size and level unset.

Severity LOW: OrbitX's own import path always builds settings with a concrete max_size/level (compress.rs video_box/video_settings) and decoded frames are still validated by Frame::with_planes, so OrbitX cannot reach it today. This is defense-in-depth for any caller that passes fully-unbounded settings. Fix: clamp width/height to a sane maximum (e.g. 8K) in output_size even when no size limit / level is set.

## Design questions
Q1 - Default cap when both max_size and level are None: (a) clamp to a hard ceiling (e.g. 7680x4320) and proceed; (b) error out requiring a caller to set max_size or level; (c) leave as-is (document that output_size trusts the container when unbounded). -> (a): a silent, generous ceiling keeps the API infallible and bounds the allocation; real content is always under 8K. 'yes' = (a).
