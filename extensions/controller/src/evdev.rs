use std::{
    collections::HashMap,
    fs::{self, File, OpenOptions},
    io::{self, Read},
    os::{
        fd::AsRawFd,
        unix::fs::OpenOptionsExt,
    },
    path::{Path, PathBuf},
};

use nix::{
    fcntl::OFlag,
    unistd::{access, AccessFlags},
};

use crate::device::{codes::*, AxisRange, DeviceInfo, RawEvent};

const BUS_BLUETOOTH: u16 = 0x05;
/// Size of "struct input_event": a time of two longs, two 16-bit and one 32-bit number
pub const EVENT_SIZE: usize = 2 * size_of::<nix::libc::c_long>() + 8;
const KEY_BYTES: usize = KEY_MAX as usize / 8 + 1;
/// Drivers that report face buttons by position, as the kernel documentation asks for
const POSITIONAL_DRIVERS: [&str; 4] = ["playstation", "sony", "nintendo", "steam"];

mod ioctl {
    use super::KEY_BYTES;

    #[repr(C)]
    #[derive(Default)]
    pub struct AbsInfo {
        pub value: i32,
        pub minimum: i32,
        pub maximum: i32,
        pub fuzz: i32,
        pub flat: i32,
        pub resolution: i32,
    }

    nix::ioctl_read!(get_keys, b'E', 0x18, [u8; KEY_BYTES]);
    nix::ioctl_write_int!(grab, b'E', 0x90);

    pub fn get_axis(fd: i32, code: u16) -> nix::Result<AbsInfo> {
        let mut info = AbsInfo::default();
        let request = nix::request_code_read!(b'E', 0x40 + code, size_of::<AbsInfo>());
        // SAFETY: The kernel fills a structure of the size that is part of the request
        let result = unsafe { nix::libc::ioctl(fd, request, &mut info) };
        nix::errno::Errno::result(result).map(|_| info)
    }
}

/// Returns the controllers that are connected. The directory is /sys/class/input, except in tests.
pub fn scan(sysfs: &Path) -> Vec<DeviceInfo> {
    let entries = fs::read_dir(sysfs).into_iter().flatten().flatten();
    let names = entries.map(|e| e.file_name().to_string_lossy().into_owned());
    names
        .filter(|name| name.starts_with("event"))
        .filter_map(|name| read_info(&sysfs.join(&name), &name))
        .collect()
}

/// Describe a device without opening it. Returns nothing if it is not a controller.
fn read_info(sysfs: &Path, id: &str) -> Option<DeviceInfo> {
    let device = sysfs.join("device");
    let read = |name: &str| {
        let text = fs::read_to_string(device.join(name)).unwrap_or_default();
        text.trim().to_string()
    };
    let read_id = |name: &str| u16::from_str_radix(&read(name), 16).unwrap_or_default();
    let keys = read("capabilities/key");
    if !is_controller(&keys, &read("capabilities/abs")) {
        return None;
    }

    let path = fs::canonicalize(&device).unwrap_or_default();
    let is_uinput = path.starts_with("/sys/devices/virtual/input");
    // Bluetooth controllers are created by a program as well, but that one is the driver
    let is_emulated = path.starts_with("/sys/devices/virtual") && read_id("id/bustype") != BUS_BLUETOOTH;
    let driver = fs::read_link(device.join("device/driver")).unwrap_or_default();
    let driver = driver.file_name().unwrap_or_default().to_string_lossy();
    Some(DeviceInfo {
        id: id.to_string(),
        name: read("name"),
        vendor: read_id("id/vendor"),
        product: read_id("id/product"),
        unique: read("uniq"),
        is_gamepad: has_bit(&keys, BTN_SOUTH),
        is_virtual: is_uinput || is_emulated,
        is_private: false,
        is_positional: POSITIONAL_DRIVERS.contains(&driver.as_ref()),
    })
}

/// Keyboards, mice and touchpads are never used, even if they have some buttons of a gamepad
fn is_controller(keys: &str, axes: &str) -> bool {
    let is_other = [KEY_ENTER, KEY_SPACE, BTN_LEFT, BTN_TOUCH]
        .iter()
        .any(|code| has_bit(keys, *code));
    let has_button = (BTN_JOYSTICK..BTN_DIGI).any(|code| has_bit(keys, code));
    has_button && has_bit(axes, ABS_X) && has_bit(axes, ABS_Y) && !is_other
}

