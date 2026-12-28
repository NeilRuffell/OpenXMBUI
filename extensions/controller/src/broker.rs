//! Owns the controllers and answers the requests of apps. Everything happens in one thread
//! that never waits for an app, the user interface or a controller.

use std::{
    collections::{BTreeMap, HashMap, VecDeque},
    fs::{self, File},
    io::{self, Read},
    os::fd::{AsFd, AsRawFd, OwnedFd},
    path::Path,
    rc::Rc,
    sync::{
        atomic::Ordering,
        mpsc::{channel, Receiver, Sender},
    },
    thread,
    time::Duration,
};

use nix::{
    errno::Errno,
    libc,
    poll::{poll, PollFd, PollFlags, PollTimeout},
    sys::{
        inotify::{AddWatchFlags, InitFlags, Inotify},
        socket::{send, MsgFlags},
    },
    time::{clock_gettime, ClockId},
};

use crate::{
    device::{codes::*, DeviceInfo, RawEvent},
    evdev::{self, EvdevDevice, EVENT_SIZE},
    fuse::{Connection, Operation, Request, ROOT},
    hidraw::{self, Control, MAX_REPORT_SIZE},
    message::{flag, receive_fields, send_fields},
    output::{Job, OutputQueue},
    report::ReportFilter,
    requests,
    router::{Output, Router},
    session::LoginSession,
    shared::Shared,
    uinput::{self, Change, VirtualDevice},
};

const SYSFS: &str = "/sys/class/input";
const IDLE_TIMEOUT_MSEC: u16 = 200;
const BUSY_TIMEOUT_MSEC: u16 = 20;
const CHECK_INTERVAL: Duration = Duration::from_millis(500);
const RESCAN_INTERVAL: Duration = Duration::from_secs(3);
const READERS_INTERVAL: Duration = Duration::from_secs(10);
/// How long an app waits for a controller that was just connected
const LOOKUP_TIMEOUT: Duration = Duration::from_secs(1);
/// How long to wait for all devices of a controller
const READY_TIMEOUT: Duration = Duration::from_secs(2);
/// Requests that are answered before input is read again
const MAX_REQUESTS: usize = 64;
const MAX_REPORTS: usize = 64;
const MAX_EVENTS: usize = 512;
/// Size of an event in 32-bit apps
const SHORT_EVENT_SIZE: usize = 16;

const KIND_RAW: u64 = 1 << 20;
const KIND_EVENT: u64 = 2 << 20;
/// The file that creates virtual devices
const UINPUT: u64 = 4 << 20;
/// Returns the number of a file, for example of "event5"
fn parse_node(name: &str) -> Option<u64> {
    if name == "uinput" {
        return Some(UINPUT);
    }
    let (kind, number) = match name.strip_prefix("hidraw") {
        Some(number) => (KIND_RAW, number),
        None => (KIND_EVENT, name.strip_prefix("event")?),
    };
    let number: u16 = number.parse().ok()?;
    Some(kind | u64::from(number))
}

fn node_name(node: u64) -> String {
    let number = node & (KIND_RAW - 1);
    let kind = if node & KIND_RAW != 0 { "hidraw" } else { "event" };
    format!("{kind}{number}")
}

/// The files of a controller, which are closed while another user is active
struct Files {
    evdev: EvdevDevice,
    raw: Option<File>,
    output: OutputQueue,
    is_grabbed: bool,
}

struct Pad {
    info: DeviceInfo,
    raw_name: Option<String>,
    files: Option<Files>,
    was_open: bool,
    /// The last report that an app sent while it had no input
    held_output: Option<Vec<u8>>,
}

/// An open file of an app
struct Client {
    node: u64,
    reports: VecDeque<Rc<[u8]>>,
    events: VecDeque<(Duration, RawEvent)>,
    readers: VecDeque<Reader>,
    waits: Vec<u64>,
    clock: ClockId,
    is_short: Option<bool>,
    is_gone: bool,
    /// Whether other apps do not receive events of this device
    is_grabbing: bool,
}

struct Reader {
    id: u64,
    pid: u32,
    size: usize,
}

impl Client {
    fn new(node: u64) -> Self {
        Self {
            node,
            reports: VecDeque::new(),
            events: VecDeque::new(),
            readers: VecDeque::new(),
            waits: vec![],
            clock: ClockId::CLOCK_REALTIME,
            is_short: None,
            is_gone: false,
            is_grabbing: false,
        }
    }

    fn is_empty(&self) -> bool {
        self.reports.is_empty() && self.events.is_empty()
    }

    fn event_size(&mut self, pid: u32) -> usize {
        let is_short = *self.is_short.get_or_insert_with(|| is_32bit(pid));
        if is_short {
            SHORT_EVENT_SIZE
        } else {
            EVENT_SIZE
        }
    }

    /// Returns the data for a read, which has to be possible
    fn take(&mut self, pid: u32, size: usize) -> Vec<u8> {
        if let Some(report) = self.reports.pop_front() {
            return report[..size.min(report.len())].to_vec();
        }
        let event_size = self.event_size(pid);
        let offset = now_of(self.clock).saturating_sub(now());
        let count = self.events.len().min(size / event_size);
        let mut data = Vec::with_capacity(count * event_size);
        for (time, event) in self.events.drain(..count) {
            let time = time + offset;
            if event_size == SHORT_EVENT_SIZE {
                data.extend((time.as_secs() as u32).to_ne_bytes());
                data.extend(time.subsec_micros().to_ne_bytes());
            } else {
                data.extend(time.as_secs().to_ne_bytes());
                data.extend(u64::from(time.subsec_micros()).to_ne_bytes());
            }
            data.extend(event.kind.to_ne_bytes());
            data.extend(event.code.to_ne_bytes());
            data.extend(event.value.to_ne_bytes());
        }
        data
    }

