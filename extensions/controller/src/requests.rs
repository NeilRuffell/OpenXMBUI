//! Some commands for devices have a number in place of a pointer. The kernel treats it as a
//! pointer if the file belongs to a program, so the command fails before the broker sees it.
//! A filter for system calls passes these commands to the holder instead, which sends them
//! to the same file in a different form. All other system calls are not affected.

use std::{
    fs::{self, File, OpenOptions},
    io,
    os::{
        fd::{AsRawFd, FromRawFd, OwnedFd},
        unix::fs::{FileExt, MetadataExt},
    },
    thread,
};

use nix::{errno::Errno, libc};

use crate::uinput::EFFECT_SIZE;

/// These are only used between the holder and the broker
pub const NUMBER_COMMAND: u32 = 0x4008_9a01;
pub const EFFECT_COMMAND: u32 = 0xc030_9a02;

pub const GRAB: u32 = 0x4004_4590;
pub const REMOVE_EFFECT: u32 = 0x4004_4581;
const SET_EFFECT: u32 = 0x4030_4580;
const SET_EFFECT_SHORT: u32 = 0x402c_4580;
/// Commands that describe a device of uinput, except the one that has a real pointer
const FIRST_BIT: u32 = 0x4004_5564;
const LAST_BIT: u32 = 0x4004_556e;
const SET_PORT: u32 = 0x4004_556c;

const NEW_LISTENER: libc::c_ulong = 1 << 3;
/// The app is only interrupted by a signal if that ends it
const WAIT_KILLABLE: libc::c_ulong = 1 << 5;
const RECEIVE: libc::c_ulong = 0xc050_2100;
const SEND: libc::c_ulong = 0xc018_2101;
const IS_VALID: libc::c_ulong = 0x4008_2102;
const CONTINUE: u32 = 1;
const PIDFD_THREAD: libc::c_int = libc::O_EXCL;

const LOAD: u16 = 0x20;
const JUMP_EQUAL: u16 = 0x15;
const JUMP_GREATER: u16 = 0x25;
const JUMP_GREATER_EQUAL: u16 = 0x35;
const RETURN: u16 = 0x06;
const ALLOW: u32 = 0x7fff_0000;
const NOTIFY: u32 = 0x7fc0_0000;

/// The system call for commands, for every architecture of this computer
#[cfg(target_arch = "x86_64")]
const ARCHITECTURES: [(u32, u32); 2] = [(0xc000_003e, 16), (0x4000_0003, 54)];
#[cfg(target_arch = "aarch64")]
const ARCHITECTURES: [(u32, u32); 2] = [(0xc000_00b7, 29), (0x4000_0028, 54)];

fn create_filter() -> Vec<libc::sock_filter> {
    let step = |code, value, yes, no| libc::sock_filter { code, jt: yes, jf: no, k: value };
    let [(arch, call), (short_arch, short_call)] = ARCHITECTURES;
    vec![
        // Position of the architecture, the system call and the command
        step(LOAD, 4, 0, 0),
        step(JUMP_EQUAL, arch, 0, 2),
        step(LOAD, 0, 0, 0),
        step(JUMP_EQUAL, call, 3, 11),
        step(JUMP_EQUAL, short_arch, 0, 10),
        step(LOAD, 0, 0, 0),
        step(JUMP_EQUAL, short_call, 0, 8),
        step(LOAD, 24, 0, 0),
        step(JUMP_EQUAL, GRAB, 7, 0),
        step(JUMP_EQUAL, REMOVE_EFFECT, 6, 0),
        step(JUMP_EQUAL, SET_EFFECT, 5, 0),
        step(JUMP_EQUAL, SET_EFFECT_SHORT, 4, 0),
        step(JUMP_EQUAL, SET_PORT, 2, 0),
        step(JUMP_GREATER, LAST_BIT, 1, 0),
        step(JUMP_GREATER_EQUAL, FIRST_BIT, 1, 0),
        step(RETURN, ALLOW, 0, 0),
        step(RETURN, NOTIFY, 0, 0),
    ]
}

/// Pass the commands of this process and everything it starts to the returned file. This
/// needs the capabilities of a process that has just entered the sandbox.
pub fn install() -> io::Result<OwnedFd> {
    let mut filter = create_filter();
    let program = libc::sock_fprog {
        len: filter.len() as u16,
        filter: filter.as_mut_ptr(),
    };
    let mode = libc::SECCOMP_SET_MODE_FILTER;
    // SAFETY: The program is valid during the call, and the result is a new file
    let result = unsafe { libc::syscall(libc::SYS_seccomp, mode, NEW_LISTENER | WAIT_KILLABLE, &program) };
    let fd = Errno::result(result)?;
    Ok(unsafe { OwnedFd::from_raw_fd(fd as i32) })
}