/// The kernel prints bitmaps as hexadecimal words, with the highest one first
fn has_bit(bitmap: &str, code: u16) -> bool {
    let word_size = usize::BITS as usize;
    let word = bitmap.split(' ').rev().nth(code as usize / word_size);
    let word = word.and_then(|w| usize::from_str_radix(w, 16).ok());
    word.is_some_and(|w| w >> (code as usize % word_size) & 1 == 1)
}

pub struct EvdevDevice {
    file: File,
    path: PathBuf,
}

impl EvdevDevice {
    /// Open the node with the given name in /dev/input
    pub fn open(id: &str) -> io::Result<Self> {
        let path = Path::new("/dev/input").join(id);
        let open = |is_writable: bool| {
            let mut options = OpenOptions::new();
            options.read(true).write(is_writable);
            options.custom_flags((OFlag::O_NONBLOCK | OFlag::O_CLOEXEC).bits());
            options.open(&path)
        };
        // Writing is only needed for vibration
        let file = open(true).or_else(|_| open(false))?;
        Ok(Self { file, path })
    }

    pub fn axes(&self) -> HashMap<u16, AxisRange> {
        // Axes that do not exist have an empty range
        let ranges = (0..ABS_MT_SLOT).filter_map(|code| {
            let info = ioctl::get_axis(self.file.as_raw_fd(), code).ok()?;
            let range = AxisRange {
                min: info.minimum,
                max: info.maximum,
            };
            (range.max > range.min).then_some((code, range))
        });
        ranges.collect()
    }

    /// Returns the events since the last call. An error means that the device is gone.
    pub fn read(&mut self) -> io::Result<Vec<RawEvent>> {
        let mut events = vec![];
        let mut buffer = [0u8; EVENT_SIZE * 64];
        loop {
            let size = match self.file.read(&mut buffer) {
                Ok(0) => return Err(io::ErrorKind::UnexpectedEof.into()),
                Ok(size) => size,
                Err(e) if e.kind() == io::ErrorKind::WouldBlock => return Ok(events),
                Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
                Err(e) => return Err(e),
            };
            for bytes in buffer[..size].chunks_exact(EVENT_SIZE) {
                let event = parse_event(bytes);
                if event.kind == EV_SYN && event.code == SYN_DROPPED {
                    // Some events were lost, so everything has to be read again
                    events.extend(self.state()?);
                    events.push(RawEvent::new(EV_SYN, SYN_REPORT, 0));
                    continue;
                }
                events.push(event);
            }
        }
    }

    /// Returns the current value of every key and axis
    pub fn state(&self) -> io::Result<Vec<RawEvent>> {
        let fd = self.file.as_raw_fd();
        let mut keys = [0u8; KEY_BYTES];
        // SAFETY: The size of the buffer is part of the request
        unsafe { ioctl::get_keys(fd, &mut keys) }?;
        let mut events: Vec<RawEvent> = (0..=KEY_MAX)
            .map(|code| RawEvent {
                kind: EV_KEY,
                code,
                value: (keys[code as usize / 8] >> (code % 8) & 1).into(),
            })
            .collect();
        for code in self.axes().into_keys() {
            events.push(RawEvent {
                kind: EV_ABS,
                code,
                value: ioctl::get_axis(fd, code)?.value,
            });
        }
        Ok(events)
    }

    /// Start or end exclusive access
    pub fn grab(&self, is_grabbed: bool) -> io::Result<()> {
        // SAFETY: This request has a number instead of a pointer
        unsafe { ioctl::grab(self.file.as_raw_fd(), is_grabbed.into()) }?;
        Ok(())
    }

    /// Whether this user may still use the device
    pub fn is_accessible(&self) -> bool {
        access(&self.path, AccessFlags::R_OK).is_ok()
    }

    pub fn file(&self) -> &File {
        &self.file
    }
}

/// Read an event of any size, because only the time at the start differs
pub fn parse_event(bytes: &[u8]) -> RawEvent {
    let data = &bytes[bytes.len() - 8..];
    RawEvent {
        kind: u16::from_ne_bytes([data[0], data[1]]),
        code: u16::from_ne_bytes([data[2], data[3]]),
        value: i32::from_ne_bytes([data[4], data[5], data[6], data[7]]),
    }
}

/// Run a command of an app on the real device, and return its result
pub fn control(file: &File, command: u32, data: &mut [u8]) -> nix::Result<i32> {
    // SAFETY: The caller made the buffer as large as the size that is part of the command
    let result = unsafe { nix::libc::ioctl(file.as_raw_fd(), command.into(), data.as_mut_ptr()) };
    nix::errno::Errno::result(result)
}