    /// Give new input to everybody who waits for it
    fn wake(&mut self, connection: &Connection) {
        while !self.is_empty() {
            let Some(reader) = self.readers.pop_front() else {
                break;
            };
            let data = self.take(reader.pid, reader.size);
            connection.reply(reader.id, &[&data]);
        }
        if !self.is_empty() || self.is_gone {
            self.waits.drain(..).for_each(|wait| connection.wake(wait));
        }
    }

    fn close(&mut self, connection: &Connection) {
        self.is_gone = true;
        self.reports.clear();
        self.events.clear();
        for reader in self.readers.drain(..) {
            connection.error(reader.id, Errno::ENODEV);
        }
        self.wake(connection);
    }
}

pub struct Broker {
    shared: &'static Shared,
    control: OwnedFd,
    holder: OwnedFd,
    connection: Connection,
    /// Devices that apps have created
    devices: &'static mut [VirtualDevice],
    session: LoginSession,
    inotify: Inotify,
    router: Router,
    pads: BTreeMap<String, Pad>,
    clients: HashMap<u64, Client>,
    /// Files with a lower number were opened before a restart
    first_handle: u64,
    /// Requests for files of controllers that are not ready yet
    lookups: Vec<(u64, u64, Duration)>,
    /// When the controllers were seen for the first time
    found_at: HashMap<String, Duration>,
    /// Whether apps had input from the virtual devices
    were_open: [bool; uinput::MAX_DEVICES],
    is_active: bool,
    is_status_sent: bool,
    is_output_lost: bool,
    checked_at: Duration,
    scanned_at: Duration,
    readers: (Sender<Vec<String>>, Receiver<Vec<String>>),
    readers_at: Duration,
    last_readers: Vec<String>,
}

impl Broker {
    pub fn new(
        shared: &'static Shared,
        control: OwnedFd,
        holder: OwnedFd,
        connection: Connection,
    ) -> io::Result<Self> {
        let inotify = Inotify::init(InitFlags::IN_CLOEXEC | InitFlags::IN_NONBLOCK)?;
        // The permissions of a device are set after it was created
        let flags = AddWatchFlags::IN_CREATE | AddWatchFlags::IN_DELETE | AddWatchFlags::IN_ATTRIB;
        for path in ["/dev", "/dev/input"] {
            if let Err(e) = inotify.add_watch(path, flags) {
                log::warn!("Unable to watch {path}: {e}");
            }
        }
        let mut router = Router::new(shared.is_capturing.load(Ordering::Relaxed));
        router.set_locked(shared.is_locked.load(Ordering::Relaxed));
        // SAFETY: This is the only broker
        let devices = unsafe { shared.devices() };
        for device in devices.iter().filter(|device| device.is_created()) {
            router.connect(device.info(), device.ranges(), &device.state(), None);
        }
        Ok(Self {
            control,
            holder,
            devices,
            connection,
            session: LoginSession::from_env(),
            inotify,
            router,
            pads: BTreeMap::new(),
            clients: HashMap::new(),
            first_handle: shared.last_handle.load(Ordering::Relaxed) + 1,
            lookups: vec![],
            found_at: HashMap::new(),
            were_open: [false; uinput::MAX_DEVICES],
            is_active: true,
            is_status_sent: false,
            // The user interface has to forget what was pressed before a restart
            is_output_lost: true,
            checked_at: Duration::ZERO,
            scanned_at: Duration::ZERO,
            readers: channel(),
            readers_at: Duration::ZERO,
            last_readers: vec![],
            shared,
        })
    }

    /// Continue with the files that apps have opened already
    pub fn take_over(&self) -> io::Result<()> {
        self.connection.resend()?;
        let last = self.shared.last_poll.load(Ordering::Relaxed);
        (1..=last).for_each(|wait| self.connection.wake(wait));
        Ok(())
    }

    /// Returns after the user interface has ended
    pub fn run(mut self) -> io::Result<()> {
        let mut buffer = vec![];
        loop {
            let ready = self.wait();
            let now = now();
            self.shared.heartbeat.fetch_add(1, Ordering::Relaxed);
            if !self.receive_commands()? {
                return Ok(());
            }
            self.check(now);
            for id in ready {
                self.read_pad(&id, now);
            }
            self.router.tick(now);
            self.forward(now);
            for _ in 0..MAX_REQUESTS {
                let Some(request) = self.connection.receive(&mut buffer)? else {
                    break;
                };
                self.handle_request(request, now);
            }
            self.finish_lookups(now);
            self.publish();
        }
    }

    /// Returns the controllers that have input
    fn wait(&self) -> Vec<String> {
        let is_busy = !self.lookups.is_empty();
        let timeout = if is_busy { BUSY_TIMEOUT_MSEC } else { IDLE_TIMEOUT_MSEC };
        let mut fds = vec![
            PollFd::new(self.control.as_fd(), PollFlags::POLLIN),
            PollFd::new(self.connection.fd(), PollFlags::POLLIN),
            PollFd::new(self.inotify.as_fd(), PollFlags::POLLIN),
        ];
        let first = fds.len();
        let mut ids = vec![];
        for (id, pad) in &self.pads {
            let Some(files) = pad.files.as_ref() else {
                continue;
            };
            for file in std::iter::once(files.evdev.file()).chain(files.raw.as_ref()) {
                fds.push(PollFd::new(file.as_fd(), PollFlags::POLLIN));
                ids.push(id);
            }
        }
        if poll(&mut fds, PollTimeout::from(timeout)).is_err() {
            return vec![];
        }
        let is_ready = |fd: &PollFd| fd.any().unwrap_or_default();
        let ready = fds[first..].iter().zip(ids).filter(|(fd, _)| is_ready(fd));
        let mut ready: Vec<String> = ready.map(|(_, id)| id.clone()).collect();
        ready.dedup();
        ready
    }

