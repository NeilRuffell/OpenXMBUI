//! Filters the raw reports of controllers. Only formats that are completely understood are
//! forwarded, because the guide button could be anywhere in another one.

const VENDOR_SONY: u16 = 0x054c;
const DUALSENSE: [u16; 2] = [0x0ce6, 0x0df2];
const DUALSHOCK_4: [u16; 3] = [0x05c4, 0x09cc, 0x0ba0];
/// First byte of the checksum of an input report over Bluetooth
const CHECKSUM_SEED: u8 = 0xa1;
/// Distance from the center at which a stick counts as held
const STICK_THRESHOLD: u8 = 38;
const TRIGGER_THRESHOLD: u8 = 76;
const STICK_CENTER: u8 = 0x80;
const HAT_CENTER: u8 = 8;
const NOT_TOUCHED: u8 = 0x80;
const GUIDE: u8 = 0x01;

/// Positions in a report
#[derive(Debug)]
struct Layout {
    id: u8,
    size: usize,
    sticks: usize,
    triggers: usize,
    /// Three bytes, of which the first also contains the hat
    buttons: usize,
    /// Bits of the last byte of the buttons. The others are a counter.
    last_buttons: u8,
    gyro: usize,
    acceleration: usize,
    touches: &'static [usize],
    has_checksum: bool,
}

static DUALSENSE_LAYOUTS: [Layout; 2] = [
    Layout {
        id: 0x01,
        size: 64,
        sticks: 1,
        triggers: 5,
        buttons: 8,
        last_buttons: 0xff,
        gyro: 16,
        acceleration: 22,
        touches: &[33, 37],
        has_checksum: false,
    },
    Layout {
        id: 0x31,
        size: 78,
        sticks: 2,
        triggers: 6,
        buttons: 9,
        last_buttons: 0xff,
        gyro: 17,
        acceleration: 23,
        touches: &[34, 38],
        has_checksum: true,
    },
];

// Every entry with touches has a time, and then two contacts
static DUALSHOCK_4_LAYOUTS: [Layout; 2] = [
    Layout {
        id: 0x01,
        size: 64,
        sticks: 1,
        triggers: 8,
        buttons: 5,
        last_buttons: 0x03,
        gyro: 13,
        acceleration: 19,
        touches: &[35, 39, 44, 48, 53, 57],
        has_checksum: false,
    },
    Layout {
        id: 0x11,
        size: 78,
        sticks: 3,
        triggers: 10,
        buttons: 7,
        last_buttons: 0x03,
        gyro: 15,
        acceleration: 21,
        touches: &[37, 41, 46, 50, 55, 59, 64, 68],
        has_checksum: true,
    },
];

pub struct ReportFilter {
    layouts: &'static [Layout; 2],
    was_open: bool,
    /// Held when apps got their input back. They only see these again after a release.
    held_buttons: [u8; 3],
    is_hat_held: bool,
    is_axis_held: [bool; 6],
    is_touch_held: bool,
    /// The last acceleration that apps have seen
    acceleration: Option<[u8; 6]>,
}

impl ReportFilter {
    /// Returns nothing if the reports of this controller are not known
    pub fn new(vendor: u16, product: u16) -> Option<Self> {
        let layouts = match product {
            _ if vendor != VENDOR_SONY => return None,
            _ if DUALSENSE.contains(&product) => &DUALSENSE_LAYOUTS,
            _ if DUALSHOCK_4.contains(&product) => &DUALSHOCK_4_LAYOUTS,
            _ => return None,
        };
        Some(Self {
            layouts,
            was_open: false,
            held_buttons: [0; 3],
            is_hat_held: false,
            is_axis_held: [false; 6],
            is_touch_held: false,
            acceleration: None,
        })
    }

    fn layout(&self, report: &[u8]) -> Option<&'static Layout> {
        let is_same = |layout: &&Layout| report.len() == layout.size && report[0] == layout.id;
        self.layouts.iter().find(is_same)
    }

    pub fn is_guide_pressed(&self, report: &[u8]) -> bool {
        let layout = self.layout(report);
        layout.is_some_and(|layout| report[layout.buttons + 2] & GUIDE != 0)
    }

    /// Remove everything that apps must not see. Returns false if this is not possible.
    pub fn apply(&mut self, report: &mut [u8], is_open: bool) -> bool {
        let Some(layout) = self.layout(report) else {
            return false;
        };
        let is_opened = is_open && !self.was_open;
        self.was_open = is_open;
        report[layout.buttons + 2] &= !GUIDE;
        if is_open {
            self.hold_back(layout, report, is_opened);
        } else {
            self.clear(layout, report);
        }
        if layout.has_checksum {
            let end = report.len() - 4;
            let checksum = crc32(CHECKSUM_SEED, &report[..end]);
            report[end..].copy_from_slice(&checksum.to_le_bytes());
        }
        true
    }

    fn clear(&mut self, layout: &Layout, report: &mut [u8]) {
        report[layout.sticks..][..4].fill(STICK_CENTER);
        report[layout.triggers..][..2].fill(0);
        report[layout.buttons] = HAT_CENTER;
        report[layout.buttons + 1] = 0;
        report[layout.buttons + 2] &= !layout.last_buttons;
        report[layout.gyro..][..6].fill(0);
        let acceleration = &mut report[layout.acceleration..][..6];
        match self.acceleration {
            Some(last) => acceleration.copy_from_slice(&last),
            None => self.acceleration = acceleration.try_into().ok(),
        }
        for touch in layout.touches {
            report[*touch] |= NOT_TOUCHED;
        }
    }

    fn hold_back(&mut self, layout: &Layout, report: &mut [u8], is_opened: bool) {
        self.acceleration = report[layout.acceleration..][..6].try_into().ok();

        let buttons = &mut report[layout.buttons..][..3];
        let is_hat_used = buttons[0] & 0x0f != HAT_CENTER;
        self.is_hat_held = is_hat_used && (is_opened || self.is_hat_held);
        let masks = [0xf0, 0xff, layout.last_buttons];
        for (i, held) in self.held_buttons.iter_mut().enumerate() {
            let before = if is_opened { 0xff } else { *held };
            *held = before & buttons[i] & masks[i];
            buttons[i] &= !*held;
        }
        if self.is_hat_held {
            buttons[0] = buttons[0] & 0xf0 | HAT_CENTER;
        }

        for (i, is_held) in self.is_axis_held.iter_mut().enumerate() {
            let (position, rest, threshold) = if i < 4 {
                (layout.sticks + i, STICK_CENTER, STICK_THRESHOLD)
            } else {
                (layout.triggers + i - 4, 0, TRIGGER_THRESHOLD)
            };
            let is_used = report[position].abs_diff(rest) >= threshold;
            *is_held = is_used && (is_opened || *is_held);
            if *is_held {
                report[position] = rest;
            }
        }

        let is_touched = layout.touches.iter().any(|touch| report[*touch] & NOT_TOUCHED == 0);
        self.is_touch_held = is_touched && (is_opened || self.is_touch_held);
        if self.is_touch_held {
            for touch in layout.touches {
                report[*touch] |= NOT_TOUCHED;
            }
        }
    }
}

pub fn crc32(seed: u8, data: &[u8]) -> u32 {
    let mut crc = !0u32;
    for byte in std::iter::once(&seed).chain(data) {
        crc ^= u32::from(*byte);
        for _ in 0..8 {
            let mask = 0u32.wrapping_sub(crc & 1);
            crc = (crc >> 1) ^ (0xedb8_8320 & mask);
        }
    }
    !crc
}
