//! Messages between the user interface and the broker. Every message is a line of text with
//! fields that are separated by tabs.

use std::{io, os::fd::BorrowedFd, os::fd::AsRawFd};

use nix::{
    errno::Errno,
    sys::socket::{recv, send, MsgFlags},
};

const MAX_SIZE: usize = 8192;

pub fn send_fields(socket: BorrowedFd, fields: &[&str]) -> nix::Result<()> {
    let clean = |field: &&str| field.replace(['\t', '\n'], " ");
    let line = fields.iter().map(clean).collect::<Vec<_>>().join("\t");
    let flags = MsgFlags::MSG_DONTWAIT | MsgFlags::MSG_NOSIGNAL;
    send(socket.as_raw_fd(), line.as_bytes(), flags).map(|_| ())
}

/// Returns nothing if there is no message, and an error if the other side has ended
pub fn receive_fields(socket: BorrowedFd) -> io::Result<Option<Vec<String>>> {
    let mut buffer = [0u8; MAX_SIZE];
    let size = match recv(socket.as_raw_fd(), &mut buffer, MsgFlags::MSG_DONTWAIT) {
        Ok(0) => return Err(io::ErrorKind::UnexpectedEof.into()),
        Ok(size) => size,
        Err(Errno::EAGAIN | Errno::EINTR) => return Ok(None),
        Err(e) => return Err(e.into()),
    };
    let line = String::from_utf8_lossy(&buffer[..size]);
    Ok(Some(line.split('\t').map(str::to_string).collect()))
}

pub fn flag(value: bool) -> &'static str {
    if value {
        "1"
    } else {
        "0"
    }
}