    fn receive_commands(&mut self) -> io::Result<bool> {
        loop {
            let fields = match receive_fields(self.control.as_fd()) {
                Ok(Some(fields)) => fields,
                Ok(None) => return Ok(true),
                Err(e) if e.kind() == io::ErrorKind::UnexpectedEof => return Ok(false),
                Err(e) => return Err(e),
            };
            let fields: Vec<&str> = fields.iter().map(String::as_str).collect();
            match fields[..] {
                ["capture", value] => {
                    self.shared.is_capturing.store(value == "1", Ordering::Relaxed);
                    self.router.set_capturing(value == "1");
                }
                ["lock", value] => {
                    self.shared.is_locked.store(value == "1", Ordering::Relaxed);
                    self.router.set_locked(value == "1" || !self.is_active);
                }
                ["release", id, value] => self.router.set_released(id, value == "1"),
                _ => log::warn!("Unknown command: {fields:?}"),
            }
        }
    }

    fn check(&mut self, now: Duration) {
        let is_changed = self.inotify.read_events().is_ok();
        if now >= self.checked_at + CHECK_INTERVAL {
            self.checked_at = now;
            self.set_active(self.session.is_active());
            self.check_readers(now);
        }
        if is_changed || now >= self.scanned_at + RESCAN_INTERVAL {
            self.rescan(now);
        }
        self.update_grabs();
    }

    /// Another user must be able to use the controllers after a switch
    fn set_active(&mut self, is_active: bool) {
        if self.is_active == is_active {
            return;
        }
        self.is_active = is_active;
        let is_locked = self.shared.is_locked.load(Ordering::Relaxed);
        self.router.set_locked(is_locked || !is_active);
        if !is_active {
            self.pads.values_mut().for_each(|pad| pad.files = None);
        }
        self.scanned_at = Duration::ZERO;
    }

    /// Find controllers that were connected or disconnected
    fn rescan(&mut self, now: Duration) {
        self.scanned_at = now;
        let found = evdev::scan(Path::new(SYSFS));
        let missing = self.pads.iter().filter(|(_, pad)| !found.contains(&pad.info));
        let missing: Vec<String> = missing.map(|(id, _)| id.clone()).collect();
        for id in missing {
            self.remove(&id);
        }
        if !self.is_active {
            return;
        }
        self.found_at.retain(|id, _| found.iter().any(|info| info.id == *id));
        for info in found {
            let is_open = self.pads.get(&info.id).is_some_and(|pad| pad.files.is_some());
            if is_open {
                continue;
            }
            // The permissions are set a moment after the device appears
            let found_at = *self.found_at.entry(info.id.clone()).or_insert(now);
            let is_late = now > found_at + READY_TIMEOUT;
            if let Err(e) = self.add(&info, is_late) {
                log::debug!("Unable to open controller {}: {e}", info.id);
            }
        }
    }

    /// Without the raw device, apps can not use all features. It is only left out if it is
    /// late, because it may appear after the other one.
    fn add(&mut self, info: &DeviceInfo, is_late: bool) -> io::Result<()> {
        let evdev = EvdevDevice::open(&info.id)?;
        let filter = ReportFilter::new(info.vendor, info.product);
        let raw_name = hidraw::find(Path::new(SYSFS), &info.id).filter(|_| filter.is_some());
        let raw = raw_name.as_deref().map(hidraw::open).transpose();
        let raw = if is_late { raw.unwrap_or_default() } else { raw? };
        if filter.is_some() && raw.is_none() && !is_late {
            return Err(io::Error::other("The raw device is not ready"));
        }
        let raw_name = raw_name.filter(|_| raw.is_some());
        let output = OutputQueue::new(self.connection.clone(), raw.as_ref(), evdev.file())?;
        let state = evdev.state()?;
        self.router.connect(info.clone(), evdev.axes(), &state, filter);
        log::info!("Controller connected: {} ({}, {raw_name:?})", info.name, info.id);
        let files = Files {
            evdev,
            raw,
            output,
            is_grabbed: false,
        };
        let pad = Pad {
            info: info.clone(),
            raw_name,
            files: Some(files),
            was_open: false,
            held_output: None,
        };
        self.pads.insert(info.id.clone(), pad);
        self.readers_at = Duration::ZERO;
        Ok(())
    }

    fn remove(&mut self, id: &str) {
        let Some(pad) = self.pads.remove(id) else {
            return;
        };
        log::info!("Controller disconnected: {} ({id})", pad.info.name);
        self.router.disconnect(id);
        for client in self.clients.values_mut() {
            if pad.has_node(client.node) {
                client.close(&self.connection);
            }
        }
    }

