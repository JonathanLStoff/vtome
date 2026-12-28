//! Sections of a film, on whichever platform's decoder this is.
#![cfg(all(feature = "demux", feature = "decode-platform", any(target_os = "windows", target_vendor = "apple")))]

use std::time::Duration;

use vtome::VideoSource;

const FIXTURE: &str = concat!(env!("CARGO_MANIFEST_DIR"), "/tests/data/bars_h264.mp4");

/// A first pass started part-way is short, runs straight on into whole
/// passes, and keeps one frame between every two pictures.
#[test]
fn a_first_pass_started_part_way_runs_on_into_whole_ones() {
    let mut source = VideoSource::from_file(FIXTURE).unwrap();
    let frame = source.frame_duration().expect("24 fps");
    let origin = source.origin().unwrap();

    source.set_section(frame * 4, Some(frame * 10), true).unwrap();
    assert!(source.start_first_pass_at(frame * 10).is_err(), "past the end of the section");
    source.start_first_pass_at(frame * 7).unwrap();

    let mut shown = Vec::new();
    while shown.len() < 3 + 6 * 2 {
        source.advance(Duration::ZERO).unwrap();
        while let Some(each) = source.pop_frame() {
            shown.push(each);
        }
    }

    for (at, each) in shown.iter().enumerate() {
        let due = origin + frame * (7 + at as u32);
        assert!(each.pts().abs_diff(due) < Duration::from_millis(2), "picture {at} is at {:?}, due {due:?}", each.pts());
    }
    let same = |a: usize, b: usize| shown[a].data() == shown[b].data();
    assert!(same(0, 6) && same(6, 12), "the first picture is frame 7, and comes round again after frames 8, 9, 4, 5 and 6");
    assert!(!same(0, 3), "the second pass starts at the in point, not at the first pass's start");
}
