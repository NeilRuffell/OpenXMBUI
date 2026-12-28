use std::{
    env, fs,
    path::{Path, PathBuf},
};

use nix::unistd::getuid;

/// The login session of this process. Its controllers belong to somebody else while it is
/// in the background.
pub struct LoginSession {
    path: Option<PathBuf>,
}

impl LoginSession {
    /// Uses the session of the environment, or else the graphical session of the user. This
    /// does not contact any service.
    pub fn from_env() -> Self {
        let id = env::var("XDG_SESSION_ID").unwrap_or_else(|_| {
            let user = Path::new("/run/systemd/users").join(getuid().to_string());
            let state = fs::read_to_string(user).unwrap_or_default();
            get_value(&state, "DISPLAY").to_string()
        });
        Self::new(PathBuf::from("/run/systemd/sessions").join(id))
    }

    /// Sessions that systemd does not know are always active
    pub fn new(path: PathBuf) -> Self {
        Self {
            path: path.is_file().then_some(path),
        }
    }

    /// Returns false after a switch to another session, and after a logout
    pub fn is_active(&self) -> bool {
        let Some(path) = self.path.as_ref() else {
            return true;
        };
        let state = fs::read_to_string(path).unwrap_or_default();
        get_value(&state, "ACTIVE") == "1"
    }
}

fn get_value<'a>(state: &'a str, name: &str) -> &'a str {
    let mut values = state.lines().filter_map(|line| line.split_once('='));
    values.find(|v| v.0 == name).map(|v| v.1).unwrap_or_default()
}