    /// Only acquired controllers are taken from the desktop
    fn update_grabs(&mut self) {
        for (id, pad) in &mut self.pads {
            let Some(files) = pad.files.as_mut() else {
                continue;
            };
            let is_wanted = self.router.is_acquired(id);
            if files.is_grabbed == is_wanted {
                continue;
            }
            match files.evdev.grab(is_wanted) {
                Ok(()) => {
                    files.is_grabbed = is_wanted;
                    self.is_status_sent = false;
                }
                Err(e) => log::debug!("Unable to change the access to {id}: {e}"),
            }
        }
    }

    fn read_pad(&mut self, id: &str, now: Duration) {
        if let Err(e) = self.try_read_pad(id, now) {
            log::debug!("Unable to read controller {id}: {e}");
            self.remove(id);
        }
    }

    fn try_read_pad(&mut self, id: &str, now: Duration) -> io::Result<()> {
        let Some(pad) = self.pads.get_mut(id) else {
            return Ok(());
        };
        let Some(files) = pad.files.as_mut() else {
            return Ok(());
        };
        for event in files.evdev.read()? {
            self.router.handle_event(id, event, now);
        }
        let node = pad.raw_name.as_deref().and_then(parse_node);
        let (Some(raw), Some(node)) = (files.raw.as_mut(), node) else {
            return Ok(());
        };
        let mut report = [0u8; MAX_REPORT_SIZE];
        for _ in 0..MAX_REPORTS {
            let size = match raw.read(&mut report) {
                Ok(0) => return Err(io::ErrorKind::UnexpectedEof.into()),
                Ok(size) => size,
                Err(e) if e.kind() == io::ErrorKind::WouldBlock => return Ok(()),
                Err(e) => return Err(e),
            };
            if !self.router.handle_report(id, &mut report[..size], now) {
                continue;
            }
            let report: Rc<[u8]> = report[..size].into();
            for client in self.clients.values_mut().filter(|c| c.node == node) {
                if client.reports.len() >= MAX_REPORTS {
                    client.reports.pop_front();
                }
                client.reports.push_back(report.clone());
                client.wake(&self.connection);
            }
        }
        Ok(())
    }

    /// Send events to apps, and stop vibration if they have no input anymore
    fn forward(&mut self, now: Duration) {
        for (id, events) in self.router.take_packets() {
            let Some(node) = parse_node(&id) else {
                continue;
            };
            let is_grabbed = self.clients.values().any(|c| c.node == node && c.is_grabbing);
            for client in self.clients.values_mut().filter(|c| c.node == node) {
                if is_grabbed && !client.is_grabbing {
                    continue;
                }
                client.events.extend(events.iter().map(|event| (now, *event)));
                if client.events.len() > MAX_EVENTS {
                    client.events.clear();
                    let dropped = [SYN_DROPPED, SYN_REPORT].map(|code| RawEvent::new(EV_SYN, code, 0));
                    client.events.extend(dropped.map(|event| (now, event)));
                }
                client.wake(&self.connection);
            }
        }
        for (id, pad) in &mut self.pads {
            let is_open = self.router.is_open(id);
            if pad.was_open == is_open {
                continue;
            }
            pad.was_open = is_open;
            let Some(files) = pad.files.as_ref() else {
                continue;
            };
            let job = match pad.held_output.take() {
                Some(report) if is_open => Job::Report(report),
                _ if is_open => continue,
                _ => Job::Stop,
            };
            files.output.push(&self.connection, job);
        }
        self.stop_effects(now);
    }

    fn find_pad(&self, node: u64) -> Option<&Pad> {
        self.pads.values().find(|pad| pad.has_node(node))
    }

    /// Returns the files of the controller that an open file belongs to
    fn find_files(&self, node: u64) -> Option<&Files> {
        self.find_pad(node)?.files.as_ref()
    }

    /// Whether something is behind the name of a file
    fn exists(&self, node: u64) -> bool {
        node == UINPUT || self.find_device(node).is_some() || self.find_pad(node).is_some()
    }

    /// Returns the virtual device that an event node belongs to
    fn find_device(&self, node: u64) -> Option<usize> {
        let is_same = |device: &VirtualDevice| {
            device.is_created() && node == KIND_EVENT | u64::from(device.number)
        };
        self.devices.iter().position(is_same)
    }

    /// Returns an open file. Those from before a restart are not known yet.
    fn client(&mut self, handle: u64) -> Option<&mut Client> {
        let node = handle >> 32;
        let is_adopted = handle & 0xffff_ffff < self.first_handle && !self.clients.contains_key(&handle);
        if is_adopted {
            let mut client = Client::new(node);
            client.is_gone = !self.exists(node);
            self.clients.insert(handle, client);
        }
        self.clients.get_mut(&handle)
    }

