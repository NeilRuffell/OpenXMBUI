//! A private device directory without controllers. In place of the real devices, it has links
//! with the same names that lead to the files of the broker.
//!
//! A process called the holder keeps the namespace in which this directory exists. It ends
//! with the supervisor, and the namespace ends with the last app in it.

use std::{
    collections::HashSet,
    env,
    ffi::CString,
    fs::{self, File, OpenOptions},
    io::{self, IoSlice, IoSliceMut},
    os::{
        fd::{AsFd, AsRawFd, FromRawFd, OwnedFd},
        unix::fs::{symlink, FileTypeExt, MetadataExt},
    },
    path::{Path, PathBuf},
    process,
    sync::atomic::Ordering,
};

use crate::{
    mounts,
    shared::Shared,
    sysfs::{self, Sysfs},
    uinput::FIRST_NUMBER,
    wayland,
};
use nix::{
    errno::Errno,
    libc,
    mount::{mount, umount2, MntFlags, MsFlags},
    poll::{poll, PollFd, PollFlags, PollTimeout},
    sched::{setns, unshare, CloneFlags},
    sys::{
        inotify::{AddWatchFlags, InitFlags, Inotify},
        prctl::set_pdeathsig,
        signal::{kill, Signal},
        socket::{
            recv, recvmsg, sendmsg, socketpair, AddressFamily, ControlMessage, ControlMessageOwned,
            MsgFlags, SockFlag, SockType,
        },
        statfs::{statfs, FUSE_SUPER_MAGIC},
    },
    unistd::{dup2_stdin, execvp, fork, getgid, getuid, ForkResult, Pid},
};

/// Files of the broker
const CONTROLLERS: &str = "/dev/.controllers";
/// Devices that contain controllers, or create new ones
const HIDDEN: [&str; 7] = ["input", "uinput", "uhid", "cuse", "bus", "usb", "vhci"];
/// Virtual devices are not known to udev, so SDL has to look for the files instead. The
/// library of udev must accept their descriptions, see [sysfs].
const VARIABLES: [(&str, &str); 2] = [
    ("SDL_JOYSTICK_DISABLE_UDEV", "1"),
    ("SYSTEMD_DEVICE_VERIFY_SYSFS", "0"),
];
const RESYNC_TIMEOUT_MSEC: u16 = 5000;

nix::ioctl_none_bad!(get_parent_namespace, 0xb702);

pub struct Sandbox {
    pub holder: Pid,
    /// Ends the holder when it is closed. A message means that virtual devices have changed.
    pub socket: OwnedFd,
}

impl Sandbox {
    /// Returns the connection for the files of the broker as well
    pub fn create(shared: &'static Shared) -> io::Result<(Self, OwnedFd)> {
        let kind = SockType::SeqPacket;
        let (socket, other) = socketpair(AddressFamily::Unix, kind, None, SockFlag::SOCK_CLOEXEC)?;
        // SAFETY: There is only one thread
        let holder = match unsafe { fork() }? {
            ForkResult::Parent { child } => child,
            ForkResult::Child => {
                drop(socket);
                if let Err(e) = hold(other, shared) {
                    log::error!("Unable to create a private device directory: {e}");
                    process::exit(1);
                }
                process::exit(0);
            }
        };
        drop(other);
        let device = receive_fd(&socket)?;
        let sandbox = Self { holder, socket };
        Ok((sandbox, device))
    }

    /// Send a signal to everything in the sandbox. Returns false if nothing is left.
    pub fn signal(&self, signal: Signal) -> bool {
        let Ok(namespace) = File::open(format!("/proc/{}/ns/user", self.holder)) else {
            return false;
        };
        let Ok(wanted) = namespace.metadata() else {
            return false;
        };
        let mut found = false;
        for entry in fs::read_dir("/proc").into_iter().flatten().flatten() {
            let pid = entry.file_name().to_str().and_then(|name| name.parse().ok());
            let Some(pid) = pid.map(Pid::from_raw).filter(|pid| *pid != self.holder) else {
                continue;
            };
            if is_inside(pid, wanted.ino()) {
                found = true;
                let _ = kill(pid, signal);
            }
        }
        found
    }
}

