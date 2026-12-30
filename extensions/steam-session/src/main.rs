//! Runs Steam as a background service of the session and launches games with it.

use std::{
    env,
    ffi::OsString,
    fs,
    io::ErrorKind,
    os::unix::{fs::symlink, process::CommandExt},
    path::{Path, PathBuf},
    process::{Command, ExitCode, Stdio},
    sync::atomic::{AtomicBool, Ordering},
    thread::sleep,
    time::{Duration, Instant},
};

use nix::sys::signal::{signal, SigHandler, Signal};
use steam_session::{
    artwork, launch::Launch, notice, pending::{Pending, State}, process::{Owner, Processes}, questions::Questions,
    refused_marker, runtime_dir,
    vdf::{parse_shortcuts, parse_text, Value},
    window::Display,
};
use x11rb::protocol::xproto::Window;

const USAGE: &str = "usage: steam-session owner | start | release | stop | list | show | pids [app id] | run <app id> <game id> | cancel <app id> | kill <app id> | configure <app id> <window app id> <name>";
const POLL_TIME: Duration = Duration::from_millis(250);
const KILL_POLL_TIME: Duration = Duration::from_millis(50);
/// A game can start another process of Steam, for example after its first setup
const RESTART_TIME: Duration = Duration::from_secs(3);
/// How long the kernel may take to end the processes of a game
const KILL_TIME: Duration = Duration::from_secs(5);
/// Steam shows a question within this time, unless the user has closed it
const QUESTION_TIME: Duration = Duration::from_secs(20);
const SHUTDOWN_TIME: Duration = Duration::from_secs(20);
const WINDOW_TIME: Duration = Duration::from_secs(20);
const CLOSE_TIME: Duration = Duration::from_secs(2);
/// Content of Steam that is not a game and does not say so in a file
const REDISTRIBUTABLES: u64 = 228980;

static IS_STOPPING: AtomicBool = AtomicBool::new(false);

fn main() -> ExitCode {
    let args: Vec<String> = env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    let result = match args[..] {
        ["owner"] => print_owner(),
        ["start"] => start(),
        ["release"] => release(),
        ["stop"] => stop(),
        ["list"] => list(),
        ["show"] => show(),
        ["pids"] => print_client_pids(),
        ["pids", app_id] => print_game_pids(app_id),
        ["run", app_id, game_id] => run(app_id, game_id),
        ["cancel", app_id] => cancel(app_id),
        ["kill", app_id] => kill(app_id),
        ["configure", app_id, window_app_id, name] => configure(app_id, window_app_id, name),
        _ => Err(USAGE.to_string()),
    };
    let Err(error) = result else {
        return ExitCode::SUCCESS;
    };
    notice(&error);
    ExitCode::FAILURE
}

fn print_owner() -> Result<(), String> {
    match Processes::read().steam_owner() {
        Owner::None => println!("none"),
        Owner::Session(pid) => println!("session {pid}"),
        Owner::Other(pid) => println!("other {pid}"),
    }
    Ok(())
}

/// Replace this process with Steam. Games inherit its environment, so the directory with the
/// replacement for Gamescope only affects this instance of Steam.
fn start() -> Result<(), String> {
    match Processes::read().steam_owner() {
        Owner::None => {}
        Owner::Session(_) => return Ok(()),
        // The user is asked when a game is launched
        Owner::Other(_) => {
            eprintln!("openxmbui: {}", other_steam());
            return Ok(());
        }
    }
    if Processes::read().session().is_none() {
        return Err("Steam is only started inside of a Gamescope session".into());
    }
    let dir = create_bin_dir().map_err(|error| format!("Unable to prepare Steam: {error}"))?;
    let mut path = dir.into_os_string();
    path.push(":");
    path.push(env::var_os("PATH").unwrap_or_default());

    let mut words: Vec<OsString> = vec!["steam".into(), "-silent".into()];
    if prefers_other_gpu() {
        words.splice(0..0, ["switcherooctl".into(), "launch".into()]);
    }
    let mut command = Command::new(&words[0]);
    command.args(&words[1..]).env("PATH", path).env_remove("OPENXMBUI_ID");
    // With this from Gamescope, Steam expects to run on the display before the one of the games.
    // It already runs on the display of the games here, so they would get one that does not exist.
    command.env_remove("STEAM_MULTIPLE_XWAYLANDS");
    set_overlay(&mut command);
    Err(format!("Unable to start Steam: {}", command.exec()))
}

