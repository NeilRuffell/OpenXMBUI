//! The side of the user interface

use std::{
    collections::{HashMap, HashSet},
    io,
    os::fd::{AsFd, OwnedFd},
    path::Path,
    process::{Child, Command, Stdio},
    thread::sleep,
    time::{Duration, Instant},
};

use nix::{
    poll::{poll, PollFd, PollFlags, PollTimeout},
    sys::socket::{socketpair, AddressFamily, SockFlag, SockType},
};

use crate::{
    message::{flag, receive_fields, send_fields},
    router::Status,
};

const START_TIMEOUT_MSEC: u16 = 3000;
const STOP_TIMEOUT: Duration = Duration::from_secs(1);

#[derive(Clone, Debug, PartialEq)]
pub enum Event {
    /// Controllers were connected, disconnected, released or acquired
    Changed,
    /// Other programs started or stopped to read raw reports of the controllers
    ReadersChanged,
    Button {
        id: String,
        action: String,
        is_pressed: bool,
        is_cancelled: bool,
    },
}

pub struct Client {
    process: Child,
    socket: Option<OwnedFd>,
    holder: String,
    status: Vec<Status>,
    readers: Vec<String>,
    pressed: HashSet<(String, String)>,
    is_capturing: bool,
    is_locked: bool,
    released: HashMap<String, bool>,
}

impl Client {
    /// Start the given program, and wait until apps can be launched
    pub fn start(program: &Path, is_capturing: bool) -> io::Result<Self> {
        let kind = SockType::SeqPacket;
        let (socket, other) = socketpair(AddressFamily::Unix, kind, None, SockFlag::SOCK_CLOEXEC)?;
        let mut command = Command::new(program);
        let process = command.arg("supervise").stdin(Stdio::from(other)).spawn()?;
        // The command keeps the other end, which would hide that the program has ended
        drop(command);
        let mut client = Self {
            process,
            socket: Some(socket),
            holder: String::new(),
            status: vec![],
            readers: vec![],
            pressed: HashSet::new(),
            is_capturing,
            is_locked: false,
            released: HashMap::new(),
        };
        client.wait_until_ready()?;
        Ok(client)
    }

    fn wait_until_ready(&mut self) -> io::Result<()> {
        let Some(socket) = self.socket.as_ref() else {
            return Err(io::ErrorKind::NotConnected.into());
        };
        let mut fds = [PollFd::new(socket.as_fd(), PollFlags::POLLIN)];
        poll(&mut fds, PollTimeout::from(START_TIMEOUT_MSEC))?;
        let fields = receive_fields(socket.as_fd())?.unwrap_or_default();
        let [name, holder] = &fields[..] else {
            return Err(io::ErrorKind::TimedOut.into());
        };
        if name != "ready" {
            return Err(io::ErrorKind::InvalidData.into());
        }
        self.holder = holder.clone();
        Ok(())
    }

    /// Identifies the sandbox for the command that launches apps
    pub fn holder(&self) -> &str {
        &self.holder
    }

    pub fn status(&self) -> &[Status] {
        &self.status
    }

    pub fn readers(&self) -> &[String] {
        &self.readers
    }

    fn send(&self, fields: &[&str]) {
        let Some(socket) = self.socket.as_ref() else {
            return;
        };
        if let Err(e) = send_fields(socket.as_fd(), fields) {
            log::warn!("Unable to send a command to the controller broker: {e}");
        }
    }

    pub fn set_capturing(&mut self, is_capturing: bool) {
        self.is_capturing = is_capturing;
        self.send(&["capture", flag(is_capturing)]);
    }

    pub fn set_locked(&mut self, is_locked: bool) {
        self.is_locked = is_locked;
        self.send(&["lock", flag(is_locked)]);
    }

    /// Give a controller back to the desktop, or use it again
    pub fn set_released(&mut self, id: &str, is_released: bool) {
        self.released.insert(id.to_string(), is_released);
        self.send(&["release", id, flag(is_released)]);
    }

    /// Returns what happened since the last call. An error means that apps have no
    /// controllers anymore.
    pub fn take_events(&mut self) -> io::Result<Vec<Event>> {
        let mut events = vec![];
        while let Some(socket) = self.socket.as_ref() {
            let Some(fields) = receive_fields(socket.as_fd())? else {
                break;
            };
            self.handle(&fields, &mut events);
        }
        Ok(events)
    }

    fn handle(&mut self, fields: &[String], events: &mut Vec<Event>) {
        let words: Vec<&str> = fields.iter().map(String::as_str).collect();
        match words[..] {
            // There is a new broker, which does not know anything
            ["hello"] => {
                events.extend(self.cancel_pressed());
                self.send(&["capture", flag(self.is_capturing)]);
                self.send(&["lock", flag(self.is_locked)]);
                for (id, is_released) in &self.released {
                    self.send(&["release", id, flag(*is_released)]);
                }
            }
            ["status", ..] => {
                let controllers = words[1..].chunks_exact(4);
                self.status = controllers
                    .map(|c| Status {
                        id: c[0].to_string(),
                        name: c[1].to_string(),
                        is_virtual: c[2] == "1",
                        is_acquired: c[3] == "1",
                    })
                    .collect();
                events.push(Event::Changed);
            }
            ["readers", ..] => {
                self.readers = fields[1..].to_vec();
                events.push(Event::ReadersChanged);
            }
            ["button", id, action, is_pressed, is_cancelled] => {
                let is_pressed = is_pressed == "1";
                let key = (id.to_string(), action.to_string());
                if is_pressed {
                    self.pressed.insert(key);
                } else {
                    self.pressed.remove(&key);
                }
                events.push(Event::Button {
                    id: id.to_string(),
                    action: action.to_string(),
                    is_pressed,
                    is_cancelled: is_cancelled == "1",
                });
            }
            _ => log::warn!("Unknown message: {fields:?}"),
        }
    }

    /// Release everything that is pressed, because nobody will report it anymore
    pub fn cancel_pressed(&mut self) -> Vec<Event> {
        let pressed = std::mem::take(&mut self.pressed).into_iter();
        pressed
            .map(|(id, action)| Event::Button {
                id,
                action,
                is_pressed: false,
                is_cancelled: true,
            })
            .collect()
    }
}

impl Drop for Client {
    /// The program ends when the connection does. It may still have to stop apps.
    fn drop(&mut self) {
        self.socket = None;
        let start = Instant::now();
        while start.elapsed() < STOP_TIMEOUT {
            if !matches!(self.process.try_wait(), Ok(None)) {
                return;
            }
            sleep(Duration::from_millis(5));
        }
    }
}
