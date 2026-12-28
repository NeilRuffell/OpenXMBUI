//! Uses a display without access to the one of the user

use std::{
    env,
    path::Path,
    process::{Child, Command, Stdio},
    thread::sleep,
    time::{Duration, Instant},
};

use steam_session::window;
use x11rb::{
    connection::Connection,
    protocol::xproto::{AtomEnum, ConnectionExt as _, CreateWindowAux, PropMode, Window, WindowClass},
    rust_connection::RustConnection,
    wrapper::ConnectionExt as _,
    COPY_DEPTH_FROM_PARENT,
};

#[path = "../../core/src/gamescope/guard.rs"]
mod guard;

const DISPLAY: &str = ":9";
const MENU: u32 = 769;
const CLIENT: u32 = 7770;
const TIMEOUT: Duration = Duration::from_secs(5);

struct Display {
    connection: RustConnection,
    root: Window,
    server: Child,
}

impl Display {
    fn start() -> Self {
        let mut command = Command::new("/usr/bin/Xvfb");
        command.args([DISPLAY, "-screen", "0", "640x480x24", "-nolisten", "tcp", "-noreset", "-extension", "GLX"]);
        let server = command.stderr(Stdio::null()).spawn().unwrap();
        let start = Instant::now();
        loop {
            if let Ok((connection, screen)) = x11rb::connect(Some(DISPLAY)) {
                let root = connection.setup().roots[screen].root;
                return Self { connection, root, server };
            }
            assert!(start.elapsed() < TIMEOUT, "the display did not start");
            sleep(Duration::from_millis(20));
        }
    }

    fn create_window(&self) -> Window {
        let window = self.connection.generate_id().unwrap();
        let (class, attributes) = (WindowClass::INPUT_OUTPUT, CreateWindowAux::new());
        let request = self.connection.create_window(
            COPY_DEPTH_FROM_PARENT, window, self.root, 0, 0, 640, 480, 0, class, 0, &attributes,
        );
        request.unwrap().check().unwrap();
        window
    }

    fn atom(&self, name: &str) -> u32 {
        let request = self.connection.intern_atom(false, name.as_bytes()).unwrap();
        request.reply().unwrap().atom
    }

    fn set(&self, window: Window, name: &str, value: u32) {
        let (mode, name, kind) = (PropMode::REPLACE, self.atom(name), AtomEnum::CARDINAL);
        let request = self.connection.change_property32(mode, window, name, kind, &[value]);
        request.unwrap().check().unwrap();
    }

    fn get(&self, window: Window, name: &str) -> Option<u32> {
        let (name, kind) = (self.atom(name), AtomEnum::CARDINAL);
        let request = self.connection.get_property(false, window, name, kind, 0, 1).unwrap();
        request.reply().unwrap().value32().and_then(|mut values| values.next())
    }

    fn expect(&self, window: Window, name: &str, value: Option<u32>) {
        let start = Instant::now();
        while self.get(window, name) != value {
            assert!(start.elapsed() < TIMEOUT, "{name} is {:?}", self.get(window, name));
            sleep(Duration::from_millis(5));
        }
    }
}

impl Drop for Display {
    fn drop(&mut self) {
        let _ = self.server.kill();
        let _ = self.server.wait();
    }
}

fn run_isolated(test: &str) {
    let tools = ["/usr/bin/bwrap", "/usr/bin/Xvfb"];
    if !tools.iter().all(|tool| Path::new(tool).exists()) {
        eprintln!("Skipped, because this requires {tools:?}");
        return;
    }
    let output = Command::new("/usr/bin/bwrap")
        .args(["--unshare-all", "--die-with-parent", "--new-session", "--clearenv"])
        .args(["--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc"])
        .args(["--tmpfs", "/run", "--tmpfs", "/tmp", "--tmpfs", "/home", "--dir", "/tmp/.X11-unix"])
        .args(["--setenv", "DISPLAY", DISPLAY])
        .args(["--ro-bind".as_ref(), env::current_exe().unwrap().as_os_str(), "/run/test".as_ref()])
        .args(["/usr/bin/timeout", "30", "/run/test", "--ignored", "--exact", test])
        .output()
        .unwrap();
    let text = String::from_utf8_lossy(&output.stdout);
    assert!(output.status.success() && text.contains("1 passed"), "{text}");
}

