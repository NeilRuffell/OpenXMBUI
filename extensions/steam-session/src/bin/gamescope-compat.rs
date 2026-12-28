//! Stands in for `gamescope` in launch options of games that already run in a Gamescope
//! session. It replaces itself with the command of the game, so the arguments, environment,
//! working directory, signals and exit status are those of the game.

use std::{
    env, fs,
    os::unix::process::CommandExt,
    path::{Path, PathBuf},
    process::{Command, ExitCode},
};

use steam_session::{
    notice,
    options::{parse, Effect},
    refused_marker,
};

const EXIT_REFUSED: u8 = 125;

fn main() -> ExitCode {
    let args: Vec<_> = env::args_os().skip(1).collect();
    if !is_in_session() {
        return run_real_gamescope(&args);
    }
    let line = match parse(args.iter().cloned()) {
        Ok(line) => line,
        Err(error) => return refuse(&error),
    };
    let with = |effect: Effect| -> Vec<&str> {
        let options = line.options.iter().filter(|option| option.1 == effect);
        options.map(|option| option.0.as_str()).collect()
    };
    if !with(Effect::Information).is_empty() {
        return run_real_gamescope(&args);
    }
    let unsupported = with(Effect::Unsupported);
    if !unsupported.is_empty() {
        return refuse(&format!("{} is not supported", unsupported.join(", ")));
    }
    let Some(program) = line.command.first() else {
        return refuse("there is no command to run");
    };
    let redundant = with(Effect::Redundant);
    if !redundant.is_empty() {
        eprintln!("openxmbui: already done by the session: {}", redundant.join(", "));
    }
    let not_applied = with(Effect::NotApplied);
    if !not_applied.is_empty() {
        notice(&format!("Gamescope options without effect: {}", not_applied.join(", ")));
    }

    let error = Command::new(program).args(&line.command[1..]).exec();
    notice(&format!("Unable to run {}: {error}", program.to_string_lossy()));
    // The statuses that a shell uses
    ExitCode::from(if error.kind() == std::io::ErrorKind::NotFound { 127 } else { 126 })
}

/// Whether the compositor of the session is still there. Steam could outlive it.
fn is_in_session() -> bool {
    let (Some(display), Some(dir)) = (
        env::var_os("GAMESCOPE_WAYLAND_DISPLAY"),
        env::var_os("XDG_RUNTIME_DIR"),
    ) else {
        return false;
    };
    !display.is_empty() && Path::new(&dir).join(display).exists()
}

fn refuse(reason: &str) -> ExitCode {
    notice(&format!("The game was not started. Gamescope option: {reason}"));
    let _ = fs::write(refused_marker(), "");
    ExitCode::from(EXIT_REFUSED)
}

fn run_real_gamescope(args: &[std::ffi::OsString]) -> ExitCode {
    let Some(path) = find_real_gamescope() else {
        eprintln!("openxmbui: gamescope is not installed");
        return ExitCode::from(127);
    };
    let error = Command::new(&path).args(args).exec();
    eprintln!("openxmbui: unable to run {}: {error}", path.display());
    ExitCode::from(126)
}

/// The first `gamescope` in PATH that is not this program
fn find_real_gamescope() -> Option<PathBuf> {
    let this = env::current_exe().ok()?;
    let path = env::var_os("PATH")?;
    let mut found = env::split_paths(&path).map(|dir| dir.join("gamescope"));
    found.find(|file| fs::canonicalize(file).is_ok_and(|target| target != this))
}
