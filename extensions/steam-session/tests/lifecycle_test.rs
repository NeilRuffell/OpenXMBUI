//! Runs the program with a fake Steam client, see `lifecycle.sh`. Nothing of the user is
//! accessible there.

use std::{path::Path, process::Command};

fn check(scenario: &str) {
    let tools = ["/usr/bin/bwrap", "/usr/bin/Xvfb", "/usr/bin/python3"];
    if !tools.iter().all(|tool| Path::new(tool).exists()) {
        eprintln!("Skipped, because this requires {tools:?}");
        return;
    }
    let programs = Path::new(env!("CARGO_BIN_EXE_steam-session")).parent().unwrap();
    let output = Command::new("/usr/bin/bwrap")
        .args(["--unshare-all", "--die-with-parent", "--new-session", "--clearenv"])
        .args(["--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc"])
        .args(["--tmpfs", "/run", "--tmpfs", "/tmp", "--tmpfs", "/home"])
        .args(["--ro-bind".as_ref(), programs.as_os_str(), "/run/programs".as_ref()])
        .args(["--ro-bind", concat!(env!("CARGO_MANIFEST_DIR"), "/tests/lifecycle.sh")])
        .args(["/run/lifecycle.sh", "/usr/bin/timeout", "50"])
        .args(["/bin/bash", "/run/lifecycle.sh", "/run/programs", scenario])
        .output()
        .unwrap();
    let text = String::from_utf8_lossy(&output.stdout);
    let errors = String::from_utf8_lossy(&output.stderr);
    assert!(output.status.success(), "{text}\n{errors}");
}

macro_rules! scenarios {
    ($($name:ident)*) => { $(#[test] fn $name() { check(stringify!($name)); })* };
}

scenarios! {
    normal
    late_start
    killed_before_start
    failed_launch
    launch_again_while_pending
    launch_again_after_cancel
    launch_again_while_stopping
    client_ends
    stubborn
    overlay
}