/// Steam does not load its overlay into games, unless the user wants it. Any value of the
/// variable turns the overlay off.
fn set_overlay(command: &mut Command) {
    if env::var_os("OPENXMBUI_STEAM_OVERLAY").is_some_and(|value| value == "1") {
        command.env_remove("SUPPRESS_STEAM_OVERLAY");
        return;
    }
    command.env("SUPPRESS_STEAM_OVERLAY", "1");
}

/// Create a directory that only contains the replacement for Gamescope
fn create_bin_dir() -> std::io::Result<PathBuf> {
    let program = env::current_exe()?.with_file_name("gamescope-compat");
    fs::metadata(&program)?;
    let dir = runtime_dir().join("steam-bin");
    fs::create_dir_all(&dir)?;
    let link = dir.join("gamescope");
    if fs::symlink_metadata(&link).is_ok() {
        fs::remove_file(&link)?;
    }
    symlink(program, link)?;
    Ok(dir)
}

/// Desktops start Steam on the faster GPU if its desktop file asks for that, and games
/// inherit the choice. This does the same.
fn prefers_other_gpu() -> bool {
    let file = fs::read_to_string("/usr/share/applications/steam.desktop").unwrap_or_default();
    let path = env::var_os("PATH").unwrap_or_default();
    let has_tool = env::split_paths(&path).any(|dir| dir.join("switcherooctl").exists());
    has_tool && file.lines().any(|line| line.trim() == "PrefersNonDefaultGPU=true")
}

/// Close the client of the desktop, after the user has agreed to it
fn release() -> Result<(), String> {
    let processes = Processes::read();
    if !matches!(processes.steam_owner(), Owner::Other(_)) {
        return Ok(());
    }
    if processes.has_steam_game() {
        return Err("A game of Steam is running on the desktop".into());
    }
    shut_down()
}

fn stop() -> Result<(), String> {
    let Owner::Session(_) = Processes::read().steam_owner() else {
        return Ok(());
    };
    shut_down()
}

fn shut_down() -> Result<(), String> {
    steam(&["-shutdown"])?;
    let start = Instant::now();
    while start.elapsed() < SHUTDOWN_TIME {
        if Processes::read().steam_owner() == Owner::None {
            return Ok(());
        }
        sleep(POLL_TIME);
    }
    Err("Steam did not stop in time".into())
}

/// Launch a game and stay until it has ended. SIGTERM ends the game, but not Steam. If the game
/// does not exist yet, this ends at once and leaves the launch to [`cancel`].
fn run(app_id: &str, game_id: &str) -> Result<(), String> {
    let app_id: u32 = app_id.parse().map_err(|_| USAGE)?;
    let game_id: u64 = game_id.parse().map_err(|_| USAGE)?;
    let client = match Processes::read().steam_owner() {
        Owner::Session(client) => client,
        Owner::Other(_) => return Err(other_steam()),
        Owner::None => return Err("Steam is not running".into()),
    };
    handle_termination()?;
    let _ = fs::remove_file(refused_marker());
    let questions = Questions::new(app_id)?;

    wait_for_stopped_game(app_id);
    let old = Pending::take(app_id, State::Cancelled, State::Wanted)
        .or_else(|| Pending::take(app_id, State::Wanted, State::Wanted))
        .filter(|pending| pending.client == client);
    let is_resumed = old.is_some();
    let pending = match old {
        Some(pending) => pending,
        None => Pending::create(app_id, client, Launch::position())
            .map_err(|error| format!("Unable to remember the launch: {error}"))?,
    };
    if IS_STOPPING.load(Ordering::Relaxed) && !is_resumed {
        pending.remove(State::Wanted);
        return Ok(());
    }
    let url = format!("steam://rungameid/{game_id}");
    if !is_resumed && Processes::read().steam_game(app_id).is_none() {
        steam(&[&url])?;
    }
    follow(app_id, &url, is_resumed, &pending, questions)
}

/// A game that was cancelled just before may still be ending
fn wait_for_stopped_game(app_id: u32) {
    let mut signaled = vec![];
    while let Some(pending) = Pending::take(app_id, State::Stopping, State::Stopping) {
        let processes = Processes::read();
        let Some(game) = processes.steam_game(app_id) else {
            pending.remove(State::Stopping);
            return;
        };
        if IS_STOPPING.load(Ordering::Relaxed) {
            processes.signal_game(game, Signal::SIGTERM, &mut signaled);
        }
        sleep(POLL_TIME);
    }
}

