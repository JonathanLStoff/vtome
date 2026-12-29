---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: open
priority: normal
---

# H.264 SPS parser: unchecked u32 overflow on crafted dimensions; scaler divide-by-zero

## Description

Severity: normal, filed in vtome (OrbitX imports untrusted video, so the H.264 bitstream is attacker-controlled). Found by OrbitX QA scout; decode.rs/frame.rs/decode_av1.rs not read in full, callers of shrink_plane not checked.

1. (normal, high conf) src/bitstream.rs:494-495: width_in_mbs*16, field*height_in_map_units*16 and crop_x*(crop[0]+crop[1]) are unchecked u32 multiplications (only the final subtraction saturates). An SPS with pic_width_in_mbs_minus1 >= 2^28 panics in debug and wraps to a wrong picture size in release.

2. (normal, high conf) src/bitstream.rs:432: bit_depth = 8 + bits.ue()? is an unchecked u32 add; ue() (:638-649) can return up to 2^32-2. A High-profile SPS (profile 100/110/...) with bit_depth_luma_minus8 = 0xFFFFFFFE panics in debug, wraps the depth to 6 in release.

3. (normal, med conf) src/scale.rs:232-237: count = height*(right-left) as u32 is a divisor at :237; if from_width or from_height is 0, spans yields empty ranges, count=0, sum/count panics. Reachable only if no caller rejects a zero-sized source before shrink_plane (callers not checked).

4. (low, med conf) src/scale.rs:228: the per-column accumulator sums is u32; a column covering >2^24 source samples (e.g. 5000x5000 shrunk to 1x1) overflows (debug panic / wrong release pixel).

5. (low, med conf) src/bitstream.rs:663: last + self.se()? + 256 is i32 arithmetic near i32::MAX (scaling-list delta from a large ue code): debug panic / release wrap.

Cleared: demux/quicktime.rs bounds the moov alloc (MOOV_LIMIT 256 MiB), Atom::parse uses checked_add and rejects size<header; frame.rs:446 uses checked_mul; on 64-bit the usize products in frame.rs:117/:223 cannot overflow from u32.

## Design questions

❓ **Q1** - **Checked SPS arithmetic (findings 1,2,5)**: Make the SPS/bitstream field math reject out-of-range values instead of panicking/wrapping. Options: (a) use checked_mul/checked_add (and bound ue()/se() results) in bitstream.rs, returning a decode error on overflow; (b) clamp each parsed field to a sane maximum (e.g. dimensions, bit_depth 8..=16) before use. ➡️ (a) with (b) for the semantically-bounded fields (bit_depth, mb counts): a crafted SPS must produce a clean decode error, never a panic or a wrong size. "yes" = checked arithmetic + field clamps in the SPS parser.

❓ **Q2** - **Scaler zero/overflow (findings 3,4)**: Guard shrink_plane against a zero-sized source and a >2^24-sample column. Options: (a) reject a 0 from_width/from_height at the scaler entry (and at the decode boundary) and widen the accumulator to u64; (b) only fix at the caller. ➡️ (a): the scaler should not divide by zero or overflow regardless of caller; use u64 sums and bail on a zero source. "yes" = zero-source guard + u64 accumulator.

## Comments

### 2026-12-28T15:07:13Z · @claude

Audit 2026-12-28 (vtome scout) confirms this at bitstream.rs:494-495 (width_in_mbs*16, crop arithmetic) and :432 (8+bits.ue()). ALSO a sibling instance not to miss: scaling-list delta at bitstream.rs:663 'next=(last+self.se()?+256)%256' overflows i32 when an se() value is near 2^31 (debug panic; release wraps to wrong list). Reached from demux/mp4.rs:198-201 stated_color on every MP4 open. Fold the :663 clamp into this fix.