    fn handle_request(&mut self, request: Request, now: Duration) {
        let connection = self.connection.clone();
        let Request { id, node, pid, operation } = request;
        match operation {
            Operation::Lookup { name } => {
                let Some(node) = parse_node(&name).filter(|_| self.is_active) else {
                    return connection.error(id, Errno::ENOENT);
                };
                self.lookups.push((id, node, now + LOOKUP_TIMEOUT));
            }
            Operation::GetAttributes => connection.reply_attributes(id, node),
            Operation::Open if node == ROOT => connection.error(id, Errno::EISDIR),
            Operation::Open => {
                if !self.exists(node) {
                    return connection.error(id, Errno::ENODEV);
                }
                let number = self.shared.last_handle.fetch_add(1, Ordering::Relaxed) + 1;
                let handle = node << 32 | number & 0xffff_ffff;
                self.clients.insert(handle, Client::new(node));
                connection.reply_open(id, handle);
            }
            Operation::Read { handle, size, is_blocking } => {
                let Some(client) = self.client(handle) else {
                    return connection.error(id, Errno::EBADF);
                };
                if client.is_gone {
                    return connection.error(id, Errno::ENODEV);
                }
                if client.node & KIND_RAW == 0 && size < client.event_size(pid) {
                    return connection.error(id, Errno::EINVAL);
                }
                if !client.is_empty() {
                    let data = client.take(pid, size);
                    return connection.reply(id, &[&data]);
                }
                if !is_blocking {
                    return connection.error(id, Errno::EAGAIN);
                }
                client.readers.push_back(Reader { id, pid, size });
            }
            Operation::Write { handle, data } => self.handle_write(id, pid, handle, data, now),
            Operation::Control { handle, command, data, output_size } => {
                self.handle_control(id, handle, command, data, output_size, now)
            }
            Operation::Poll { handle, wait } => {
                if let Some(wait) = wait {
                    self.shared.last_poll.fetch_max(wait, Ordering::Relaxed);
                }
                let Some(client) = self.client(handle) else {
                    return connection.reply_poll(id, libc::POLLERR);
                };
                if client.is_gone {
                    return connection.reply_poll(id, libc::POLLERR | libc::POLLHUP);
                }
                if let Some(wait) = wait.filter(|wait| !client.waits.contains(wait)) {
                    client.waits.push(wait);
                }
                let input = if client.is_empty() { 0 } else { libc::POLLIN | libc::POLLRDNORM };
                connection.reply_poll(id, input | libc::POLLOUT | libc::POLLWRNORM);
            }
            Operation::Release { handle } => {
                self.clients.remove(&handle);
                self.release_devices(handle, now);
                if let Some(files) = self.find_files(handle >> 32) {
                    files.output.push(&connection, Job::Release { handle });
                }
                connection.reply(id, &[]);
            }
            Operation::Interrupt { id } => {
                for client in self.clients.values_mut() {
                    client.readers.retain(|reader| reader.id != id);
                }
                connection.error(id, Errno::EINTR);
            }
            Operation::Trivial => connection.reply(id, &[]),
            Operation::Statistics => connection.reply_statistics(id),
            Operation::Silent => (),
            Operation::Unknown => connection.error(id, Errno::ENOSYS),
        }
    }

    /// Answer requests for files that exist now, or that will not exist
    fn finish_lookups(&mut self, now: Duration) {
        if self.lookups.is_empty() {
            return;
        }
        if self.lookups.iter().any(|(_, node, _)| !self.exists(*node)) {
            self.rescan(now);
            self.update_grabs();
        }
        for (id, node, deadline) in std::mem::take(&mut self.lookups) {
            if self.exists(node) {
                self.connection.reply_node(id, node);
            } else if now < deadline && is_expected(node) {
                self.lookups.push((id, node, deadline));
            } else {
                self.connection.error(id, Errno::ENOENT);
            }
        }
    }

    fn handle_write(&mut self, id: u64, pid: u32, handle: u64, data: Vec<u8>, now: Duration) {
        let connection = self.connection.clone();
        let Some(client) = self.client(handle).filter(|client| !client.is_gone) else {
            return connection.error(id, Errno::ENODEV);
        };
        let node = client.node;
        let event_size = client.event_size(pid);
        connection.reply_write(id, data.len());
        if node == UINPUT {
            return self.handle_device_input(handle, &data, event_size, now);
        }
        if let Some(place) = self.find_device(node) {
            return self.handle_device_output(place, &data, event_size, now);
        }
        if node & KIND_RAW != 0 {
            return self.send_report(node, data);
        }

        let is_open = self.find_pad(node).is_some_and(|pad| pad.was_open);
        let Some(files) = self.find_files(node) else {
            return;
        };
        for bytes in data.chunks_exact(event_size) {
            let event = evdev::parse_event(bytes);
            let is_output = [EV_FF, EV_LED].contains(&event.kind);
            if is_output && (is_open || event.value == 0) {
                files.output.push(&connection, Job::Event { handle, event });
            }
        }
    }

    /// While an app has no input, the last report is kept for later
    fn send_report(&mut self, node: u64, data: Vec<u8>) {
        let connection = &self.connection;
        let Some(pad) = self.pads.values_mut().find(|pad| pad.has_node(node)) else {
            return;
        };
        if !pad.was_open {
            pad.held_output = Some(data);
            return;
        }
        if let Some(files) = pad.files.as_ref() {
            files.output.push(connection, Job::Report(data));
        }
    }

