use std::path::PathBuf;
use std::sync::mpsc::{channel, Receiver};
use std::time::{Duration, Instant};

use controller::client::{Client, Event};
use controller::device::{codes, DeviceInfo, RawEvent};
use controller::router::{Output, Router, Status};
use godot::classes::Resource;
use godot::global::Error;
use godot::prelude::*;
use tokio::task::JoinHandle;

use super::desktop_lock;
use crate::RUNTIME;

/// Set by automated tests, which must never use a real controller
const TEST_VARIABLE: &str = "OPENXMBUI_TEST";
const RESTART_INTERVAL: Duration = Duration::from_secs(2);

/// Simulated controllers that only exist in this process
struct Mock {
    router: Router,
    started_at: Instant,
    /// How many events apps would have received from every controller
    app_events: std::collections::HashMap<String, i64>,
}

impl Mock {
    fn event(&mut self, id: &str, kind: u16, code: u16, value: i32) {
        let event = RawEvent::new(kind, code, value);
        self.router.handle_event(id, event, self.started_at.elapsed());
    }
}

/// Gives this session exclusive use of the controllers of this computer.
///
/// A separate program, the controller broker, reads the controllers. It sends buttons to
/// this object while [member is_capturing] is set, and to apps otherwise. The guide button
/// is never sent to apps. This does not depend on the focus of the desktop.[br][br]
///
/// Apps only get filtered input if they are launched with [method get_launch_command].
#[derive(GodotClass)]
#[class(base=Resource)]
pub struct ControllerInstance {
    base: Base<Resource>,
    program: PathBuf,
    is_started: bool,
    client: Option<Client>,
    restart_at: Option<Instant>,
    mock: Option<Mock>,
    lock_rx: Option<Receiver<bool>>,
    lock_task: Option<JoinHandle<()>>,
    is_locked: bool,
    capturing: bool,

    /// Whether the user interface has input, instead of the running app
    #[allow(dead_code)]
    #[var(get = get_is_capturing, set = set_is_capturing)]
    is_capturing: bool,
}

#[godot_api]
impl ControllerInstance {
    /// Emitted when a button changes. If the user did not release it, for example because
    /// the controller was disconnected, it is cancelled.
    #[signal]
    fn button_changed(action: GString, is_pressed: bool, is_cancelled: bool, id: GString);

    /// Emitted when a controller was connected, disconnected, released or acquired
    #[signal]
    fn controllers_changed();

    /// Emitted when the result of [method get_readers] changes
    #[signal]
    fn readers_changed();

    /// Start to use controllers with the given program. Automated tests always get
    /// simulated ones.
    #[func]
    fn start(&mut self, program: GString) -> Error {
        if std::env::var_os(TEST_VARIABLE).is_some() {
            return self.start_mock();
        }
        if self.is_started {
            return Error::OK;
        }
        self.is_started = true;
        self.program = program.to_string().into();
        let (tx, rx) = channel();
        self.lock_rx = Some(rx);
        self.lock_task = Some(RUNTIME.spawn(desktop_lock::watch(tx)));
        self.start_client()
    }

    fn start_client(&mut self) -> Error {
        self.restart_at = None;
        match Client::start(&self.program, self.capturing) {
            Ok(mut client) => {
                client.set_locked(self.is_locked);
                self.client = Some(client);
                Error::OK
            }
            Err(e) => {
                log::error!("Unable to start the controller broker: {e}");
                self.restart_at = Some(Instant::now() + RESTART_INTERVAL);
                Error::ERR_CANT_CREATE
            }
        }
    }

    /// Start with simulated controllers, which are added by [method mock_connect]
    #[func]
    fn start_mock(&mut self) -> Error {
        self.stop();
        self.is_started = true;
        self.mock = Some(Mock {
            router: Router::new(self.capturing),
            started_at: Instant::now(),
            app_events: Default::default(),
        });
        Error::OK
    }

    /// Give all controllers back to the desktop. Apps that are still running are stopped.
    #[func]
    fn stop(&mut self) {
        self.is_started = false;
        self.client = None;
        self.restart_at = None;
        self.mock = None;
        self.lock_rx = None;
        self.is_locked = false;
        if let Some(task) = self.lock_task.take() {
            task.abort();
        }
    }

    /// Returns true between [method start] and [method stop], even if the broker has failed
    #[func]
    fn is_running(&self) -> bool {
        self.is_started
    }

    /// Returns true if apps can be launched without giving them access to the real controllers
    #[func]
    fn is_available(&self) -> bool {
        self.client.is_some() || self.mock.is_some()
    }

    /// Returns the start of the command line that launches an app, which is empty for
    /// simulated controllers. This must only be used if [method is_available] returns true.
    #[func]
    fn get_launch_command(&self) -> PackedStringArray {
        let Some(client) = self.client.as_ref() else {
            return PackedStringArray::new();
        };
        let program = self.program.to_string_lossy();
        let words = [&program, "run", client.holder(), "--"];
        words.iter().map(|word| GString::from(*word)).collect()
    }

    #[func]
    fn get_is_capturing(&self) -> bool {
        self.capturing
    }

    #[func]
    fn set_is_capturing(&mut self, is_capturing: bool) {
        self.capturing = is_capturing;
        if let Some(client) = self.client.as_mut() {
            client.set_capturing(is_capturing);
        }
        if let Some(mock) = self.mock.as_mut() {
            mock.router.set_capturing(is_capturing);
        }
    }