#[test]
fn windows_of_steam_never_have_the_id_of_the_menu() {
    run_isolated("inner_windows");
}

#[test]
fn composition_stays_forced() {
    run_isolated("inner_composition");
}

#[test]
fn notifications_are_no_questions() {
    run_isolated("inner_questions");
}

#[test]
#[ignore = "started by another test in its own namespace"]
fn inner_windows() {
    let display = Display::start();
    let old = display.create_window();
    display.set(old, "STEAM_BIGPICTURE", 1);
    guard::replace_app_id(DISPLAY, MENU, CLIENT).unwrap();
    display.expect(old, "STEAM_BIGPICTURE", None);
    display.expect(old, "STEAM_GAME", Some(CLIENT));

    // The order of the window for updates of Steam, also after the client was started again
    for _ in 0..3 {
        let window = display.create_window();
        display.set(window, "STEAM_BIGPICTURE", 1);
        display.set(window, "STEAM_GAME", MENU);
        display.expect(window, "STEAM_BIGPICTURE", None);
        display.expect(window, "STEAM_GAME", Some(CLIENT));
        display.connection.destroy_window(window).unwrap().check().unwrap();
    }

    // The app ID may be set first, or the mark may come back
    let window = display.create_window();
    for _ in 0..3 {
        display.set(window, "STEAM_GAME", MENU);
        display.set(window, "STEAM_BIGPICTURE", 1);
        display.expect(window, "STEAM_BIGPICTURE", None);
        display.expect(window, "STEAM_GAME", Some(CLIENT));
    }

    // Other apps keep their ID, like a question that is shown as a window of its game
    let game = display.create_window();
    display.set(game, "STEAM_GAME", 892970);
    display.set(window, "STEAM_GAME", MENU);
    display.expect(window, "STEAM_GAME", Some(CLIENT));
    assert_eq!(display.get(game, "STEAM_GAME"), Some(892970));
}

#[test]
#[ignore = "started by another test in its own namespace"]
fn inner_composition() {
    const NAME: &str = "GAMESCOPE_COMPOSITE_FORCE";
    let display = Display::start();
    guard::force_composition(DISPLAY).unwrap();
    display.expect(display.root, NAME, Some(1));
    for _ in 0..20 {
        display.set(display.root, NAME, 0);
        display.expect(display.root, NAME, Some(1));
    }
    let name = display.atom(NAME);
    display.connection.delete_property(display.root, name).unwrap().check().unwrap();
    display.expect(display.root, NAME, Some(1));
}

#[test]
#[ignore = "started by another test in its own namespace"]
fn inner_questions() {
    let display = Display::start();
    let create = |kind: &str, app_id: u32| {
        let window = display.create_window();
        display.set(window, "STEAM_GAME", app_id);
        let (name, kind) = (display.atom("_NET_WM_WINDOW_TYPE"), display.atom(kind));
        let mode = PropMode::REPLACE;
        let request = display.connection.change_property32(mode, window, name, AtomEnum::ATOM, &[kind]);
        request.unwrap().check().unwrap();
        display.connection.map_window(window).unwrap().check().unwrap();
        window
    };
    let question = create("_NET_WM_WINDOW_TYPE_NORMAL", CLIENT);
    let dialog = create("_NET_WM_WINDOW_TYPE_DIALOG", CLIENT);
    create("_NET_WM_WINDOW_TYPE_UTILITY", CLIENT);
    create("_NET_WM_WINDOW_TYPE_NOTIFICATION", CLIENT);
    create("_NET_WM_WINDOW_TYPE_NORMAL", 892970);
    let windows = window::Display::open().unwrap().client_dialogs().unwrap();
    assert_eq!(windows, [question, dialog]);
}
