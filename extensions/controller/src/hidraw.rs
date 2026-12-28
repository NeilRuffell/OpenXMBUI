//! Raw access to controllers

use std::{
    fs::{self, File, OpenOptions},
    io,
    os::{fd::AsRawFd, unix::fs::OpenOptionsExt},
    path::Path,
};

use nix::{errno::Errno, fcntl::OFlag, libc};

/// The largest report is a bit smaller
pub const MAX_REPORT_SIZE: usize = 4096;
const TYPE: u32 = b'H' as u32;
const GET_DESCRIPTOR_SIZE: u32 = 0x8004_4801;

/// Returns the raw node of the controller with the given event node, like "hidraw3"
pub fn find(sysfs: &Path, event: &str) -> Option<String> {
    let nodes = fs::read_dir(sysfs.join(event).join("device/device/hidraw")).ok()?;
    let mut names = nodes.flatten().map(|e| e.file_name().to_string_lossy().into_owned());
    names.next()
}

pub fn open(name: &str) -> io::Result<File> {
    let mut options = OpenOptions::new();
    options.read(true).write(true);
    options.custom_flags((OFlag::O_NONBLOCK | OFlag::O_CLOEXEC).bits());
    options.open(Path::new("/dev").join(name))
}

/// What an app may ask for
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Control {
    /// Describes the controller
    Query,
    /// Reads calibration data and other features
    Feature,
    /// The same as writing a report
    Output,
    /// Everything else, for example reading input without the filter
    Forbidden,
}

pub fn classify(command: u32) -> Control {
    if command >> 8 & 0xff != TYPE {
        return Control::Forbidden;
    }
    match command & 0xff {
        0x01..=0x05 | 0x08 => Control::Query,
        0x06 | 0x07 => Control::Feature,
        0x0b => Control::Output,
        _ => Control::Forbidden,
    }
}

/// Run a command of an app on the real device, and return its result
pub fn control(file: &File, command: u32, data: &mut [u8]) -> nix::Result<i32> {
    // The descriptor starts with the size that is wanted. FUSE does not copy it, because the
    // number of the command says that it is only written.
    if command & 0xffff == TYPE << 8 | 0x02 {
        // SAFETY: The buffer is larger than the number that is written
        let result = unsafe { libc::ioctl(file.as_raw_fd(), GET_DESCRIPTOR_SIZE.into(), data.as_mut_ptr()) };
        Errno::result(result)?;
    }
    // SAFETY: The caller made the buffer as large as the size that is part of the command
    let result = unsafe { libc::ioctl(file.as_raw_fd(), command.into(), data.as_mut_ptr()) };
    Errno::result(result)
}
