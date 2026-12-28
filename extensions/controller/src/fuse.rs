//! The part of the FUSE protocol that is needed for a directory of device files. A library is
//! not used, because none of them can continue with the connection of another process.
//! See linux/fuse.h for the structures.

use std::{
    fs::File,
    io::{self, IoSlice, Read, Write},
    os::fd::{AsFd, BorrowedFd, OwnedFd},
    sync::Arc,
};

use nix::{
    errno::Errno,
    fcntl::{fcntl, FcntlArg, OFlag},
};

/// Size of the largest request. The kernel wants at least 8 KiB.
const BUFFER_SIZE: usize = 64 * 1024;
const HEADER_SIZE: usize = 40;
const MAX_WRITE: u32 = 4096;
const MINOR_VERSION: u32 = 41;
const FLAG_INIT_EXT: u32 = 1 << 30;
/// These flags are in the second half of the flags
const FLAG2_HAS_RESEND: u32 = 1 << 7;
const NOTIFY_POLL: i32 = 1;
const NOTIFY_RESEND: i32 = 7;
/// Direct access, no positions, no flush, and writes that do not wait for each other
const OPEN_FLAGS: u32 = 1 | 1 << 2 | 1 << 4 | 1 << 5 | 1 << 6;
const POLL_SCHEDULE_NOTIFY: u32 = 1;

const MODE_DIRECTORY: u32 = 0o040500;
const MODE_FILE: u32 = 0o100600;
pub const ROOT: u64 = 1;

pub struct Request {
    pub id: u64,
    pub node: u64,
    /// The thread that wants something
    pub pid: u32,
    pub operation: Operation,
}

pub enum Operation {
    Lookup { name: String },
    GetAttributes,
    Open,
    Read { handle: u64, size: usize, is_blocking: bool },
    Write { handle: u64, data: Vec<u8> },
    Control { handle: u64, command: u32, data: Vec<u8>, output_size: usize },
    /// The wait number is set if somebody waits for a change
    Poll { handle: u64, wait: Option<u64> },
    Release { handle: u64 },
    Interrupt { id: u64 },
    /// Always succeeds
    Trivial,
    Statistics,
    /// Does not have an answer
    Silent,
    Unknown,
}

/// The connection to the kernel. Clones can answer requests in other threads.
#[derive(Clone)]
pub struct Connection {
    device: Arc<File>,
    uid: u32,
    gid: u32,
}

struct Reader<'a>(&'a [u8]);

impl Reader<'_> {
    fn u32(&mut self) -> u32 {
        let (value, rest) = self.0.split_first_chunk().unwrap_or((&[0; 4], &[]));
        self.0 = rest;
        u32::from_ne_bytes(*value)
    }

    fn u64(&mut self) -> u64 {
        let (value, rest) = self.0.split_first_chunk().unwrap_or((&[0; 8], &[]));
        self.0 = rest;
        u64::from_ne_bytes(*value)
    }
}

impl Connection {
    pub fn new(device: OwnedFd) -> Self {
        Self {
            device: Arc::new(device.into()),
            uid: nix::unistd::getuid().as_raw(),
            gid: nix::unistd::getgid().as_raw(),
        }
    }

