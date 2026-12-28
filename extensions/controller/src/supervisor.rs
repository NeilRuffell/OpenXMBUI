//! Starts the other processes and replaces the broker if it crashes or hangs.
//!
//! - The supervisor (this) keeps the connection that the files of apps depend on.
//! - The holder keeps the private device directory, see [crate::sandbox].
//! - The broker does the work, see [crate::broker]. A new one continues with the same
//!   connection, so apps keep their files.
//!
//! All of them end with the user interface. Without the supervisor, the kernel ends the
//! others and closes the files of the apps, so nothing is ever read without a filter.

use std::{
    io,
    os::fd::{AsFd, OwnedFd},
    process,
    sync::atomic::Ordering,
    thread::sleep,
    time::{Duration, Instant},
};

use nix::{
    poll::{poll, PollFd, PollFlags, PollTimeout},
    sys::{
        prctl::set_pdeathsig,
        signal::{kill, signal, SigHandler, Signal},
        wait::{waitpid, WaitPidFlag, WaitStatus},
    },
    unistd::{fork, getpid, getppid, setsid, ForkResult, Pid},
};

use crate::{broker::Broker, fuse::Connection, message::send_fields, sandbox::Sandbox, shared::Shared};

const CHECK_INTERVAL_MSEC: u16 = 100;
/// The broker is replaced if it did nothing for this long. It does something every 200 ms.
const HANG_TIMEOUT: Duration = Duration::from_secs(1);
/// It is not replaced if it fails this often in a short time
const MAX_FAILURES: usize = 5;
const FAILURE_PERIOD: Duration = Duration::from_secs(10);
/// How long apps have to exit after the user interface has ended
const EXIT_TIMEOUT: Duration = Duration::from_secs(5);
const KILL_TIMEOUT: Duration = Duration::from_secs(2);

enum End {
    /// The user interface has ended
    Finished,
    Failed(&'static str),
}

struct Supervisor {
    shared: &'static Shared,
    control: OwnedFd,
    connection: Connection,
    sandbox: Sandbox,
}

/// The given socket is connected to the user interface
pub fn run(control: OwnedFd) -> io::Result<()> {
    // Signals of the terminal are for the user interface
    let _ = setsid();
    for number in [Signal::SIGINT, Signal::SIGHUP] {
        // SAFETY: This does not run any code
        unsafe { signal(number, SigHandler::SigIgn) }?;
    }

    let shared = Shared::create()?;
    shared.is_capturing.store(true, Ordering::Relaxed);
    let (sandbox, device) = Sandbox::create(shared)?;
    let connection = Connection::new(device);
    connection.initialize()?;
    let supervisor = Supervisor {
        shared,
        control,
        connection,
        sandbox,
    };
    let holder = supervisor.sandbox.holder.to_string();
    send_fields(supervisor.control.as_fd(), &["ready", &holder])?;
    let result = supervisor.watch();
    // Apps that wait for a controller can not be stopped while the connection exists
    let Supervisor { connection, sandbox, .. } = supervisor;
    drop(connection);
    stop_apps(&sandbox);
    result
}

impl Supervisor {
    fn watch(&self) -> io::Result<()> {
        let mut failures: Vec<Instant> = vec![];
        loop {
            let broker = self.start_broker(!failures.is_empty())?;
            let end = self.watch_broker(broker);
            stop(broker)?;
            let End::Failed(reason) = end? else {
                return Ok(());
            };
            log::error!("The controller broker {reason}, starting another one");
            failures.retain(|time| time.elapsed() < FAILURE_PERIOD);
            failures.push(Instant::now());
            if failures.len() >= MAX_FAILURES {
                return Err(io::Error::other("The controller broker fails repeatedly"));
            }
        }
    }

    fn start_broker(&self, is_restart: bool) -> io::Result<Pid> {
        let parent = getpid();
        // SAFETY: There is only one thread
        if let ForkResult::Parent { child } = unsafe { fork() }? {
            return Ok(child);
        }
        let result = set_pdeathsig(Signal::SIGKILL).map_err(io::Error::from);
        if getppid() != parent {
            process::exit(1);
        }
        let result = result.and_then(|()| self.run_broker(is_restart));
        if let Err(e) = result {
            log::error!("The controller broker has failed: {e}");
            process::exit(1);
        }
        process::exit(0);
    }

    fn run_broker(&self, is_restart: bool) -> io::Result<()> {
        let control = self.control.try_clone()?;
        let holder = self.sandbox.socket.try_clone()?;
        let broker = Broker::new(self.shared, control, holder, self.connection.clone())?;
        if is_restart {
            broker.take_over()?;
        }
        broker.run()
    }

    fn watch_broker(&self, broker: Pid) -> io::Result<End> {
        let mut heartbeat = 0;
        let mut changed_at = Instant::now();
        loop {
            // Only the end of the connection is of interest here
            let mut fds = [PollFd::new(self.control.as_fd(), PollFlags::empty())];
            let _ = poll(&mut fds, PollTimeout::from(CHECK_INTERVAL_MSEC));
            if fds[0].any().unwrap_or_default() {
                return Ok(End::Finished);
            }
            if has_ended(self.sandbox.holder) {
                return Err(io::Error::other("The private device directory is gone"));
            }
            if has_ended(broker) {
                return Ok(End::Failed("has crashed"));
            }
            let current = self.shared.heartbeat.load(Ordering::Relaxed);
            if current != heartbeat {
                heartbeat = current;
                changed_at = Instant::now();
            }
            if changed_at.elapsed() > HANG_TIMEOUT {
                return Ok(End::Failed("does not respond"));
            }
        }
    }
}

/// Apps were stopped already, unless the user interface has crashed
fn stop_apps(sandbox: &Sandbox) {
    let start = Instant::now();
    while start.elapsed() < EXIT_TIMEOUT {
        if !sandbox.signal(Signal::SIGTERM) {
            return;
        }
        sleep(Duration::from_millis(500));
    }
    sandbox.signal(Signal::SIGKILL);
}

/// A process that has ended can be asked only once, so this is not used after it returned true
fn has_ended(pid: Pid) -> bool {
    !matches!(waitpid(pid, Some(WaitPidFlag::WNOHANG)), Ok(WaitStatus::StillAlive))
}

/// Two brokers would answer the same requests, so the first one really has to be gone
fn stop(broker: Pid) -> io::Result<()> {
    let _ = kill(broker, Signal::SIGKILL);
    let start = Instant::now();
    while !has_ended(broker) {
        if start.elapsed() > KILL_TIMEOUT {
            return Err(io::Error::other("The controller broker can not be stopped"));
        }
        sleep(Duration::from_millis(5));
    }
    Ok(())
}