    fn handle_control(
        &mut self,
        id: u64,
        handle: u64,
        command: u32,
        data: Vec<u8>,
        output_size: usize,
        now: Duration,
    ) {
        let connection = self.connection.clone();
        let Some(client) = self.client(handle).filter(|client| !client.is_gone) else {
            return connection.error(id, Errno::ENODEV);
        };
        let node = client.node;
        if node & KIND_EVENT != 0 && command & 0xffff == 0x45a0 {
            let clock = data.first_chunk().map(|bytes| i32::from_ne_bytes(*bytes));
            client.clock = ClockId::from_raw(clock.unwrap_or_default());
            return connection.reply_control(id, 0, &[]);
        }
        if command == requests::NUMBER_COMMAND && data.len() == 8 {
            let number = |i: usize| u32::from_ne_bytes([data[i], data[i + 1], data[i + 2], data[i + 3]]);
            return match self.handle_number(handle, number(0), number(4), now) {
                Ok(()) => connection.reply_control(id, 0, &[]),
                Err(e) => connection.error(id, e),
            };
        }
        let size = (command >> 16 & 0x3fff) as usize;
        let mut buffer = data;
        buffer.resize(size.max(output_size).max(buffer.len()), 0);
        if node == UINPUT {
            return match self.create_device(handle, command, &mut buffer) {
                Ok(result) => connection.reply_control(id, result, &buffer[..output_size]),
                Err(e) => connection.error(id, e),
            };
        }
        if let Some(place) = self.find_device(node) {
            return match self.query_device(place, handle, command, &mut buffer, now) {
                Ok(result) => connection.reply_control(id, result, &buffer[..output_size]),
                Err(e) => connection.error(id, e),
            };
        }
        let Some(pad) = self.find_pad(node) else {
            return connection.error(id, Errno::ENODEV);
        };
        let Some(files) = pad.files.as_ref() else {
            return connection.error(id, Errno::ENODEV);
        };
        if node & KIND_EVENT != 0 {
            return self.handle_event_control(id, handle, files, command, buffer, output_size);
        }

        let Some(raw) = files.raw.as_ref() else {
            return connection.error(id, Errno::ENODEV);
        };
        match hidraw::classify(command) {
            Control::Query => match hidraw::control(raw, command, &mut buffer) {
                Ok(result) => connection.reply_control(id, result, &buffer[..output_size]),
                Err(e) => connection.error(id, e),
            },
            Control::Feature => {
                let job = Job::Feature { id, command, data: buffer, output_size };
                files.output.push(&connection, job);
            }
            Control::Output => {
                connection.reply_control(id, size as i32, &buffer[..output_size]);
                self.send_report(node, buffer);
            }
            Control::Forbidden => connection.error(id, Errno::EINVAL),
        }
    }

    fn handle_event_control(
        &self,
        id: u64,
        handle: u64,
        files: &Files,
        command: u32,
        mut buffer: Vec<u8>,
        output_size: usize,
    ) {
        let connection = &self.connection;
        if command == requests::EFFECT_COMMAND {
            let job = Job::Effect { id, handle, data: buffer, output_size };
            return files.output.push(connection, job);
        }
        let number = command & 0xff;
        let pad_id = node_name(handle >> 32);
        match (command >> 8 & 0xff == u32::from(b'E'), number) {
            (true, 0x18) => {
                self.fill_keys(&pad_id, &mut buffer);
                connection.reply_control(id, output_size as i32, &buffer[..output_size]);
            }
            (true, 0x80) => {
                let job = Job::Effect { id, handle, data: buffer, output_size: 0 };
                files.output.push(connection, job);
            }
            (true, 0x01..=0x03 | 0x06..=0x09 | 0x19..=0x1b | 0x20..=0x7f | 0x84) => {
                let result = match evdev::control(files.evdev.file(), command, &mut buffer) {
                    Ok(result) => result,
                    Err(e) => return connection.error(id, e),
                };
                let axis = (number as u16).checked_sub(0x40);
                let value = axis.and_then(|code| self.router.app_axis(&pad_id, code));
                if let (Some(value), true) = (value, buffer.len() >= 4) {
                    buffer[..4].copy_from_slice(&value.to_ne_bytes());
                }
                connection.reply_control(id, result, &buffer[..output_size]);
            }
            _ => connection.error(id, Errno::EINVAL),
        }
    }

    fn fill_keys(&self, id: &str, buffer: &mut [u8]) {
        buffer.fill(0);
        for code in self.router.app_keys(id) {
            if let Some(byte) = buffer.get_mut(code as usize / 8) {
                *byte |= 1 << (code % 8);
            }
        }
    }

    /// Handle a command with a number in place of a pointer, see [requests]
    fn handle_number(&mut self, handle: u64, command: u32, value: u32, now: Duration) -> Result<(), Errno> {
        let node = handle >> 32;
        if node == UINPUT {
            return self.prepare_device(handle)?.set_bit(command & 0xff, value);
        }
        if node & KIND_EVENT == 0 {
            return Err(Errno::EINVAL);
        }
        if command == requests::GRAB {
            let mut others = self.clients.iter().filter(|(other, _)| **other != handle);
            if value != 0 && others.any(|(_, client)| client.node == node && client.is_grabbing) {
                return Err(Errno::EBUSY);
            }
            let client = self.client(handle).ok_or(Errno::EBADF)?;
            client.is_grabbing = value != 0;
            return Ok(());
        }
        if command != requests::REMOVE_EFFECT {
            return Err(Errno::EINVAL);
        }
        let Some(place) = self.find_device(node) else {
            let files = self.find_files(node).ok_or(Errno::ENODEV)?;
            let job = Job::RemoveEffect { handle, effect: value as i16 };
            files.output.push(&self.connection, job);
            return Ok(());
        };
        let effect = value as u16;
        if !self.devices[place].owns_effect(handle, effect) {
            return Err(Errno::EINVAL);
        }
        self.devices[place].erase(effect);
        self.send_to_provider(place, &[uinput::erase_event(effect)], now);
        Ok(())
    }

    /// Returns the device of a file, which does not need to be created yet
    fn prepare_device(&mut self, handle: u64) -> Result<&mut VirtualDevice, Errno> {
        let known = self.devices.iter().position(|device| device.handle == handle);
        let place = known.or_else(|| self.devices.iter().position(|device| device.handle == 0));
        let device = &mut self.devices[place.ok_or(Errno::ENOSPC)?];
        if known.is_none() {
            *device = VirtualDevice::new(handle);
        }
        Ok(device)
    }