    /// Give a controller back to the desktop, or use it again. While it is released, the
    /// user can also hold its guide button to use it again.
    #[func]
    fn set_released(&mut self, id: GString, is_released: bool) {
        let id = id.to_string();
        if let Some(client) = self.client.as_mut() {
            client.set_released(&id, is_released);
        }
        if let Some(mock) = self.mock.as_mut() {
            mock.router.set_released(&id, is_released);
        }
    }

    /// Returns a description of every connected controller with the keys "id", "name",
    /// "is_virtual" and "is_acquired"
    #[func]
    fn get_controllers(&self) -> Array<VarDictionary> {
        let status: Vec<Status> = match (&self.client, &self.mock) {
            (Some(client), _) => client.status().to_vec(),
            (_, Some(mock)) => mock.router.status(),
            _ => vec![],
        };
        let controllers = status.into_iter();
        controllers
            .map(|c| {
                vdict! {
                    "id": c.id,
                    "name": c.name,
                    "is_virtual": c.is_virtual,
                    "is_acquired": c.is_acquired,
                }
            })
            .collect()
    }

    /// Returns the names of programs outside of this session that read the raw reports of
    /// a controller. They also receive the guide button, which can not be prevented.
    #[func]
    fn get_readers(&self) -> PackedStringArray {
        let readers = self.client.iter().flat_map(|client| client.readers());
        readers.map(|name| GString::from(name)).collect()
    }

    /// Emit signals for everything that happened. This has to be called every frame.
    #[func]
    fn process(&mut self) {
        if let Some(is_locked) = self.lock_rx.as_ref().and_then(|rx| rx.try_iter().last()) {
            self.is_locked = is_locked;
            log::info!("The desktop is {}", if is_locked { "locked" } else { "unlocked" });
            if let Some(client) = self.client.as_mut() {
                client.set_locked(is_locked);
            }
        }
        if self.restart_at.is_some_and(|time| Instant::now() >= time) {
            self.start_client();
        }
        for event in self.take_events() {
            match event {
                Event::Changed => self.signals().controllers_changed().emit(),
                Event::ReadersChanged => self.signals().readers_changed().emit(),
                Event::Button {
                    id,
                    action,
                    is_pressed,
                    is_cancelled,
                } => {
                    let (action, id) = (GString::from(&action), GString::from(&id));
                    self.signals()
                        .button_changed()
                        .emit(&action, is_pressed, is_cancelled, &id);
                }
            }
        }
    }

    fn take_events(&mut self) -> Vec<Event> {
        if let Some(mock) = self.mock.as_mut() {
            mock.router.tick(mock.started_at.elapsed());
            for (id, events) in mock.router.take_packets() {
                let count = events.iter().filter(|event| event.kind != codes::EV_SYN).count();
                *mock.app_events.entry(id).or_default() += count as i64;
            }
            return mock.router.take_outputs().into_iter().map(to_event).collect();
        }
        let Some(client) = self.client.as_mut() else {
            return vec![];
        };
        match client.take_events() {
            Ok(events) => events,
            Err(e) => {
                log::error!("The controller broker has ended, running apps lose their controllers: {e}");
                let mut events = client.cancel_pressed();
                events.push(Event::Changed);
                self.client = None;
                self.restart_at = Some(Instant::now() + RESTART_INTERVAL);
                events
            }
        }
    }

    /// Connect a simulated controller
    #[func]
    fn mock_connect(&mut self, id: GString, name: GString) {
        let info = DeviceInfo {
            id: id.to_string(),
            name: name.to_string(),
            is_positional: true,
            is_gamepad: true,
            ..Default::default()
        };
        if let Some(mock) = self.mock.as_mut() {
            mock.router.connect(info, Default::default(), &[], None);
        }
    }

    /// Disconnect a simulated controller
    #[func]
    fn mock_disconnect(&mut self, id: GString) {
        if let Some(mock) = self.mock.as_mut() {
            mock.router.disconnect(&id.to_string());
        }
    }

    /// Press or release a button of a simulated controller, using a code of the kernel
    #[func]
    fn mock_button(&mut self, id: GString, code: u16, is_pressed: bool) {
        if let Some(mock) = self.mock.as_mut() {
            let id = id.to_string();
            mock.event(&id, codes::EV_KEY, code, is_pressed.into());
            mock.event(&id, codes::EV_SYN, codes::SYN_REPORT, 0);
        }
    }

    /// Returns how many events of a simulated controller an app would have received
    #[func]
    fn mock_get_app_events(&self, id: GString) -> i64 {
        let mock = self.mock.as_ref();
        let count = mock.and_then(|mock| mock.app_events.get(&id.to_string()));
        count.copied().unwrap_or_default()
    }
}

fn to_event(output: Output) -> Event {
    match output {
        Output::Changed => Event::Changed,
        Output::Button {
            id,
            button,
            is_pressed,
            is_cancelled,
        } => Event::Button {
            id,
            action: button.action().to_string(),
            is_pressed,
            is_cancelled,
        },
    }
}

#[godot_api]
impl IResource for ControllerInstance {
    fn init(base: Base<Self::Base>) -> Self {
        Self {
            base,
            program: PathBuf::new(),
            is_started: false,
            client: None,
            restart_at: None,
            mock: None,
            lock_rx: None,
            lock_task: None,
            is_locked: false,
            capturing: true,
            is_capturing: true,
        }
    }
}
