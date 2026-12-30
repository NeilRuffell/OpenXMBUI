//! Shared parts of the Steam integration: processes, notices and paths.

use std::{
    env, fs,
    io::Write,
    path::{Path, PathBuf},
};

pub mod artwork;
pub mod launch;
pub mod options;
pub mod pending;
pub mod process;
pub mod questions;
pub mod vdf;
pub mod window;

/// Directory for files that only exist while the user is logged in
pub fn runtime_dir() -> PathBuf {
    let base = env::var_os("XDG_RUNTIME_DIR").unwrap_or_else(|| "/tmp".into());
    Path::new(&base).join("openxmbui")
}

/// Exists after a launch option was refused, so that nobody waits for the game
pub fn refused_marker() -> PathBuf {
    runtime_dir().join("steam-refused")
}

/// Tell the launcher about something that the user should know. Steam hides the output of
/// launch commands, so this is written to a file that the launcher reads.
pub fn notice(message: &str) {
    eprintln!("openxmbui: {message}");
    let app = env::var("SteamAppId").unwrap_or_default();
    let path = runtime_dir().join("steam-notices");
    let file = fs::OpenOptions::new().create(true).append(true).open(path);
    if let Ok(mut file) = file {
        let _ = writeln!(file, "{app}\t{}", message.replace('\n', " "));
    }
}
