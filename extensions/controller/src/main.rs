//! Gives a gaming session exclusive use of controllers. This does not need any privileges.

use std::{
    env,
    io::{stdin, Write},
    os::fd::AsFd,
    process::ExitCode,
};

use controller::{mounts, sandbox, supervisor};
use nix::unistd::Pid;

const USAGE: &str = "usage: controller-broker supervise | run <holder> -- <command...>";

struct Logger;

impl log::Log for Logger {
    fn enabled(&self, _: &log::Metadata) -> bool {
        true
    }

    fn log(&self, record: &log::Record) {
        let _ = writeln!(
            std::io::stderr(),
            "[{}] controller-broker: {}",
            record.level(),
            record.args()
        );
    }

    fn flush(&self) {}
}

fn main() -> ExitCode {
    let is_verbose = env::var("LOG_LEVEL").is_ok_and(|level| level.eq_ignore_ascii_case("debug"));
    let level = if is_verbose { log::LevelFilter::Debug } else { log::LevelFilter::Info };
    log::set_max_level(level);
    let _ = log::set_logger(&Logger);

    if mounts::is_requested() {
        let result = mounts::run();
        if let Err(e) = &result {
            eprintln!("fusermount: {e}");
        }
        return if result.is_ok() { ExitCode::SUCCESS } else { ExitCode::FAILURE };
    }

    let args: Vec<String> = env::args().skip(1).collect();
    let words: Vec<&str> = args.iter().map(String::as_str).collect();
    let result = match words[..] {
        ["supervise"] => supervise(),
        ["run", holder, "--", _, ..] => match holder.parse() {
            Ok(holder) => Err(sandbox::enter(Pid::from_raw(holder), &args[3..])),
            Err(_) => Err(std::io::Error::other(USAGE)),
        },
        _ => Err(std::io::Error::other(USAGE)),
    };
    let Err(error) = result else {
        return ExitCode::SUCCESS;
    };
    log::error!("{error}");
    ExitCode::FAILURE
}

/// The standard input is the connection to the user interface
fn supervise() -> std::io::Result<()> {
    supervisor::run(stdin().as_fd().try_clone_to_owned()?)
}