    /// Handle a command of an app that provides a device
    fn create_device(&mut self, handle: u64, command: u32, data: &mut Vec<u8>) -> Result<i32, Errno> {
        if command >> 8 & 0xff != u32::from(b'U') {
            return Err(Errno::EINVAL);
        }
        let mut count = self.shared.virtual_count.load(Ordering::Relaxed);
        let device = self.prepare_device(handle)?;
        let (result, change) = device.control(command, data, &mut count)?;
        self.shared.virtual_count.store(count, Ordering::Relaxed);
        match change {
            Change::None => (),
            Change::Created => {
                let Some(device) = self.devices.iter().find(|device| device.handle == handle) else {
                    return Err(Errno::ENODEV);
                };
                let info = device.info();
                log::info!("Virtual device created: {} ({})", info.name, info.id);
                self.router.connect(info, device.ranges(), &device.state(), None);
                self.update_holder();
            }
            Change::Destroyed => self.destroy_device(handle),
        }
        Ok(result)
    }

    fn destroy_device(&mut self, handle: u64) {
        let Some(place) = self.devices.iter().position(|device| device.handle == handle) else {
            return;
        };
        let device = std::mem::replace(&mut self.devices[place], VirtualDevice::new(0));
        if !device.is_created() {
            return;
        }
        log::info!("Virtual device removed: {}", device.node_name());
        self.router.disconnect(&device.node_name());
        let node = KIND_EVENT | u64::from(device.number);
        for client in self.clients.values_mut().filter(|client| client.node == node) {
            client.close(&self.connection);
        }
        self.update_holder();
    }

    /// The holder provides the files that belong to virtual devices
    fn update_holder(&self) {
        for (node, device) in self.shared.virtual_nodes.iter().zip(self.devices.iter()) {
            node.store(device.number, Ordering::Release);
        }
        let flags = MsgFlags::MSG_DONTWAIT | MsgFlags::MSG_NOSIGNAL;
        if let Err(e) = send(self.holder.as_raw_fd(), b"update", flags) {
            log::debug!("Unable to update the device directory: {e}");
        }
    }

    /// Handle data of an app that provides a device
    fn handle_device_input(&mut self, handle: u64, data: &[u8], event_size: usize, now: Duration) {
        let Ok(device) = self.prepare_device(handle) else {
            return;
        };
        if device.describe(data) || !device.is_created() {
            return;
        }
        let id = device.node_name();
        for bytes in data.chunks_exact(event_size) {
            let event = evdev::parse_event(bytes);
            if let Ok(device) = self.prepare_device(handle) {
                device.store(event);
            }
            self.router.handle_event(&id, event, now);
        }
        self.forward(now);
    }

    /// Give vibration of an app to the app that provides the device
    fn handle_device_output(&mut self, place: usize, data: &[u8], event_size: usize, now: Duration) {
        let is_open = self.router.is_open(&self.devices[place].node_name());
        let events = data.chunks_exact(event_size).map(evdev::parse_event);
        let is_wanted = |event: &RawEvent| {
            [EV_FF, EV_LED].contains(&event.kind) && (is_open || event.value == 0)
        };
        let events: Vec<RawEvent> = events.filter(is_wanted).collect();
        self.send_to_provider(place, &events, now);
    }

    /// Handle a command of an app that uses a virtual device
    fn query_device(
        &mut self,
        place: usize,
        handle: u64,
        command: u32,
        data: &mut [u8],
        now: Duration,
    ) -> Result<i32, Errno> {
        let is_event_command = command >> 8 & 0xff == u32::from(b'E');
        let number = command & 0xff;
        if command == requests::EFFECT_COMMAND || is_event_command && number == 0x80 {
            let effect = self.devices[place].upload(handle, data)?;
            data[2..4].copy_from_slice(&effect.to_ne_bytes());
            self.send_to_provider(place, &[uinput::upload_event(effect)], now);
            return Ok(0);
        }
        if !is_event_command {
            return Err(Errno::EINVAL);
        }
        let id = self.devices[place].node_name();
        if number == 0x18 {
            self.fill_keys(&id, data);
            return Ok(data.len() as i32);
        }
        let result = self.devices[place].query(command, data)?;
        let axis = (number as u16).checked_sub(0x40);
        let value = axis.and_then(|code| self.router.app_axis(&id, code));
        if let (Some(value), true) = (value, data.len() >= 4) {
            data[..4].copy_from_slice(&value.to_ne_bytes());
        }
        Ok(result)
    }

    fn send_to_provider(&mut self, place: usize, events: &[RawEvent], now: Duration) {
        let connection = self.connection.clone();
        let handle = self.devices[place].handle;
        if let Some(client) = self.client(handle) {
            client.events.extend(events.iter().map(|event| (now, *event)));
            client.wake(&connection);
        }
    }

    /// Stop the vibration of virtual devices while apps have no input
    fn stop_effects(&mut self, now: Duration) {
        for place in 0..self.devices.len() {
            let device = &self.devices[place];
            let is_open = device.is_created() && self.router.is_open(&device.node_name());
            if self.were_open[place] == is_open {
                continue;
            }
            self.were_open[place] = is_open;
            if is_open || !device.is_created() {
                continue;
            }
            let effects = device.all_effects().into_iter();
            let events: Vec<RawEvent> = effects.map(|effect| RawEvent::new(EV_FF, effect, 0)).collect();
            self.send_to_provider(place, &events, now);
        }
    }