fn follow(
    app_id: u32,
    url: &str,
    mut is_resumed: bool,
    pending: &Pending,
    mut questions: Questions,
) -> Result<(), String> {
    let mut launch = Launch::follow(app_id, pending.position);
    let mut last_seen = None;
    let mut is_signaled = false;
    loop {
        sleep(POLL_TIME);
        let processes = Processes::read();
        let game = processes.steam_game(app_id);
        if game.is_some() {
            last_seen = Some(Instant::now());
            pending.remove(State::Wanted);
        }
        if processes.steam_owner() == Owner::None {
            pending.remove(State::Wanted);
            return Err("Steam was closed".into());
        }
        if IS_STOPPING.load(Ordering::Relaxed) {
            let Some(game) = game else {
                let is_restarting = last_seen.is_some_and(|time| time.elapsed() < RESTART_TIME);
                if is_restarting && !is_signaled {
                    continue;
                }
                return Ok(());
            };
            if !is_signaled {
                processes.signal_game(game, Signal::SIGTERM, &mut vec![]);
                is_signaled = true;
            }
            continue;
        }
        if last_seen.is_some_and(|time| time.elapsed() > RESTART_TIME) {
            return Ok(());
        }
        if last_seen.is_some() {
            questions.hide();
            continue;
        }
        let is_answered = questions.update(&mut launch);
        let has_ended = launch.completed_time().is_some_and(|time| time > RESTART_TIME);
        if !is_answered || has_ended || refused_marker().exists() {
            pending.remove(State::Wanted);
            let error = launch.error().map(|error| format!("Steam did not start the game: {error}"));
            return error.map_or(Ok(()), Err);
        }
        // The question of a cancelled launch may be gone, and nothing would happen anymore
        let is_waiting = launch.waiting_time().is_some_and(|time| time > QUESTION_TIME);
        if is_resumed && is_waiting && !questions.is_shown() {
            is_resumed = false;
            steam(&[url])?;
        }
    }
}

/// Follow a launch that nobody waits for anymore, and stop the game if it still starts. Steam
/// can not cancel a launch. This ends if the user launches the game again.
fn cancel(app_id: &str) -> Result<(), String> {
    let app_id: u32 = app_id.parse().map_err(|_| USAGE)?;
    let Some(pending) = Pending::take(app_id, State::Wanted, State::Cancelled) else {
        return Ok(());
    };
    let mut launch = Launch::follow(app_id, pending.position);
    while pending.is(State::Cancelled) {
        let processes = Processes::read();
        launch.update();
        let has_ended = launch.completed_time().is_some_and(|time| time > RESTART_TIME);
        let is_over = has_ended || launch.error().is_some() || launch.is_replaced();
        if is_over || processes.steam_owner() != Owner::Session(pending.client) {
            pending.remove(State::Cancelled);
            return Ok(());
        }
        if let Some(game) = processes.steam_game(app_id) {
            // Fails if the user has launched the game again just now
            if Pending::take(app_id, State::Cancelled, State::Stopping).is_some() {
                stop_unwanted(processes.identity(game), app_id);
                pending.remove(State::Stopping);
            }
            return Ok(());
        }
        sleep(POLL_TIME);
    }
    Ok(())
}

/// Ask all processes of a game to exit, also those that it still starts, and wait for them
fn stop_unwanted(game: Option<(i32, u64)>, app_id: u32) {
    let mut signaled = vec![];
    loop {
        let processes = Processes::read();
        let current = processes.steam_game(app_id).and_then(|pid| processes.identity(pid));
        let Some((pid, _)) = current.filter(|_| current == game) else {
            return;
        };
        processes.signal_game(pid, Signal::SIGTERM, &mut signaled);
        sleep(POLL_TIME);
    }
}

/// End all processes of a game at once, after the user has asked for it a second time
fn kill(app_id: &str) -> Result<(), String> {
    let app_id: u32 = app_id.parse().map_err(|_| USAGE)?;
    let start = Instant::now();
    let mut game = None;
    while start.elapsed() < KILL_TIME {
        let processes = Processes::read();
        let current = processes.steam_game(app_id).and_then(|pid| processes.identity(pid));
        let Some((pid, _)) = current.filter(|_| game.is_none() || current == game) else {
            return Ok(());
        };
        game = current;
        // Processes can start others until all of them have ended
        processes.signal_game(pid, Signal::SIGKILL, &mut vec![]);
        sleep(KILL_POLL_TIME);
    }
    Err("The game could not be ended".into())
}

