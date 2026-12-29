---
created: 2026-12-28
updated: 2026-12-28
type: bug
status: open
priority: high
---

# A crafted MP4, MOV or MKV, and some valid old .mov files, hang open() forever or abort the process

# A crafted MP4, MOV or MKV, and some valid old .mov files, hang open() forever or abort the process

## Description

Found by a code read on 2026-12-28 (full scan of OrbitX and its owned crates); not reproduced. Paths starting with OrbitX are in the app; others are in this repository.

`src/demux/mp4.rs:67-70`, `src/demux/quicktime.rs:83-134` (the pre-pass that could stop it), `src/demux/matroska.rs:46`. The bytes go to two third-party parsers (mp4 0.14.0, matroska-demuxer 0.8.1, per OrbitX's lockfile) that do not guard these cases.

1. **MP4 child box with size 0: endless loop.** The child loops in mp4 `moov.rs:76-110`, `trak.rs:67-97`, `udta.rs:54-75`, `stbl.rs:91-132` only check `s > size`; for `s == 0`, `skip_box` seeks back to the same header. No attacker needed: QuickTime allows `udta` to end with a 32-bit zero, and if another box follows, the parser loops forever.
2. **MP4 `meta`: unchecked allocation.** `meta.rs:168-181` does `vec![0; s - 8]` with no bound: a huge size aborts the process (not catchable); a size under 8 underflows and panics. `data.rs:58` has the same underflow.
3. **Matroska.** `lib.rs:1893-1928`: a SeekHead whose Seek entry points to itself loops forever; two such entries panic (`:1916`); still present in 0.8.3. `lib.rs:1939-1950`: a CRC-32 as the Segment's first child loops forever (fixed in 0.8.3). `lib.rs:1745-1765`: seeking a file without cues where a cluster's declared size ends at or before its Timestamp loops forever.

Reach in OrbitX: import (`src-tauri/src/project/actions.rs:350`, `:1419`), thumbnails (`project/thumbnail.rs:119`), Compress (`project/compress.rs:93`, `:381`), and GO (`playback.rs:2105-2120`). mkv, webm and mov are accepted extensions.
Expected: `Error::Demux`. Actual: a stuck import or GO thread that cancel cannot reach, or the whole app dies mid-show.

Smallest fix:
- In `quicktime.rs` (it already holds `moov` in memory): rename every `udta` and `meta` under `moov` and `trak` to `free`; strictly walk moov/trak/mdia/minf/dinf/stbl/edts/mvex and return `Error::Demux` if a child declares size 0, is under 8, or the walk stops short of the parent's end; scan all top-level boxes, refuse a second `moov`, a `moov` over `MOOV_LIMIT`, and `moof`/`emsg`.
- Matroska: raise the minimum to 0.8.3; the SeekHead and cluster loops need a patch in the crate.

Not read in full: the mp4 crate's hev1, vp09, vpcc, tx3g, elst, tfhd, traf, moof, mvex readers. A `catch_unwind` around open and `read_sample` is a cheap second layer (cannot stop hangs or aborts).

## Design questions

❓ **Q1** - **Matroska fix**: carry a small fork through `[patch]` and send the fix upstream, instead of wrapping the reader in a read/seek budget?
➡️ Yes: it fixes the cause; a budget has to be tuned for long files.

❓ **Q2** - **Fragmented MP4s** (they open but read garbage today, `trun.data_offset` is ignored): refuse now with "remux it first" and file support as a feature?
➡️ Yes.
