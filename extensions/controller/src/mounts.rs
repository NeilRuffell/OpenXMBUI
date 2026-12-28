//! Stands in for the "fusermount" programs in the sandbox. AppImages need them, but the real
//! ones depend on the permissions of root, which do not exist there. The holder of the
//! sandbox mounts the files instead, so only apps in the sandbox can see them.

use std::{
    env,
    fs::{self, File, OpenOptions},
    io::{self, IoSlice, IoSliceMut},
    os::{
        fd::{AsRawFd, FromRawFd, OwnedFd, RawFd},
        unix::{
            fs::OpenOptionsExt,
            net::{UnixListener, UnixStream},
        },
    },
    path::{Path, PathBuf},
    time::Duration,
};

use crate::requests;
use nix::{
    errno::Errno,
    libc,
    mount::{mount, umount2, MntFlags, MsFlags},
    sys::{
        socket::{recvmsg, sendmsg, ControlMessage, ControlMessageOwned, MsgFlags},
        statfs::{fstatfs, FUSE_SUPER_MAGIC},
    },
    unistd::{getgid, getuid},
};

const SOCKET: &str = "/dev/.mounts";
const PROGRAMS: [&str; 2] = ["/usr/bin/fusermount", "/usr/bin/fusermount3"];
const REQUEST_TIMEOUT: Duration = Duration::from_secs(1);
const MAX_REQUEST_SIZE: usize = 4096;
const DONE: &[u8] = b"done";
const PASS_COMMANDS: &str = "commands";

/// Whether this program was started under the name of one of the others
pub fn is_requested() -> bool {
    let name = env::args().next().unwrap_or_default();
    let name = Path::new(&name).file_name().unwrap_or_default();
    PROGRAMS.iter().any(|path| Path::new(path).file_name() == Some(name))
}

/// Put this program in place of the others. This has to be called in the sandbox.
pub fn install() -> io::Result<UnixListener> {
    let nothing = None::<&str>;
    let this = env::current_exe()?;
    for path in PROGRAMS.iter().filter(|path| Path::new(path).exists()) {
        mount(Some(&this), *path, nothing, MsFlags::MS_BIND, nothing)?;
    }
    let listener = UnixListener::bind(SOCKET)?;
    listener.set_nonblocking(true)?;
    Ok(listener)
}

/// Answer an app. This runs in the holder.
pub fn serve(listener: &UnixListener) -> io::Result<()> {
    let (stream, _) = listener.accept()?;
    stream.set_nonblocking(false)?;
    stream.set_read_timeout(Some(REQUEST_TIMEOUT))?;
    let (request, mut fds) = receive(&stream)?;
    let result = match fds.pop() {
        Some(listener) if request == PASS_COMMANDS => requests::serve(listener),
        fd => {
            fds.extend(fd);
            handle(&request, &fds)
        }
    };
    let answer = match result {
        Ok(()) => String::from_utf8_lossy(DONE).to_string(),
        Err(e) => e.to_string(),
    };
    send(stream.as_raw_fd(), answer.as_bytes(), &[])
}

fn handle(request: &str, fds: &[OwnedFd]) -> io::Result<()> {
    let invalid = || io::Error::from(io::ErrorKind::InvalidInput);
    let target = fds.first().ok_or_else(invalid)?;
    let path = PathBuf::from(format!("/proc/self/fd/{}", target.as_raw_fd()));
    let place = fs::read_link(&path)?;
    if ["/dev", "/proc", "/sys"].iter().any(|parent| place.starts_with(parent)) {
        return Err(io::ErrorKind::PermissionDenied.into());
    }
    let Some(options) = request.strip_prefix("mount ") else {
        // Files of an app that was killed are not connected anymore
        match fstatfs(target) {
            Err(Errno::ENOTCONN) => (),
            Ok(system) if system.filesystem_type() == FUSE_SUPER_MAGIC => (),
            _ => return Err(invalid()),
        }
        return Ok(umount2(&place, MntFlags::MNT_DETACH | MntFlags::UMOUNT_NOFOLLOW)?);
    };

    let device = fds.get(1).ok_or_else(invalid)?;
    let mut flags = MsFlags::MS_NOSUID | MsFlags::MS_NODEV;
    let mut kind = "fuse".to_string();
    let mut source = "fuse".to_string();
    let is_directory = fs::metadata(&path)?.is_dir();
    let mode = if is_directory { "40000" } else { "100000" };
    let (uid, gid) = (getuid(), getgid());
    let fd = device.as_raw_fd();
    let mut data = format!("fd={fd},rootmode={mode},user_id={uid},group_id={gid}");
    for option in options.split(',') {
        match option.split_once('=').unwrap_or((option, "")) {
            ("ro", _) => flags |= MsFlags::MS_RDONLY,
            ("noexec", _) => flags |= MsFlags::MS_NOEXEC,
            ("noatime", _) => flags |= MsFlags::MS_NOATIME,
            ("subtype", name) => kind = format!("fuse.{name}"),
            ("fsname", name) => source = name.to_string(),
            ("max_read" | "allow_other" | "default_permissions", _) => {
                data.push(',');
                data.push_str(option);
            }
            _ => (),
        }
    }
    mount(Some(source.as_str()), &path, Some(kind.as_str()), flags, Some(data.as_str()))?;
    Ok(())
}

