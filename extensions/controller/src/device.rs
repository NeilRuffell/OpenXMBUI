/// Codes of the kernel that are used here, from linux/input-event-codes.h
pub mod codes {
    pub const EV_SYN: u16 = 0x00;
    pub const EV_KEY: u16 = 0x01;
    pub const EV_ABS: u16 = 0x03;
    pub const EV_MSC: u16 = 0x04;
    pub const EV_LED: u16 = 0x11;
    pub const EV_FF: u16 = 0x15;
    pub const SYN_REPORT: u16 = 0;
    pub const SYN_DROPPED: u16 = 3;

    pub const KEY_ENTER: u16 = 28;
    pub const KEY_SPACE: u16 = 57;
    pub const BTN_LEFT: u16 = 0x110;
    pub const BTN_JOYSTICK: u16 = 0x120;
    pub const BTN_SOUTH: u16 = 0x130;
    pub const BTN_EAST: u16 = 0x131;
    pub const BTN_NORTH: u16 = 0x133;
    pub const BTN_WEST: u16 = 0x134;
    pub const BTN_TL: u16 = 0x136;
    pub const BTN_TR: u16 = 0x137;
    pub const BTN_TL2: u16 = 0x138;
    pub const BTN_TR2: u16 = 0x139;
    pub const BTN_MODE: u16 = 0x13c;
    pub const BTN_DIGI: u16 = 0x140;
    pub const BTN_TOUCH: u16 = 0x14a;
    pub const BTN_DPAD_UP: u16 = 0x220;
    pub const BTN_DPAD_DOWN: u16 = 0x221;
    pub const BTN_DPAD_LEFT: u16 = 0x222;
    pub const BTN_DPAD_RIGHT: u16 = 0x223;
    pub const BTN_TRIGGER_HAPPY1: u16 = 0x2c0;
    pub const KEY_MAX: u16 = 0x2ff;

    pub const ABS_X: u16 = 0x00;
    pub const ABS_Y: u16 = 0x01;
    pub const ABS_Z: u16 = 0x02;
    pub const ABS_RX: u16 = 0x03;
    pub const ABS_RY: u16 = 0x04;
    pub const ABS_RZ: u16 = 0x05;
    pub const ABS_GAS: u16 = 0x09;
    pub const ABS_BRAKE: u16 = 0x0a;
    pub const ABS_HAT0X: u16 = 0x10;
    pub const ABS_HAT0Y: u16 = 0x11;
    pub const ABS_MT_SLOT: u16 = 0x2f;
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct DeviceInfo {
    /// Name of the event node, for example "event19"
    pub id: String,
    pub name: String,
    pub vendor: u16,
    pub product: u16,
    /// Address or serial number, which may be empty
    pub unique: String,
    /// Whether it has the buttons of a gamepad. Wheels and joysticks are only used by apps.
    pub is_gamepad: bool,
    /// Whether a program created this device, for example Steam Input
    pub is_virtual: bool,
    /// Whether only apps in the sandbox can use it. It never controls the user interface.
    pub is_private: bool,
    /// Whether the driver reports the face buttons by their position. Others report the
    /// left button as "north" and the top button as "west".
    pub is_positional: bool,
}

impl DeviceInfo {
    /// Identifies a controller that was connected again
    pub fn key(&self) -> String {
        format!(
            "{:04x}:{:04x}:{}:{}",
            self.vendor, self.product, self.unique, self.name
        )
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct RawEvent {
    pub kind: u16,
    pub code: u16,
    pub value: i32,
}

impl RawEvent {
    pub fn new(kind: u16, code: u16, value: i32) -> Self {
        Self { kind, code, value }
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct AxisRange {
    pub min: i32,
    pub max: i32,
}