/// Open the window of the client. This process stands for the window, so it stays until the
/// launcher closes it.
fn show() -> Result<(), String> {
    let Owner::Session(_) = Processes::read().steam_owner() else {
        return Err("Steam is not running in this session".into());
    };
    steam(&["steam://open/main"])?;
    while matches!(Processes::read().steam_owner(), Owner::Session(_)) {
        sleep(POLL_TIME);
    }
    Ok(())
}

/// Open the controller settings of a game, and stay until their window is closed. SIGTERM
/// closes it. The game does not start.
fn configure(app_id: &str, window_app_id: &str, name: &str) -> Result<(), String> {
    let app_id: u32 = app_id.parse().map_err(|_| USAGE)?;
    let window_app_id: u32 = window_app_id.parse().map_err(|_| USAGE)?;
    let Owner::Session(_) = Processes::read().steam_owner() else {
        return Err("Steam is not running in this session".into());
    };
    handle_termination()?;
    let display = Display::open()?;
    steam(&[&format!("steam://currentcontrollerconfig/{app_id}")])?;

    let start = Instant::now();
    let window = loop {
        sleep(POLL_TIME);
        let windows = display.windows().map_err(|error| error.to_string())?;
        // The title has the name of the game and something else in every language
        let is_wanted = |title: &str| title.contains(name) && title != name;
        if let Some((window, _)) = windows.iter().find(|(_, title)| is_wanted(title)) {
            break *window;
        }
        if IS_STOPPING.load(Ordering::Relaxed) {
            return Ok(());
        }
        if start.elapsed() > WINDOW_TIME {
            let titles: Vec<&str> = windows.iter().map(|(_, title)| title.as_str()).collect();
            eprintln!("openxmbui: no controller settings for {name} in {titles:?}");
            return Err("Steam did not open its controller settings".into());
        }
    };
    let result = wait_for_close(&display, window, window_app_id);
    let _ = display.clear_active();
    result
}

fn wait_for_close(display: &Display, window: Window, app_id: u32) -> Result<(), String> {
    let mut stopping_since: Option<Instant> = None;
    while display.is_visible(window) {
        // These fail if the window was closed just now
        let _ = display.set_app_id(window, app_id);
        let _ = display.set_active(window);
        if IS_STOPPING.load(Ordering::Relaxed) && stopping_since.is_none() {
            stopping_since = Some(Instant::now());
            let _ = display.close(window);
        }
        if stopping_since.is_some_and(|since| since.elapsed() > CLOSE_TIME) {
            return Err("Steam did not close its controller settings".into());
        }
        sleep(POLL_TIME);
    }
    Ok(())
}

fn handle_termination() -> Result<(), String> {
    let handler = SigHandler::Handler(on_terminate);
    let result = unsafe { signal(Signal::SIGTERM, handler) };
    result.map(|_| ()).map_err(|error| error.to_string())
}

extern "C" fn on_terminate(_: i32) {
    IS_STOPPING.store(true, Ordering::Relaxed);
}

/// Send a command to the running client
fn steam(args: &[&str]) -> Result<(), String> {
    let mut command = Command::new("steam");
    command.args(args).stdin(Stdio::null()).stdout(Stdio::null());
    let result = command.spawn().and_then(|mut child| child.wait());
    result.map(|_| ()).map_err(|error| format!("Unable to run steam: {error}"))
}

fn other_steam() -> String {
    "Steam is already running on the desktop. Games would start there, so close it first.".into()
}

fn print_client_pids() -> Result<(), String> {
    Processes::read().steam_client().iter().for_each(|pid| println!("{pid}"));
    Ok(())
}

fn print_game_pids(app_id: &str) -> Result<(), String> {
    let processes = Processes::read();
    if let Some(game) = processes.steam_game(app_id.parse().map_err(|_| USAGE)?) {
        processes.descendants(game).iter().for_each(|pid| println!("{pid}"));
    }
    Ok(())
}