/// Let the holder answer the commands of an app, which is started by this process
pub fn pass_commands() -> io::Result<()> {
    let stream = UnixStream::connect(SOCKET)?;
    let listener = requests::install()?;
    send(stream.as_raw_fd(), PASS_COMMANDS.as_bytes(), &[listener.as_raw_fd()])?;
    finish(&stream)
}

/// Do what the real program does. This runs in the sandbox, as a child of the app.
pub fn run() -> io::Result<()> {
    let mut options = vec![];
    let mut target = None;
    let mut is_unmount = false;
    let mut args = env::args().skip(1);
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "-o" => options.extend(args.next()),
            "--" | "-q" | "-z" => (),
            "-V" | "--version" => return Ok(println!("fusermount3 version: 3.16.0")),
            _ if arg.starts_with("-o") => options.push(arg[2..].to_string()),
            _ if arg.starts_with('-') => is_unmount |= arg.contains('u'),
            _ => target = Some(arg),
        }
    }
    let target = target.ok_or(io::ErrorKind::InvalidInput)?;
    let target: File = OpenOptions::new().read(true).custom_flags(libc::O_PATH).open(target)?;
    let stream = UnixStream::connect(SOCKET)?;
    if is_unmount {
        send(stream.as_raw_fd(), b"unmount", &[target.as_raw_fd()])?;
        return finish(&stream);
    }

    // The app receives the connection for its files through this socket
    let socket = env::var("_FUSE_COMMFD").ok().and_then(|number| number.parse().ok());
    let socket: RawFd = socket.ok_or(io::ErrorKind::NotConnected)?;
    let device = OpenOptions::new().read(true).write(true).open("/dev/fuse")?;
    let request = format!("mount {}", options.join(","));
    let fds = [target.as_raw_fd(), device.as_raw_fd()];
    send(stream.as_raw_fd(), request.as_bytes(), &fds)?;
    finish(&stream)?;
    send(socket, &[0], &[device.as_raw_fd()])
}

fn finish(stream: &UnixStream) -> io::Result<()> {
    let (answer, _) = receive(stream)?;
    if answer.as_bytes() != DONE {
        return Err(io::Error::other(answer));
    }
    Ok(())
}

fn send(socket: RawFd, data: &[u8], fds: &[RawFd]) -> io::Result<()> {
    let rights = [ControlMessage::ScmRights(fds)];
    let messages = if fds.is_empty() { &[] } else { &rights[..] };
    let slices = [IoSlice::new(data)];
    sendmsg::<()>(socket, &slices, messages, MsgFlags::MSG_NOSIGNAL, None)?;
    Ok(())
}

fn receive(stream: &UnixStream) -> io::Result<(String, Vec<OwnedFd>)> {
    let mut data = vec![0u8; MAX_REQUEST_SIZE];
    let mut space = nix::cmsg_space!([RawFd; 2]);
    let mut slices = [IoSliceMut::new(&mut data)];
    let flags = MsgFlags::MSG_CMSG_CLOEXEC;
    let message = recvmsg::<()>(stream.as_raw_fd(), &mut slices, Some(&mut space), flags)?;
    let mut fds = vec![];
    for part in message.cmsgs()? {
        if let ControlMessageOwned::ScmRights(received) = part {
            // SAFETY: The kernel created these files for this process
            fds.extend(received.into_iter().map(|fd| unsafe { OwnedFd::from_raw_fd(fd) }));
        }
    }
    let size = message.bytes;
    Ok((String::from_utf8_lossy(&data[..size]).to_string(), fds))
}