/// Containers of apps have their own namespaces, which are children of the one that is wanted
fn is_inside(pid: Pid, wanted: u64) -> bool {
    let mut namespace = File::open(format!("/proc/{pid}/ns/user"));
    while let Ok(file) = namespace {
        if file.metadata().is_ok_and(|data| data.ino() == wanted) {
            return true;
        }
        // SAFETY: This returns a new file, or an error at the namespace of this process
        let parent = unsafe { get_parent_namespace(file.as_raw_fd()) };
        namespace = parent.map(|fd| unsafe { File::from_raw_fd(fd) }).map_err(io::Error::from);
    }
    false
}

/// Replace this process by a command that runs in the sandbox. Only returns if that failed,
/// because nothing may run outside of it.
pub fn enter(holder: Pid, command: &[String]) -> io::Error {
    let result = join(holder).and_then(|()| {
        let words = command.iter().map(|word| CString::new(word.as_str()));
        let words = words.collect::<Result<Vec<_>, _>>()?;
        let program = words.first().ok_or(io::ErrorKind::InvalidInput)?;
        // The capabilities in the namespace end here, because this user is not root
        execvp(program, &words)?;
        Ok(())
    });
    result.err().unwrap_or_else(|| io::ErrorKind::Other.into())
}

fn join(holder: Pid) -> io::Result<()> {
    let directory = env::current_dir();
    let open = |name: &str| File::open(format!("/proc/{holder}/ns/{name}"));
    let (user, mounts) = (open("user")?, open("mnt")?);
    // Apps that launch other apps are inside already
    let current = fs::metadata("/proc/self/ns/user")?;
    let is_inside = user.metadata()?.ino() == current.ino();
    if !is_inside {
        setns(user, CloneFlags::CLONE_NEWUSER)?;
        setns(mounts, CloneFlags::CLONE_NEWNS)?;
    }
    if statfs(CONTROLLERS)?.filesystem_type() != FUSE_SUPER_MAGIC {
        return Err(io::Error::other("The sandbox has no controllers"));
    }
    if !is_inside {
        // Without this, Steam Input is not able to create controllers
        mounts::pass_commands()?;
    }
    for (name, value) in VARIABLES {
        if env::var_os(name).is_none() {
            env::set_var(name, value);
        }
    }
    if let Ok(directory) = directory {
        env::set_current_dir(directory)?;
    }
    close_files();
    Ok(())
}

/// Close everything except the standard streams
fn close_files() {
    // SAFETY: Nothing uses the files afterwards
    unsafe { libc::syscall(libc::SYS_close_range, 3u32, u32::MAX, libc::CLOSE_RANGE_CLOEXEC) };
}

