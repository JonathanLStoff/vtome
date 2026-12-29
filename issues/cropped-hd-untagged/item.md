---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: open
priority: normal
---

# Cropped HD and untagged 4K video is drawn with the wrong color matrix

# Cropped HD and untagged 4K video is drawn with the wrong color matrix

## Description

Found by a code read on 2026-12-28 (full scan of OrbitX and its owned crates); not reproduced. Paths starting with OrbitX are in the app; others are in this repository.

`src/color.rs:189-211` (`guess_for`), used by `src/demux.rs:149` and `src/demux/mp4.rs:196-212`.

The guess tests height alone (`height <= 576`) for SD. 1280x536, 1280x544 and 1024x576 are normal widescreen HD sizes yet get BT.601. 3840x2160 with no tags gets BT.2020; untagged 4K is usually SDR BT.709. The guess applies whenever the stream states no matrix, which the code's own comment calls "most files".

Expected: BT.709 colors. Actual: reds, greens and skin tones shift. OrbitX plays through `VideoSource`, and its transcodes write `track.color` into the new file, so an import can bake the wrong tag in.

Smallest fix: make the SD test `width < 1280 && height <= 576` and remove the BT.2020 branch. The test at `color.rs:478` asserts the BT.2020 guess and must change with it.

## Design questions

❓ **Q1** - **Untagged 4K is BT.709**, not BT.2020?
➡️ Yes: real HDR and BT.2020 files nearly always carry tags.