    pub fn fd(&self) -> BorrowedFd<'_> {
        self.device.as_fd()
    }

    /// Wait for the first request, which has to be answered before anything else. Fails if
    /// the kernel is not able to repeat requests, because a restart would not work then.
    pub fn initialize(&self) -> io::Result<()> {
        let mut buffer = vec![0u8; BUFFER_SIZE];
        let size = (&*self.device).read(&mut buffer)?;
        let mut reader = Reader(&buffer[..size]);
        let (_, operation, id) = (reader.u32(), reader.u32(), reader.u64());
        reader.0 = buffer.get(HEADER_SIZE..size).unwrap_or_default();
        let (major, minor) = (reader.u32(), reader.u32());
        let (_, flags, flags2) = (reader.u32(), reader.u32(), reader.u32());
        let can_resend = flags & FLAG_INIT_EXT != 0 && flags2 & FLAG2_HAS_RESEND != 0;
        if operation != 26 || major != 7 || !can_resend {
            self.error(id, Errno::EPROTO);
            return Err(io::Error::other("Linux 6.9 or newer is needed"));
        }

        let mut data = vec![];
        for value in [7, minor.min(MINOR_VERSION), 0, FLAG_INIT_EXT] {
            data.extend(value.to_ne_bytes());
        }
        data.extend(64u16.to_ne_bytes());
        data.extend(48u16.to_ne_bytes());
        data.extend(MAX_WRITE.to_ne_bytes());
        data.extend(1u32.to_ne_bytes());
        data.extend(0u32.to_ne_bytes());
        data.extend(FLAG2_HAS_RESEND.to_ne_bytes());
        data.resize(64, 0);
        self.send(id, 0, &[&data])?;
        fcntl(&*self.device, FcntlArg::F_SETFL(OFlag::O_NONBLOCK))?;
        Ok(())
    }

    /// Ask for everything that a previous process did not answer
    pub fn resend(&self) -> io::Result<()> {
        self.send(0, NOTIFY_RESEND, &[])
    }

    /// Returns nothing if there is no request at the moment
    pub fn receive(&self, buffer: &mut Vec<u8>) -> io::Result<Option<Request>> {
        buffer.resize(BUFFER_SIZE, 0);
        let size = match (&*self.device).read(buffer) {
            Ok(size) => size,
            Err(e) => {
                let error = Errno::from_raw(e.raw_os_error().unwrap_or_default());
                // ENOENT means that a request was interrupted before it was read
                if matches!(error, Errno::EAGAIN | Errno::EINTR | Errno::ENOENT) {
                    return Ok(None);
                }
                return Err(e);
            }
        };
        Ok(Some(parse(&buffer[..size])))
    }

    fn send(&self, id: u64, code: i32, parts: &[&[u8]]) -> io::Result<()> {
        let size = 16 + parts.iter().map(|part| part.len()).sum::<usize>();
        let mut header = [0u8; 16];
        header[..4].copy_from_slice(&(size as u32).to_ne_bytes());
        header[4..8].copy_from_slice(&code.to_ne_bytes());
        header[8..].copy_from_slice(&id.to_ne_bytes());
        let mut slices = vec![IoSlice::new(&header)];
        slices.extend(parts.iter().map(|part| IoSlice::new(part)));
        (&*self.device).write_vectored(&slices).map(|_| ())
    }

    /// The process that waits for an answer may be gone already, so errors do not matter
    pub fn reply(&self, id: u64, parts: &[&[u8]]) {
        if let Err(e) = self.send(id, 0, parts) {
            log::trace!("Unable to answer a request: {e}");
        }
    }

    pub fn error(&self, id: u64, error: Errno) {
        if let Err(e) = self.send(id, -(error as i32), &[]) {
            log::trace!("Unable to answer a request: {e}");
        }
    }

    fn attributes(&self, node: u64) -> [u8; 88] {
        let mut data = [0u8; 88];
        data[..8].copy_from_slice(&node.to_ne_bytes());
        let mode = if node == ROOT { MODE_DIRECTORY } else { MODE_FILE };
        for (i, value) in [mode, 1, self.uid, self.gid, 0, 4096].iter().enumerate() {
            data[60 + i * 4..][..4].copy_from_slice(&value.to_ne_bytes());
        }
        data
    }

    /// Nothing is cached, because controllers can be disconnected at any time
    pub fn reply_node(&self, id: u64, node: u64) {
        let mut entry = [0u8; 40];
        entry[..8].copy_from_slice(&node.to_ne_bytes());
        self.reply(id, &[&entry, &self.attributes(node)]);
    }

    pub fn reply_attributes(&self, id: u64, node: u64) {
        self.reply(id, &[&[0; 16], &self.attributes(node)]);
    }

    pub fn reply_open(&self, id: u64, handle: u64) {
        let flags = u64::from(OPEN_FLAGS).to_ne_bytes();
        self.reply(id, &[&handle.to_ne_bytes(), &flags]);
    }

    pub fn reply_write(&self, id: u64, size: usize) {
        self.reply(id, &[&(size as u64).to_ne_bytes()]);
    }

    pub fn reply_control(&self, id: u64, result: i32, data: &[u8]) {
        let mut header = [0u8; 16];
        header[..4].copy_from_slice(&result.to_ne_bytes());
        self.reply(id, &[&header, data]);
    }

    pub fn reply_poll(&self, id: u64, events: i16) {
        self.reply(id, &[&u64::from(events as u16).to_ne_bytes()]);
    }

    pub fn reply_statistics(&self, id: u64) {
        self.reply(id, &[&[0; 80]]);
    }

    /// Wake somebody who waits for a change
    pub fn wake(&self, wait: u64) {
        if let Err(e) = self.send(0, NOTIFY_POLL, &[&wait.to_ne_bytes()]) {
            log::trace!("Unable to wake {wait}: {e}");
        }
    }
}

fn parse(buffer: &[u8]) -> Request {
    let mut header = Reader(buffer);
    let (_, code, id, node) = (header.u32(), header.u32(), header.u64(), header.u64());
    let (_, _, pid) = (header.u32(), header.u32(), header.u32());
    let body = buffer.get(HEADER_SIZE..).unwrap_or_default();
    Request {
        id,
        node,
        pid,
        operation: parse_operation(code, body),
    }
}

fn parse_operation(code: u32, body: &[u8]) -> Operation {
    let mut reader = Reader(body);
    let data = |start: usize, size: u32| {
        let data = body.get(start..).unwrap_or_default();
        data[..data.len().min(size as usize)].to_vec()
    };
    match code {
        1 => Operation::Lookup {
            name: String::from_utf8_lossy(body).trim_end_matches('\0').to_string(),
        },
        // Changes of attributes are ignored
        3 | 4 => Operation::GetAttributes,
        14 => Operation::Open,
        15 => {
            let (handle, _, size) = (reader.u64(), reader.u64(), reader.u32());
            let (_, _, flags) = (reader.u32(), reader.u64(), reader.u32());
            Operation::Read {
                handle,
                size: size as usize,
                is_blocking: flags & nix::libc::O_NONBLOCK as u32 == 0,
            }
        }
        16 => {
            let (handle, _, size) = (reader.u64(), reader.u64(), reader.u32());
            Operation::Write {
                handle,
                data: data(40, size),
            }
        }
        39 => {
            let (handle, _, command) = (reader.u64(), reader.u32(), reader.u32());
            let (_, input_size, output_size) = (reader.u64(), reader.u32(), reader.u32());
            Operation::Control {
                handle,
                command,
                data: data(32, input_size),
                output_size: output_size as usize,
            }
        }
        40 => {
            let (handle, wait, flags) = (reader.u64(), reader.u64(), reader.u32());
            Operation::Poll {
                handle,
                wait: (flags & POLL_SCHEDULE_NOTIFY != 0).then_some(wait),
            }
        }
        18 => Operation::Release { handle: reader.u64() },
        36 => Operation::Interrupt { id: reader.u64() },
        17 => Operation::Statistics,
        // Flush, the end of a directory and the end of the connection
        25 | 29 | 38 => Operation::Trivial,
        2 | 42 => Operation::Silent,
        _ => Operation::Unknown,
    }
}