fn hold(socket: OwnedFd, shared: &Shared) -> io::Result<()> {
    dup2_stdin(File::open("/dev/null")?)?;
    let inotify = Inotify::init(InitFlags::IN_CLOEXEC | InitFlags::IN_NONBLOCK)?;
    let flags = AddWatchFlags::IN_CREATE | AddWatchFlags::IN_DELETE;
    inotify.add_watch("/dev", flags)?;
    if let Err(e) = inotify.add_watch("/dev/input", flags) {
        log::warn!("Unable to watch controllers: {e}");
    }

    let (device, real) = isolate()?;
    let mut mirror = Mirror {
        real: PathBuf::from(format!("/proc/self/fd/{}", real.as_raw_fd())),
        names: HashSet::new(),
        sysfs: Sysfs::create(),
        shared,
    };
    if let Err(e) = &mirror.sysfs {
        log::warn!("Steam Input may not work with Proton: {e}");
    }
    mirror.update();
    symlink(Path::new(CONTROLLERS).join("uinput"), "/dev/uinput")?;
    // Everything else works without this
    let mounts = mounts::install();
    if let Err(e) = &mounts {
        log::warn!("AppImages may not work: {e}");
    }
    if let Err(e) = wayland::redirect() {
        log::warn!("Apps may open windows on the desktop: {e}");
    }
    send_fd(&socket, &device)?;
    drop(device);

    loop {
        let mut fds = vec![
            PollFd::new(socket.as_fd(), PollFlags::POLLIN),
            PollFd::new(inotify.as_fd(), PollFlags::POLLIN),
        ];
        fds.extend(mounts.iter().map(|m| PollFd::new(m.as_fd(), PollFlags::POLLIN)));
        match poll(&mut fds, PollTimeout::from(RESYNC_TIMEOUT_MSEC)) {
            Err(e) if e != Errno::EINTR => return Err(e.into()),
            _ => (),
        }
        if fds[0].any().unwrap_or_default() && recv(socket.as_raw_fd(), &mut [0; 8], MsgFlags::MSG_DONTWAIT) == Ok(0) {
            return Ok(());
        }
        if let (Ok(mounts), Some(true)) = (&mounts, fds.get(2).and_then(PollFd::any)) {
            if let Err(e) = mounts::serve(mounts) {
                log::debug!("Unable to answer an app: {e}");
            }
        }
        while inotify.read_events().is_ok() {}
        mirror.update();
        if let Err(e) = wayland::redirect() {
            log::debug!("Unable to redirect a Wayland socket: {e}");
        }
    }
}

/// Replace the device directory by an empty one, and return the connection for the broker and
/// the old one
fn isolate() -> io::Result<(OwnedFd, File)> {
    let runtime = env::var_os("XDG_RUNTIME_DIR").unwrap_or_else(|| "/tmp".into());
    let staging = Path::new(&runtime).join("openxmbui/dev");
    fs::create_dir_all(&staging)?;
    let (uid, gid) = (getuid(), getgid());

    unshare(CloneFlags::CLONE_NEWUSER | CloneFlags::CLONE_NEWNS)?;
    set_pdeathsig(Signal::SIGKILL)?;
    fs::write("/proc/self/setgroups", "deny")?;
    fs::write("/proc/self/uid_map", format!("{uid} {uid} 1"))?;
    fs::write("/proc/self/gid_map", format!("{gid} {gid} 1"))?;

    let nothing = None::<&str>;
    mount(nothing, "/", nothing, MsFlags::MS_REC | MsFlags::MS_SLAVE, nothing)?;
    // Only directories of the new namespace can be used for mounts
    let real = File::open("/dev")?;
    let kind = Some("tmpfs");
    mount(kind, &staging, kind, MsFlags::MS_NOSUID, Some("mode=755"))?;
    let controllers = staging.join(".controllers");
    fs::create_dir(&controllers)?;
    let device = OpenOptions::new().read(true).write(true).open("/dev/fuse")?;
    let options = format!(
        "fd={},rootmode=40000,user_id={uid},group_id={gid},allow_other",
        device.as_raw_fd()
    );
    let flags = MsFlags::MS_NOSUID | MsFlags::MS_NODEV;
    mount(Some("controllers"), &controllers, Some("fuse"), flags, Some(options.as_str()))?;
    mount(Some(&staging), "/dev", nothing, MsFlags::MS_MOVE, nothing)?;
    Ok((device.into(), real))
}

/// Keeps the private directory up to date with the real one
struct Mirror<'a> {
    shared: &'a Shared,
    real: PathBuf,
    names: HashSet<String>,
    sysfs: io::Result<Sysfs>,
}

