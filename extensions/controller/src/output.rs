//! Sends the output of apps to a controller. This happens in its own thread, because a
//! controller with a bad connection can take seconds to answer.

use std::{
    collections::HashMap,
    fs::File,
    io::{self, Write},
    os::fd::AsRawFd,
    sync::mpsc::{sync_channel, Receiver, SyncSender, TrySendError},
    thread,
};

use nix::{errno::Errno, libc};

use crate::{
    device::{codes::*, RawEvent},
    evdev::EVENT_SIZE,
    fuse::Connection,
    hidraw,
};

const QUEUE_SIZE: usize = 32;
const SET_EFFECT: libc::c_ulong = 0x4030_4580;
const EFFECT_SIZE: usize = 48;
const FF_RUMBLE: u16 = 0x50;
const FF_PERIODIC: u16 = 0x51;
const FF_CUSTOM: u16 = 0x5d;
const NO_EFFECT: i16 = -1;

pub enum Job {
    Report(Vec<u8>),
    Event { handle: u64, event: RawEvent },
    /// Create or change an effect, and answer the request with the given ID
    Effect { id: u64, handle: u64, data: Vec<u8>, output_size: usize },
    RemoveEffect { handle: u64, effect: i16 },
    Feature { id: u64, command: u32, data: Vec<u8>, output_size: usize },
    /// Forget the effects of an app
    Release { handle: u64 },
    /// Stop all vibration
    Stop,
}

/// Ends when it is dropped
pub struct OutputQueue {
    jobs: SyncSender<Job>,
}

impl OutputQueue {
    pub fn new(connection: Connection, raw: Option<&File>, evdev: &File) -> io::Result<Self> {
        let (jobs, receiver) = sync_channel(QUEUE_SIZE);
        let task = Task {
            connection,
            raw: raw.map(File::try_clone).transpose()?,
            evdev: evdev.try_clone()?,
            effects: HashMap::new(),
            stop_effect: NO_EFFECT,
        };
        let name = "controller-output".to_string();
        thread::Builder::new().name(name).spawn(move || task.run(receiver))?;
        Ok(Self { jobs })
    }

    /// Requests in jobs that do not fit are answered with an error
    pub fn push(&self, connection: &Connection, job: Job) {
        let Err(TrySendError::Full(job) | TrySendError::Disconnected(job)) = self.jobs.try_send(job) else {
            return;
        };
        log::debug!("The controller is too slow, so output was dropped");
        if let Job::Effect { id, .. } | Job::Feature { id, .. } = job {
            connection.error(id, Errno::EBUSY);
        }
    }
}

struct Task {
    connection: Connection,
    raw: Option<File>,
    evdev: File,
    /// The effects of every app. Some apps do not get to know the number.
    effects: HashMap<u64, Vec<i16>>,
    /// An effect without vibration
    stop_effect: i16,
}

impl Task {
    fn run(mut self, jobs: Receiver<Job>) {
        for job in jobs {
            self.handle(job);
        }
    }

    fn handle(&mut self, job: Job) {
        match job {
            Job::Report(data) => {
                let result = self.raw.as_mut().map(|raw| raw.write_all(&data));
                if let Some(Err(e)) = result {
                    log::debug!("Unable to send a report: {e}");
                }
            }
            Job::Event { handle, event } => self.send_event(handle, event),
            Job::Effect { id, handle, mut data, output_size } => {
                let effects = self.effects.entry(handle).or_default().clone();
                let last = effects.last().copied().filter(|_| output_size == 0);
                match self.upload(last.unwrap_or(NO_EFFECT), &mut data) {
                    Ok(effect) => {
                        if !effects.contains(&effect) {
                            self.effects.entry(handle).or_default().push(effect);
                        }
                        self.connection.reply_control(id, 0, &data[..output_size]);
                    }
                    Err(e) => self.connection.error(id, e),
                }
            }
            Job::RemoveEffect { handle, effect } => {
                let effects = self.effects.entry(handle).or_default();
                if let Some(place) = effects.iter().position(|other| *other == effect) {
                    effects.remove(place);
                    self.remove_effect(effect);
                }
            }
            Job::Feature { id, command, mut data, output_size } => {
                let Some(raw) = self.raw.as_ref() else {
                    return self.connection.error(id, Errno::ENODEV);
                };
                match hidraw::control(raw, command, &mut data) {
                    Ok(result) => {
                        let size = output_size.min(data.len());
                        self.connection.reply_control(id, result, &data[..size]);
                    }
                    Err(e) => self.connection.error(id, e),
                }
            }
            Job::Release { handle } => {
                for effect in self.effects.remove(&handle).unwrap_or_default() {
                    self.remove_effect(effect);
                }
            }
            Job::Stop => self.stop(),
        }
    }

    fn send_event(&mut self, handle: u64, event: RawEvent) {
        let mut event = event;
        // Apps do not know the number of their effect, so they use an invalid one
        if event.kind == EV_FF && event.code as i16 == NO_EFFECT {
            let Some(effect) = self.effects.get(&handle).and_then(|effects| effects.last()) else {
                return;
            };
            event.code = *effect as u16;
        }
        self.write_event(event);
    }

    fn write_event(&mut self, event: RawEvent) {
        let mut data = [0u8; EVENT_SIZE];
        let fields = &mut data[EVENT_SIZE - 8..];
        fields[..2].copy_from_slice(&event.kind.to_ne_bytes());
        fields[2..4].copy_from_slice(&event.code.to_ne_bytes());
        fields[4..].copy_from_slice(&event.value.to_ne_bytes());
        if let Err(e) = self.evdev.write_all(&data) {
            log::debug!("Unable to send an event: {e}");
        }
    }

    /// Returns the number of the effect
    fn upload(&self, last: i16, data: &mut Vec<u8>) -> nix::Result<i16> {
        // The structure is shorter in 32-bit apps, but only the pointer at the end differs
        data.resize(EFFECT_SIZE, 0);
        let field = |i: usize| u16::from_ne_bytes([data[i], data[i + 1]]);
        // This would need memory of the app
        if field(0) == FF_PERIODIC && field(16) == FF_CUSTOM {
            return Err(Errno::EINVAL);
        }
        if field(2) as i16 == NO_EFFECT {
            data[2..4].copy_from_slice(&last.to_ne_bytes());
        }
        // SAFETY: The buffer has the size of the structure
        let result = unsafe { libc::ioctl(self.evdev.as_raw_fd(), SET_EFFECT, data.as_mut_ptr()) };
        Errno::result(result)?;
        Ok(i16::from_ne_bytes([data[2], data[3]]))
    }

    fn remove_effect(&self, effect: i16) {
        const REMOVE_EFFECT: libc::c_ulong = 0x4004_4581;
        // SAFETY: This request has a number instead of a pointer
        unsafe { libc::ioctl(self.evdev.as_raw_fd(), REMOVE_EFFECT, i32::from(effect)) };
    }

    /// The driver knows how to stop the motors, even if an app started them with a report
    fn stop(&mut self) {
        let effects: Vec<i16> = self.effects.values().flatten().copied().collect();
        for effect in effects {
            self.write_event(RawEvent::new(EV_FF, effect as u16, 0));
        }
        let mut data = vec![0u8; EFFECT_SIZE];
        data[..2].copy_from_slice(&FF_RUMBLE.to_ne_bytes());
        data[2..4].copy_from_slice(&NO_EFFECT.to_ne_bytes());
        let Ok(effect) = self.upload(self.stop_effect, &mut data) else {
            return;
        };
        self.stop_effect = effect;
        self.write_event(RawEvent::new(EV_FF, effect as u16, 1));
    }
}