    /// An app has closed a file. Devices end with the app that provides them.
    fn release_devices(&mut self, handle: u64, now: Duration) {
        if handle >> 32 == UINPUT {
            return self.destroy_device(handle);
        }
        let Some(place) = self.find_device(handle >> 32) else {
            return;
        };
        let effects = self.devices[place].owned_effects(handle);
        effects.iter().for_each(|effect| self.devices[place].erase(*effect));
        let events: Vec<RawEvent> = effects.into_iter().map(uinput::erase_event).collect();
        self.send_to_provider(place, &events, now);
    }

    /// Tell the user interface what happened. It can be too busy to read it.
    fn publish(&mut self) {
        let mut outputs = self.router.take_outputs();
        if self.is_output_lost {
            // It releases everything after this message, and sends its state again
            if self.send(&["hello"]).is_err() {
                return;
            }
            self.is_output_lost = false;
            self.is_status_sent = false;
            self.last_readers = vec![];
            self.readers_at = Duration::ZERO;
            outputs.clear();
        }
        self.is_status_sent &= !outputs.contains(&Output::Changed);
        if !self.is_status_sent {
            self.is_status_sent = true;
            let mut fields = vec!["status".to_string()];
            for pad in self.router.status() {
                let files = self.pads.get(&pad.id).and_then(|pad| pad.files.as_ref());
                let is_grabbed = files.is_some_and(|files| files.is_grabbed);
                let flags = [pad.is_virtual, pad.is_acquired && is_grabbed].map(|value| flag(value).to_string());
                fields.extend([pad.id, pad.name]);
                fields.extend(flags);
            }
            let fields: Vec<&str> = fields.iter().map(String::as_str).collect();
            self.is_output_lost |= self.send(&fields).is_err();
        }
        for output in outputs {
            let Output::Button { id, button, is_pressed, is_cancelled } = output else {
                continue;
            };
            let fields = ["button", &id, button.action(), flag(is_pressed), flag(is_cancelled)];
            self.is_output_lost |= self.send(&fields).is_err();
        }
    }

    fn send(&self, fields: &[&str]) -> nix::Result<()> {
        send_fields(self.control.as_fd(), fields)
    }

    /// Other programs can read the raw reports of the controllers. This is not preventable
    /// without more permissions, so the user has to know.
    fn check_readers(&mut self, now: Duration) {
        while let Ok(readers) = self.readers.1.try_recv() {
            if readers == self.last_readers {
                continue;
            }
            let mut fields = vec!["readers"];
            fields.extend(readers.iter().map(String::as_str));
            self.is_output_lost |= self.send(&fields).is_err();
            self.last_readers = readers;
        }
        if now < self.readers_at + READERS_INTERVAL && self.readers_at != Duration::ZERO {
            return;
        }
        self.readers_at = now;
        let is_acquired = |pad: &&Pad| self.router.is_acquired(&pad.info.id);
        let pads = self.pads.values().filter(is_acquired);
        let nodes: Vec<String> = pads.filter_map(|pad| pad.raw_name.clone()).collect();
        let sender = self.readers.0.clone();
        thread::spawn(move || sender.send(find_readers(&nodes)));
    }
}

impl Pad {
    fn has_node(&self, node: u64) -> bool {
        let name = node_name(node);
        self.info.id == name || self.raw_name.as_ref() == Some(&name)
    }
}

/// Whether a file belongs to a controller that can not be opened yet
fn is_expected(node: u64) -> bool {
    let name = node_name(node);
    let mut found = evdev::scan(Path::new(SYSFS)).into_iter();
    if node & KIND_EVENT != 0 {
        return found.any(|info| info.id == name);
    }
    // The line contains the bus, the vendor and the product
    let path = Path::new("/sys/class/hidraw").join(name).join("device/uevent");
    let text = fs::read_to_string(path).unwrap_or_default();
    let line = text.lines().find_map(|line| line.strip_prefix("HID_ID="));
    let mut numbers = line.unwrap_or_default().split(':').skip(1);
    let mut next = || u32::from_str_radix(numbers.next().unwrap_or_default(), 16).unwrap_or_default();
    let (vendor, product) = (next(), next());
    ReportFilter::new(vendor as u16, product as u16).is_some()
}

/// Returns the names of the programs that have opened a raw device, without this one
fn find_readers(nodes: &[String]) -> Vec<String> {
    let paths: Vec<_> = nodes.iter().map(|name| Path::new("/dev").join(name)).collect();
    let this = fs::read_link("/proc/self/exe").unwrap_or_default();
    let mut names = vec![];
    for process in fs::read_dir("/proc").into_iter().flatten().flatten() {
        let Ok(files) = fs::read_dir(process.path().join("fd")) else {
            continue;
        };
        let mut files = files.flatten().filter_map(|file| fs::read_link(file.path()).ok());
        let is_reader = files.any(|path| paths.contains(&path));
        if !is_reader || fs::read_link(process.path().join("exe")).is_ok_and(|exe| exe == this) {
            continue;
        }
        let name = fs::read_to_string(process.path().join("comm")).unwrap_or_default();
        names.push(name.trim().to_string());
    }
    names.sort();
    names.dedup();
    names
}

fn is_32bit(pid: u32) -> bool {
    let mut header = [0u8; 5];
    let file = File::open(format!("/proc/{pid}/exe"));
    let result = file.and_then(|mut file| file.read_exact(&mut header));
    result.is_ok() && header[4] == 1
}

fn now_of(clock: ClockId) -> Duration {
    clock_gettime(clock).map(Duration::from).unwrap_or_default()
}

fn now() -> Duration {
    now_of(ClockId::CLOCK_MONOTONIC)
}
