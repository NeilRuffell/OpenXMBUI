//! Runs launch options like Steam does, with a program that only prints what it receives

use std::{
    env, fs,
    os::unix::fs::{symlink, PermissionsExt},
    path::PathBuf,
    process::{Command, Output},
};

struct Session(PathBuf);

impl Session {
    fn new(name: &str) -> Self {
        let path = env::temp_dir().join(format!("openxmbui-{name}-{}", std::process::id()));
        let session = Self(path);
        for dir in ["bin", "real", "run/openxmbui"] {
            fs::create_dir_all(session.0.join(dir)).unwrap();
        }
        fs::write(session.0.join("run/gamescope-0"), "").unwrap();
        symlink(env!("CARGO_BIN_EXE_gamescope-compat"), session.0.join("bin/gamescope")).unwrap();
        session.add_script("real/gamescope", "echo second gamescope");
        session.add_script("game", "echo \"preload=$LD_PRELOAD\"; printf '<%s>' \"$@\"; exit 7");
        session
    }

    fn add_script(&self, name: &str, text: &str) {
        let path = self.0.join(name);
        fs::write(&path, format!("#!/bin/sh\n{text}\n")).unwrap();
        fs::set_permissions(path, fs::Permissions::from_mode(0o755)).unwrap();
    }

    /// Steam replaces "%command%" and passes everything to a shell
    fn run(&self, options: &str) -> Output {
        let game = format!("'{}' 'a b' '$HOME' '' '--' '-f' 'ü\"'", self.0.join("game").display());
        let dirs = format!("{0}/bin:{0}/real:/usr/bin:/bin", self.0.display());
        Command::new("/bin/sh")
            .args(["-c", &options.replace("%command%", &game)])
            .current_dir(&self.0)
            .env("PATH", dirs)
            .env("XDG_RUNTIME_DIR", self.0.join("run"))
            .env("GAMESCOPE_WAYLAND_DISPLAY", "gamescope-0")
            // A library that does not exist is only reported by the loader
            .env("LD_PRELOAD", "overlay.so")
            .output()
            .unwrap()
    }
}

impl Drop for Session {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

const GAME_OUTPUT: &str = "preload=overlay.so\n<a b><$HOME><><--><-f><ü\">";

fn check(session: &Session, options: &str) {
    let output = session.run(options);
    assert_eq!(String::from_utf8_lossy(&output.stdout), GAME_OUTPUT, "{options}");
    assert_eq!(output.status.code(), Some(7), "{options}");
}

#[test]
fn keeps_the_command_of_the_game() {
    let session = Session::new("command");
    session.add_script("start_mod.sh", "exec \"$@\"");
    check(&session, "%command%");
    check(&session, "gamescope --backend sdl -f -- /bin/bash ./start_mod.sh %command%");
}

#[test]
fn keeps_expansions_and_the_environment() {
    let session = Session::new("environment");
    let options = "env -u LD_PRELOAD gamescope --backend sdl --prefer-vk-device \
        10de:$(echo 0x2684 | cut -c3-) -f -- env LD_PRELOAD=\"$LD_PRELOAD\" %command%";
    check(&session, options);
}

#[test]
fn does_not_replace_a_path_to_gamescope() {
    let session = Session::new("path");
    let path = session.0.join("real/gamescope");
    let output = session.run(&format!("{} -f -- %command%", path.display()));
    assert_eq!(String::from_utf8_lossy(&output.stdout), "second gamescope\n");
}