/// Print the installed games and shortcuts: app ID, game ID, name, warning, icons, and after an
/// empty field the backgrounds. There can be any number of images of both kinds, and the first
/// one that can be read should be used.
fn list() -> Result<(), String> {
    let home = PathBuf::from(env::var_os("HOME").unwrap_or_default());
    let root = home.join(".steam/steam");
    let config = user_config(&root);
    let read = |name: &str| fs::read_to_string(config.join(name)).unwrap_or_default();
    let local = parse_text(&read("localconfig.vdf"));
    let apps = ["userlocalconfigstore", "software", "valve", "steam", "apps"];

    let folders = fs::read_to_string(root.join("steamapps/libraryfolders.vdf"));
    let folders = parse_text(&folders.unwrap_or_default());
    let folders = folders.get(&["libraryfolders"]).cloned();
    for (_, folder) in folders.iter().flat_map(Value::children) {
        let path = Path::new(folder.text(&["path"])).join("steamapps");
        for entry in fs::read_dir(&path).into_iter().flatten().flatten() {
            let file = entry.path();
            if file.extension().is_none_or(|extension| extension != "acf") {
                continue;
            }
            let manifest = parse_text(&fs::read_to_string(file).unwrap_or_default());
            let id = manifest.number(&["appstate", "appid"]);
            let content = path.join("common").join(manifest.text(&["appstate", "installdir"]));
            let is_tool = content.join("toolmanifest.vdf").exists() || id == REDISTRIBUTABLES;
            // The flag 4 means that the game is completely installed
            let is_installed = manifest.number(&["appstate", "stateflags"]) & 4 != 0;
            if is_tool || !is_installed {
                continue;
            }
            let key = id.to_string();
            let launch_options = local.get(&apps).map(|a| a.text(&[&key, "launchoptions"]));
            let icons = artwork::icons_of_game(&home, &root, &config, id);
            let heroes = artwork::heroes(&root, &config, id);
            let name = manifest.text(&["appstate", "name"]);
            print_game(id, id, name, launch_options.unwrap_or(""), &icons, &heroes);
        }
    }

    print_shortcuts(&root, &config);
    Ok(())
}

/// Print the games that the user has added to Steam. The file only exists if there are any.
fn print_shortcuts(root: &Path, config: &Path) {
    let path = config.join("shortcuts.vdf");
    let data = match fs::read(&path) {
        Ok(data) => data,
        Err(error) if error.kind() == ErrorKind::NotFound => return,
        Err(error) => {
            eprintln!("openxmbui: Unable to read {}: {error}", path.display());
            return;
        }
    };
    let (shortcuts, is_complete) = parse_shortcuts(&data);
    if !is_complete {
        let count = shortcuts.len();
        eprintln!("openxmbui: {} is damaged after {count} shortcuts", path.display());
    }
    for shortcut in shortcuts {
        let id = shortcut.number(&["appid"]);
        let name = shortcut.text(&["appname"]);
        // Other programs can add shortcuts without an ID. Steam replaces it when it starts.
        if id == 0 {
            eprintln!("openxmbui: The shortcut {name:?} has no ID until Steam was restarted");
            continue;
        }
        if shortcut.number(&["ishidden"]) == 0 {
            let options = shortcut.text(&["launchoptions"]);
            let icons = artwork::icons_of_shortcut(config, id, &shortcut);
            let heroes = artwork::heroes(root, config, id);
            print_game(id, id << 32 | 0x0200_0000, name, options, &icons, &heroes);
        }
    }
}

fn print_game(app_id: u64, game_id: u64, name: &str, launch_options: &str, icons: &[PathBuf], heroes: &[PathBuf]) {
    let warning = if uses_gamescope_path(launch_options) {
        "The launch options contain a path to Gamescope, so a second one will start"
    } else {
        ""
    };
    let name = name.replace(['\t', '\n'], " ");
    let separator = if heroes.is_empty() { "" } else { "\t" };
    let (icons, heroes) = (to_fields(icons), to_fields(heroes));
    println!("{app_id}\t{game_id}\t{name}\t{warning}{icons}{separator}{heroes}");
}

fn to_fields(paths: &[PathBuf]) -> String {
    let paths = paths.iter().filter_map(|path| path.to_str());
    paths.filter(|path| !path.contains(['\t', '\n'])).map(|path| format!("\t{path}")).collect()
}

/// The replacement is only found by name, not if the options contain a path
fn uses_gamescope_path(launch_options: &str) -> bool {
    let words = launch_options.split(|c: char| c.is_whitespace() || "\"';&|()=".contains(c));
    words.into_iter().any(|word| word.ends_with("/gamescope"))
}

/// The settings of the user who logged in last
fn user_config(root: &Path) -> PathBuf {
    const FIRST_ID: u64 = 76561197960265728;
    let users = fs::read_to_string(root.join("config/loginusers.vdf")).unwrap_or_default();
    let users = parse_text(&users);
    let users = users.get(&["users"]).cloned();
    let users = users.iter().flat_map(Value::children);
    let recent = users.max_by_key(|user| user.1.number(&["timestamp"]));
    let id = recent.and_then(|user| user.0.parse::<u64>().ok()).unwrap_or(FIRST_ID);
    root.join("userdata").join((id - FIRST_ID).to_string()).join("config")
}
