use std::{collections::HashMap, time::Duration};

use controller::{
    button::Button,
    device::{codes::*, AxisRange, DeviceInfo, RawEvent},
    report::{crc32, ReportFilter},
    router::{Output, Router},
};

const PAD: &str = "event1";
const SONY: u16 = 0x054c;
const DUALSENSE: u16 = 0x0ce6;
const DUALSHOCK_4: u16 = 0x09cc;

fn at(milliseconds: u64) -> Duration {
    Duration::from_millis(milliseconds)
}

fn connect(router: &mut Router, id: &str, state: &[RawEvent]) {
    let info = DeviceInfo {
        id: id.into(),
        unique: id.into(),
        is_gamepad: true,
        is_positional: true,
        ..Default::default()
    };
    let range = AxisRange { min: 0, max: 255 };
    let codes = [ABS_X, ABS_Y, ABS_RX, ABS_RY, ABS_Z, ABS_RZ];
    let ranges: HashMap<_, _> = codes.into_iter().map(|code| (code, range)).collect();
    let axes = codes[..4].iter().map(|code| RawEvent::new(EV_ABS, *code, 128));
    let state: Vec<_> = axes.chain(state.iter().copied()).collect();
    router.connect(info, ranges, &state, ReportFilter::new(SONY, DUALSENSE));
}

fn send(router: &mut Router, id: &str, kind: u16, code: u16, value: i32, now: Duration) {
    router.handle_event(id, RawEvent::new(kind, code, value), now);
    router.handle_event(id, RawEvent::new(EV_SYN, SYN_REPORT, 0), now);
}

fn key(router: &mut Router, code: u16, value: i32) {
    send(router, PAD, EV_KEY, code, value, at(0));
}

/// Returns the keys and axes that apps have seen since the last call
fn app_events(router: &mut Router) -> Vec<(u16, i32)> {
    let packets = router.take_packets().into_iter().flat_map(|packet| packet.1);
    let events = packets.filter(|event| event.kind != EV_SYN);
    events.map(|event| (event.code, event.value)).collect()
}

fn buttons(router: &mut Router) -> Vec<(Button, bool, bool)> {
    let outputs = router.take_outputs().into_iter();
    outputs
        .filter_map(|output| match output {
            Output::Button { button, is_pressed, is_cancelled, .. } => Some((button, is_pressed, is_cancelled)),
            Output::Changed => None,
        })
        .collect()
}

/// A router with one controller, which belongs to an app
fn playing() -> Router {
    let mut router = Router::new(false);
    connect(&mut router, PAD, &[]);
    router.take_outputs();
    router
}

#[test]
fn apps_never_see_the_guide_button_or_the_overlay() {
    let mut router = playing();
    key(&mut router, BTN_SOUTH, 1);
    assert_eq!(app_events(&mut router), [(BTN_SOUTH, 1)]);
    key(&mut router, BTN_MODE, 1);
    assert_eq!(app_events(&mut router), [(BTN_SOUTH, 0)], "held buttons are released at once");
    assert_eq!(buttons(&mut router), [(Button::Guide, true, false)]);
    key(&mut router, BTN_EAST, 1);
    router.set_capturing(true);
    key(&mut router, BTN_MODE, 0);
    key(&mut router, BTN_WEST, 1);
    assert_eq!(app_events(&mut router), []);
    let expected = [(Button::Guide, false, false), (Button::FaceLeft, true, false)];
    assert_eq!(buttons(&mut router), expected, "a button from before is not a press in the menu");
}

#[test]
fn held_input_does_not_leak_into_the_app() {
    let mut router = playing();
    router.set_capturing(true);
    key(&mut router, BTN_EAST, 1);
    send(&mut router, PAD, EV_ABS, ABS_X, 255, at(0));
    router.set_capturing(false);
    app_events(&mut router);
    let cancelled = [(Button::FaceRight, false, true), (Button::Right, false, true)];
    assert_eq!(buttons(&mut router)[2..], cancelled);
    assert_eq!(router.app_keys(PAD).count(), 0);
    assert_eq!(router.app_axis(PAD, ABS_X), Some(128));

    send(&mut router, PAD, EV_ABS, ABS_X, 240, at(0));
    key(&mut router, BTN_EAST, 0);
    assert_eq!(app_events(&mut router), []);
    send(&mut router, PAD, EV_ABS, ABS_X, 130, at(0));
    send(&mut router, PAD, EV_ABS, ABS_X, 250, at(0));
    key(&mut router, BTN_EAST, 1);
    assert_eq!(app_events(&mut router), [(ABS_X, 130), (ABS_X, 250), (BTN_EAST, 1)]);
}

#[test]
fn the_app_continues_if_the_menu_does_not_open() {
    let mut router = playing();
    send(&mut router, PAD, EV_KEY, BTN_MODE, 1, at(0));
    router.tick(at(5000));
    assert!(!router.is_open(PAD), "the button is still held");
    send(&mut router, PAD, EV_KEY, BTN_MODE, 0, at(5000));
    router.set_capturing(false);
    router.tick(at(5900));
    assert!(!router.is_open(PAD));
    router.tick(at(6100));
    assert!(router.is_open(PAD));
}