impl Mirror<'_> {
    fn update(&mut self) {
        // Apps look for these after they have found a new file
        if let Ok(sysfs) = self.sysfs.as_mut() {
            sysfs.update();
        }
        let mut found: HashSet<String> = list(&self.real).into_iter().collect();
        found.retain(|name| !HIDDEN.contains(&name.as_str()) && !name.starts_with("js"));
        let inputs = list(&self.real.join("input")).into_iter();
        let events = inputs.filter(|name| name.starts_with("event"));
        found.extend(events.map(|name| format!("input/{name}")));
        let nodes = self.shared.virtual_nodes.iter().map(|node| node.load(Ordering::Acquire));
        let nodes: Vec<u32> = nodes.collect();
        let created = nodes.iter().filter(|node| **node >= FIRST_NUMBER);
        found.extend(created.map(|node| format!("input/event{node}")));

        for name in &self.names - &found {
            self.names.remove(&name);
            let path = Path::new("/dev").join(&name);
            let _ = umount2(&path, MntFlags::MNT_DETACH);
            let _ = fs::remove_file(&path).or_else(|_| fs::remove_dir(&path));
            if let Some(number) = virtual_number(&name) {
                sysfs::remove(number);
            }
        }
        for name in &found - &self.names {
            let place = nodes.iter().position(|node| virtual_number(&name) == Some(*node));
            if let (Some(place), Ok(_)) = (place, &self.sysfs) {
                if let Err(e) = sysfs::add(&self.shared.read_device(place)) {
                    log::warn!("Unable to describe /dev/{name}: {e}");
                }
            }
            match self.add(&name) {
                Ok(()) => drop(self.names.insert(name)),
                Err(e) => log::debug!("Unable to provide /dev/{name}: {e}"),
            }
        }
    }

    fn add(&self, name: &str) -> io::Result<()> {
        let target = Path::new("/dev").join(name);
        let file_name = name.rsplit('/').next().unwrap_or(name);
        if name.starts_with("hidraw") || name.starts_with("input/") {
            fs::create_dir_all("/dev/input")?;
            // The broker decides whether something is behind the link
            return symlink(Path::new(CONTROLLERS).join(file_name), target);
        }

        let source = self.real.join(name);
        let kind = fs::symlink_metadata(&source)?.file_type();
        if kind.is_symlink() {
            return symlink(fs::read_link(&source)?, target);
        }
        if kind.is_dir() {
            fs::create_dir(&target)?;
        } else if kind.is_char_device() || kind.is_block_device() || kind.is_file() {
            File::create(&target)?;
        } else {
            return Ok(());
        }
        let nothing = None::<&str>;
        let flags = MsFlags::MS_BIND | MsFlags::MS_REC;
        let result = mount(Some(&source), &target, nothing, flags, nothing);
        if result.is_err() {
            let _ = fs::remove_file(&target).or_else(|_| fs::remove_dir(&target));
        }
        Ok(result?)
    }
}

/// Returns the number of a virtual device
fn virtual_number(name: &str) -> Option<u32> {
    let number = name.strip_prefix("input/event")?.parse().ok()?;
    (number >= FIRST_NUMBER).then_some(number)
}

fn list(path: &Path) -> Vec<String> {
    let entries = fs::read_dir(path).into_iter().flatten().flatten();
    entries.map(|e| e.file_name().to_string_lossy().into_owned()).collect()
}

fn send_fd(socket: &OwnedFd, fd: &OwnedFd) -> io::Result<()> {
    let fds = [fd.as_raw_fd()];
    let message = [ControlMessage::ScmRights(&fds)];
    let data = [IoSlice::new(b"device")];
    sendmsg::<()>(socket.as_raw_fd(), &data, &message, MsgFlags::MSG_NOSIGNAL, None)?;
    Ok(())
}

fn receive_fd(socket: &OwnedFd) -> io::Result<OwnedFd> {
    let mut data = [0u8; 16];
    let mut slices = [IoSliceMut::new(&mut data)];
    let mut space = nix::cmsg_space!([i32; 1]);
    let flags = MsgFlags::MSG_CMSG_CLOEXEC;
    let message = recvmsg::<()>(socket.as_raw_fd(), &mut slices, Some(&mut space), flags)?;
    for part in message.cmsgs()? {
        let ControlMessageOwned::ScmRights(fds) = part else {
            continue;
        };
        if let Some(fd) = fds.first() {
            // SAFETY: The kernel created this file for this process
            return Ok(unsafe { OwnedFd::from_raw_fd(*fd) });
        }
    }
    Err(io::ErrorKind::UnexpectedEof.into())
}
