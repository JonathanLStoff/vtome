---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: testing
priority: normal
---

# Decoder fallback gaps: GStreamer replacement during flush, Media Foundation hardware refusal, MediaCodec flush after start

# Decoder fallback gaps: GStreamer replacement during flush, Media Foundation hardware refusal, MediaCodec flush after start

## Description

Found by a code read on 2026-12-28 (full scan of OrbitX and its owned crates); not reproduced. Paths starting with OrbitX are in the app; others are in this repository.

1. **Linux: a decoder replaced during `flush` loses end-of-stream; a replacement that will not start panics.** `src/gstreamer.rs:733-756` (check), `:673-689` (launch), `:691-693` (`expect`), `:787-800` (flush). `check()` launches the next decoder and replays packets, but `end()` is never sent to the new pipeline, so `flush` waits the full 30 s and returns `Ok` without the reorder-held pictures. `launch()` sets `self.pipeline = None` before building, so a failed launch leaves `None` and the next `decode()` hits `expect("a decoder always has a pipeline once opened")`. `check()` also tries only one replacement. Fix: save `was_ended` before `launch()` and re-send `end()`; loop over the remaining `elements`; make `pipeline()` return `Result`.
2. **Windows: software fallback does not cover a hardware codec that opens and then refuses.** Decoder `src/media_foundation.rs:827-850`: `Transform::find` stops at the first transform that activates; if it then refuses `SetInputType`, NV12 output or `begin`, the clip fails under `Hardware::Prefer`. The encoder was fixed for this (`:585-617`). Encoder `:371-394`: `pull()` answers `MF_E_TRANSFORM_STREAM_CHANGE` with `renegotiate()`, which looks for an NV12 output type that an encoder never offers. Fix: loop over `passes_for(hardware)` in the decoder; pass the wanted subtype into `renegotiate`. OrbitX `make-hardware-acceleration` says Prefer already falls back; that is not true here.
3. **Android: a seek right after opening can discard the SPS/PPS.** `src/media_codec.rs:876-883` (reset), `:676-687` (the only place `csd-0`/`csd-1` are supplied). A trimmed or looping clip calls `reset()` (an `AMediaCodec_flush`) right after `start`; Android documents that this can lose the codec-specific data. Result: a software fallback, or no pictures and a black cue after a 10 s wait. Fix: keep the Annex B SPS and PPS, set `send_parameter_sets = true` in `reset()` and prepend them to the next packet, as `MediaFoundationDecoder` does (`media_foundation.rs:941`). Check a trimmed clip on the test phone first.

Also: `planning/TODO.md:172` lists recovery from `kVTInvalidSessionErr`; today `VideoToolboxDecoder::reset` (`src/decode_videotoolbox.rs:539-557`) keeps the dead session, so a clip open across sleep fails on its next packet. No ticket existed for it.

Lesser leads, not proven: `transcode()` removes `output` even when opening the input failed (`src/transcode.rs:165-170`; OrbitX uses only `transcode_into`); hardware transforms are never shut down; a Matroska `DefaultDuration` of 1 ms shrinks the picture through `fit_level`.

## Design questions

None: each item restores a fallback the code already intends.

## Comments

### 2026-12-29T02:52:37Z · @claude

2026-12-28: 1 (Linux, src/gstreamer.rs): check() tries every remaining decoder, re-sends end-of-stream to the replacement when the old pipeline had been ended, and pipeline() returns an error instead of panicking when no pipeline started. 2 (Windows, src/media_foundation.rs): the decoder walks passes_for(hardware) a whole attempt at a time (find, input type, NV12 output, begin), so a hardware decoder that opens and then refuses falls back to software under Prefer; renegotiate() looks for the subtype the transform was found for, so an encoder stream change asks for H.264 and not NV12. 3 (Android, src/media_codec.rs): the decoder keeps the Annex B SPS and PPS and prepends them to the first packet after reset(). Checked: cargo check on Windows (item 2 only). Not compiled: gstreamer.rs (Linux) and media_codec.rs (Android), both read twice. Not done: the trimmed-clip check on the test phone the ticket asks for before item 3; VideoToolbox kVTInvalidSessionErr recovery (macOS, cannot be compiled here, needs its own ticket); the three lesser leads.