#[test]
fn nobody_has_input_while_the_desktop_is_locked() {
    let mut router = playing();
    router.set_capturing(true);
    key(&mut router, BTN_SOUTH, 1);
    router.set_locked(true);
    assert_eq!(buttons(&mut router).last(), Some(&(Button::FaceBottom, false, true)));
    key(&mut router, BTN_EAST, 1);
    key(&mut router, BTN_MODE, 1);
    assert_eq!(buttons(&mut router), []);
    router.set_capturing(false);
    assert_eq!(app_events(&mut router), []);
    router.set_locked(false);
    assert!(router.is_open(PAD));
}

#[test]
fn a_released_controller_is_used_again_after_a_long_press() {
    let mut router = playing();
    connect(&mut router, "event2", &[]);
    router.set_released(PAD, true);
    assert!(!router.is_acquired(PAD) && router.is_acquired("event2"));
    router.take_outputs();
    send(&mut router, PAD, EV_KEY, BTN_MODE, 1, at(0));
    assert!(router.is_open("event2"), "others are not affected");
    router.tick(at(1000));
    assert!(!router.is_acquired(PAD));
    assert_eq!(buttons(&mut router), []);

    router.disconnect(PAD);
    connect(&mut router, PAD, &[]);
    assert!(!router.is_acquired(PAD), "it stays released when it reconnects");
    send(&mut router, PAD, EV_KEY, BTN_MODE, 1, at(2000));
    router.tick(at(3600));
    assert!(router.is_acquired(PAD));
}

#[test]
fn disconnecting_releases_buttons_of_the_menu() {
    let mut router = playing();
    router.set_capturing(true);
    key(&mut router, BTN_DPAD_UP, 1);
    router.disconnect(PAD);
    assert_eq!(buttons(&mut router), [(Button::Up, true, false), (Button::Up, false, true)]);
    connect(&mut router, PAD, &[RawEvent::new(EV_KEY, BTN_DPAD_UP, 1)]);
    assert_eq!(buttons(&mut router), [], "a button that was held before is not a press");
}

#[test]
fn the_app_continues_if_a_controller_disconnects_while_guide_is_held() {
    let mut router = playing();
    connect(&mut router, "event2", &[]);
    key(&mut router, BTN_MODE, 1);
    assert!(!router.is_open("event2"));
    router.disconnect(PAD);
    assert_eq!(buttons(&mut router), [(Button::Guide, true, false), (Button::Guide, false, true)]);
    router.tick(at(60_000));
    assert!(router.is_open("event2"), "the other controller has input again");
    connect(&mut router, PAD, &[]);
    assert!(router.is_open(PAD), "it has input when it reconnects");
}

#[test]
fn a_report_with_the_guide_button_stops_the_app() {
    let mut router = playing();
    let mut report = [0u8; 64];
    report[0] = 1;
    report[1..5].fill(0x80);
    report[8] = 0x28;
    assert!(router.handle_report(PAD, &mut report.clone(), at(0)));
    report[10] = 1;
    assert!(router.handle_report(PAD, &mut report, at(0)));
    assert_eq!((report[8], report[10]), (8, 0));
    assert!(!router.is_open(PAD));
}

/// Position of the buttons, the first trigger and the first contact
fn check_format(product: u16, id: u8, size: usize, [buttons, trigger, touch]: [usize; 3]) {
    let mut filter = ReportFilter::new(SONY, product).unwrap();
    let mut held = vec![0u8; size];
    held[0] = id;
    held[buttons] = 0x22;
    held[buttons + 1] = 0x02;
    held[buttons + 2] = 0x03;
    held[trigger] = 0xff;
    let checksum = |report: &[u8]| u32::from_le_bytes(report[size - 4..].try_into().unwrap());
    let is_valid = |report: &[u8]| id == 1 || checksum(report) == crc32(0xa1, &report[..size - 4]);

    // The first report after the overlay contains only input that was held before
    for is_open in [false, true] {
        let mut report = held.clone();
        assert!(filter.is_guide_pressed(&report));
        assert!(filter.apply(&mut report, is_open));
        assert_eq!(&report[buttons..buttons + 3], [8, 0, 0], "{product:x} {id:x}");
        assert_eq!((report[trigger], report[touch] & 0x80), (0, 0x80));
        assert!(is_valid(&report));
    }
    let mut released = held.clone();
    released[buttons..buttons + 3].copy_from_slice(&[8, 0, 0]);
    released[trigger] = 0;
    released[touch] = 0x80;
    filter.apply(&mut released, true);
    let mut pressed = held.clone();
    filter.apply(&mut pressed, true);
    assert_eq!(&pressed[buttons..buttons + 3], [0x22, 2, 2], "only the guide button is missing");
    assert_eq!(pressed[trigger], 0xff);
    assert!(is_valid(&pressed));
}

#[test]
fn all_known_formats_are_filtered() {
    check_format(DUALSENSE, 0x01, 64, [8, 5, 33]);
    check_format(DUALSENSE, 0x31, 78, [9, 6, 34]);
    check_format(DUALSHOCK_4, 0x01, 64, [5, 8, 35]);
    check_format(DUALSHOCK_4, 0x11, 78, [7, 10, 37]);
    let mut filter = ReportFilter::new(SONY, DUALSENSE).unwrap();
    assert!(!filter.apply(&mut [1u8; 10], true), "other formats are not forwarded");
    assert!(ReportFilter::new(0x045e, 0x0b12).is_none());
}