/// Answer the commands of an app until everything that belongs to it has ended
pub fn serve(listener: OwnedFd) -> io::Result<()> {
    let task = move || while answer_next(&listener) {};
    thread::Builder::new().name("controller-requests".into()).spawn(task)?;
    Ok(())
}

fn answer_next(listener: &OwnedFd) -> bool {
    let mut fd = libc::pollfd {
        fd: listener.as_raw_fd(),
        events: libc::POLLIN,
        revents: 0,
    };
    // SAFETY: There is one valid entry
    if unsafe { libc::poll(&mut fd, 1, -1) } < 0 {
        return Errno::last() == Errno::EINTR;
    }
    if fd.revents & libc::POLLIN == 0 {
        return false;
    }
    // SAFETY: All of these structures only contain numbers, and have the size in the command
    let mut request: libc::seccomp_notif = unsafe { std::mem::zeroed() };
    if unsafe { libc::ioctl(fd.fd, RECEIVE, &mut request) } < 0 {
        // The process that wanted something is gone
        return matches!(Errno::last(), Errno::ENOENT | Errno::EINTR);
    }
    let mut response: libc::seccomp_notif_resp = unsafe { std::mem::zeroed() };
    response.id = request.id;
    match handle(listener, &request) {
        Ok(Some(value)) => response.val = value,
        Ok(None) => response.flags = CONTINUE,
        Err(e) => response.error = -(e as i32),
    }
    unsafe { libc::ioctl(fd.fd, SEND, &response) };
    true
}

/// Returns nothing if the command is not for a file of the broker
fn handle(listener: &OwnedFd, request: &libc::seccomp_notif) -> Result<Option<i64>, Errno> {
    let [fd, command, value, ..] = request.data.args;
    let Ok(file) = duplicate(request.pid, fd as i32) else {
        return Ok(None);
    };
    let device = |data: fs::Metadata| data.dev();
    let controllers = fs::metadata("/dev/.controllers").map(device);
    if !file.metadata().map(device).is_ok_and(|device| controllers.is_ok_and(|other| other == device)) {
        return Ok(None);
    }

    let command = command as u32;
    if ![SET_EFFECT, SET_EFFECT_SHORT].contains(&command) {
        let mut data = [command, value as u32];
        // SAFETY: The buffer has the size that is part of the command
        let result = unsafe { libc::ioctl(file.as_raw_fd(), NUMBER_COMMAND.into(), data.as_mut_ptr()) };
        return Errno::result(result).map(|result| Some(result.into()));
    }

    let error = |e: io::Error| Errno::from_raw(e.raw_os_error().unwrap_or(libc::EFAULT));
    let path = format!("/proc/{}/mem", request.pid);
    let memory = OpenOptions::new().read(true).write(true).open(path).map_err(error)?;
    // SAFETY: The size is part of the command. This makes sure that the memory belongs to
    // the process that is waiting.
    let is_valid = unsafe { libc::ioctl(listener.as_raw_fd(), IS_VALID, &request.id) } == 0;
    if !is_valid {
        return Err(Errno::ESRCH);
    }
    let mut effect = [0u8; EFFECT_SIZE];
    let size = (command >> 16 & 0x3fff) as usize;
    memory.read_exact_at(&mut effect[..size], value).map_err(error)?;
    // SAFETY: The buffer has the size that is part of the command
    let result = unsafe { libc::ioctl(file.as_raw_fd(), EFFECT_COMMAND as libc::c_ulong, effect.as_mut_ptr()) };
    let result = Errno::result(result)?;
    memory.write_all_at(&effect[2..4], value + 2).map_err(error)?;
    Ok(Some(result.into()))
}

/// Get a file of another process
fn duplicate(thread: u32, fd: i32) -> Result<File, Errno> {
    // SAFETY: Both system calls return a new file
    let process = unsafe { libc::syscall(libc::SYS_pidfd_open, thread, PIDFD_THREAD) };
    let process = unsafe { OwnedFd::from_raw_fd(Errno::result(process)? as i32) };
    let file = unsafe { libc::syscall(libc::SYS_pidfd_getfd, process.as_raw_fd(), fd, 0) };
    Ok(unsafe { File::from_raw_fd(Errno::result(file)? as i32) })
}
