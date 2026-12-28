//! Reads the process tree. Only uses files in /proc that every user can read, because the
//! environment of a process with another group is not readable.

use std::{
    collections::HashMap,
    env, fs,
    os::unix::fs::MetadataExt,
    path::{Path, PathBuf},
};

use nix::{
    sys::signal::{kill, Signal},
    unistd::{getuid, Pid},
};

#[derive(Debug)]
pub struct Process {
    pub parent: i32,
    pub name: String,
    pub args: Vec<String>,
}

/// All processes of the user
#[derive(Debug)]
pub struct Processes(HashMap<i32, Process>);

/// Who started the Steam client that is running
#[derive(Debug, PartialEq)]
pub enum Owner {
    None,
    /// Steam with this process ID belongs to the Gamescope session of this program
    Session(i32),
    Other(i32),
}

impl Processes {
    pub fn read() -> Self {
        let uid = getuid().as_raw();
        let mut processes = HashMap::new();
        for entry in fs::read_dir("/proc").into_iter().flatten().flatten() {
            let Some(pid) = entry.file_name().to_str().and_then(|name| name.parse().ok()) else {
                continue;
            };
            if !entry.metadata().is_ok_and(|data| data.uid() == uid) {
                continue;
            }
            if let Some(process) = read_process(pid) {
                processes.insert(pid, process);
            }
        }
        Self(processes)
    }

    fn ancestors(&self, pid: i32) -> impl Iterator<Item = i32> + '_ {
        let parent = |pid: &i32| self.0.get(pid).map(|process| process.parent);
        std::iter::successors(parent(&pid), parent)
    }

    pub fn is_descendant(&self, pid: i32, ancestor: i32) -> bool {
        self.ancestors(pid).any(|other| other == ancestor)
    }

    pub fn descendants(&self, pid: i32) -> Vec<i32> {
        let pids = self.0.keys().copied();
        pids.filter(|other| self.is_descendant(*other, pid)).collect()
    }

    /// The compositor that this program runs in
    pub fn session(&self) -> Option<i32> {
        let this = std::process::id() as i32;
        self.ancestors(this).find(|pid| {
            let name = self.0.get(pid).map(|process| process.name.as_str());
            matches!(name, Some("gamescope" | "gamescope-wl"))
        })
    }

    /// Find the Steam client that uses the home directory of this program. Only one can run
    /// at a time, and it receives the commands of others. The start script counts, because
    /// Steam may still be updating.
    pub fn steam_owner(&self) -> Owner {
        let home = PathBuf::from(env::var_os("HOME").unwrap_or_default());
        let root = fs::canonicalize(home.join(".steam/root")).unwrap_or_else(|_| home.clone());
        let is_steam = |process: &Process| {
            let mut paths = process.args.iter().take(2).map(Path::new);
            paths.any(|path| {
                let is_client = process.name == "steam" || path.ends_with("steam.sh");
                is_client && (path.starts_with(&home) || path.starts_with(&root))
            })
        };
        let steam: Vec<i32> = self.0.iter().filter(|p| is_steam(p.1)).map(|p| *p.0).collect();
        let Some(first) = steam.iter().min() else {
            return Owner::None;
        };
        let in_session = |pid: &i32| self.session().is_some_and(|s| self.is_descendant(*pid, s));
        match steam.iter().find(|pid| !in_session(pid)) {
            Some(other) => Owner::Other(*other),
            None => Owner::Session(*first),
        }
    }

    /// The processes that Steam starts for games, which are the parents of everything else.
    /// They are not always children of the client, because it runs in a container. The
    /// launcher uses the same kind of process for this program.
    fn steam_games(&self) -> Vec<i32> {
        let Some(session) = self.session() else {
            return vec![];
        };
        let games = self.0.iter().filter(|p| is_steam_game(p.1) && self.is_descendant(*p.0, session));
        games.map(|p| *p.0).collect()
    }

    /// Whether a game is running anywhere, also outside of this session
    pub fn has_steam_game(&self) -> bool {
        self.0.values().any(is_steam_game)
    }

    pub fn steam_game(&self, app_id: u32) -> Option<i32> {
        let wanted = format!("AppId={app_id}");
        let mut games = self.steam_games().into_iter();
        games.find(|pid| self.0[pid].args.get(2).is_some_and(|arg| *arg == wanted))
    }

    /// Processes of the client without those of games
    pub fn steam_client(&self) -> Vec<i32> {
        let Owner::Session(steam) = self.steam_owner() else {
            return vec![];
        };
        let games = self.steam_games();
        let is_client = |pid: &i32| !games.iter().any(|g| g == pid || self.is_descendant(*pid, *g));
        let mut pids = self.descendants(steam);
        pids.push(steam);
        pids.into_iter().filter(is_client).collect()
    }
}

fn is_steam_game(process: &Process) -> bool {
    process.name == "reaper"
        && process.args.get(1).is_some_and(|arg| arg == "SteamLaunch")
        && !process.args.iter().any(|arg| arg.ends_with("/steam-session"))
}

pub fn send(pids: &[i32], signal: Signal) {
    for pid in pids {
        let _ = kill(Pid::from_raw(*pid), signal);
    }
}

fn read_process(pid: i32) -> Option<Process> {
    let stat = fs::read_to_string(format!("/proc/{pid}/stat")).ok()?;
    // The name is in parentheses and can contain any character
    let (start, rest) = stat.rsplit_once(") ")?;
    let mut fields = rest.split(' ');
    if fields.next()? == "Z" {
        return None;
    }
    let args = fs::read(format!("/proc/{pid}/cmdline")).unwrap_or_default();
    let args = args.split(|byte| *byte == 0);
    Some(Process {
        parent: fields.next()?.parse().ok()?,
        name: start.split_once('(')?.1.to_string(),
        args: args.map(|arg| String::from_utf8_lossy(arg).into_owned()).collect(),
    })
}
