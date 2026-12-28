//! Remembers launches that Steam has not finished, because it can not cancel them. A file for
//! each game says who is responsible for it, and only one process can rename it.

use std::{fs, io, path::PathBuf};

use crate::runtime_dir;

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum State {
    /// The user waits for the game, or the process that did so has ended
    Wanted,
    /// The game will be stopped once it exists, unless the user launches it again
    Cancelled,
    /// The game exists and is being stopped
    Stopping,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Pending {
    app_id: u32,
    /// The client that launches the game. The launch ends with it.
    pub client: i32,
    /// Where the launch begins in the log of the client
    pub position: u64,
}

impl Pending {
    pub fn create(app_id: u32, client: i32, position: u64) -> io::Result<Self> {
        fs::create_dir_all(runtime_dir())?;
        // Other processes never see an incomplete file
        let new = runtime_dir().join(format!("steam-launch-{app_id}-new"));
        fs::write(&new, format!("{client} {position}"))?;
        fs::rename(new, path(app_id, State::Wanted))?;
        Ok(Self { app_id, client, position })
    }

    /// Change the state of a launch. Returns nothing if it is not in the given one.
    pub fn take(app_id: u32, from: State, to: State) -> Option<Self> {
        fs::rename(path(app_id, from), path(app_id, to)).ok()?;
        let text = fs::read_to_string(path(app_id, to)).ok()?;
        let (client, position) = text.split_once(' ')?;
        Some(Self { app_id, client: client.parse().ok()?, position: position.parse().ok()? })
    }

    pub fn is(&self, state: State) -> bool {
        path(self.app_id, state).exists()
    }

    pub fn remove(&self, state: State) {
        let _ = fs::remove_file(path(self.app_id, state));
    }
}

fn path(app_id: u32, state: State) -> PathBuf {
    let name = match state {
        State::Wanted => "wanted",
        State::Cancelled => "cancelled",
        State::Stopping => "stopping",
    };
    runtime_dir().join(format!("steam-launch-{app_id}-{name}"))
}
