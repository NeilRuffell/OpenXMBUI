//! Shows a window of the client while it waits for an answer before a game starts

use std::time::{Duration, Instant};

use crate::{
    launch::Launch,
    window::{Display, CLIENT_APP_ID},
};
use x11rb::protocol::xproto::Window;

/// After this time, the question may be in a window that has existed before
const OLD_WINDOW_TIME: Duration = Duration::from_secs(15);
/// Without a window for this time, the user has closed the question
const CLOSED_TIME: Duration = Duration::from_secs(3);

pub struct Questions {
    display: Display,
    app_id: u32,
    /// Windows from before the question
    old: Vec<Window>,
    /// Windows at the time of the last update
    last: Vec<Window>,
    shown: Option<Window>,
    last_shown: Option<Instant>,
}

impl Questions {
    /// The window is shown as a window of the given app
    pub fn new(app_id: u32) -> Result<Self, String> {
        let display = Display::open()?;
        Ok(Self { display, app_id, old: vec![], last: vec![], shown: None, last_shown: None })
    }

    /// Returns false if the user has closed a question without an answer
    pub fn update(&mut self, launch: &mut Launch) -> bool {
        let count = launch.question_count();
        launch.update();
        let windows = self.display.client_dialogs().unwrap_or_default();
        let last = std::mem::replace(&mut self.last, windows.clone());
        if !launch.has_question() || launch.question_count() != count {
            self.hide();
            // The window of a new question may exist already
            self.old = last;
            return true;
        }
        let Some(time) = launch.waiting_time() else {
            return true;
        };
        if self.shown.is_some_and(|window| self.display.is_visible(window)) {
            self.last_shown = Some(Instant::now());
            return true;
        }

        // Other windows can follow the question, so only the first one is shown
        let is_new = |window: &&Window| !self.old.contains(window);
        let mut window = windows.iter().find(is_new);
        if self.last_shown.is_none() && time > OLD_WINDOW_TIME {
            window = window.or(windows.last());
        }
        if let Some(window) = window {
            // Fails if the window was closed just now
            let _ = self.display.set_app_id(*window, self.app_id);
            self.shown = Some(*window);
        }
        self.last_shown.is_none_or(|time| time.elapsed() < CLOSED_TIME)
    }

    pub fn is_shown(&self) -> bool {
        self.shown.is_some()
    }

    pub fn hide(&mut self) {
        if let Some(window) = self.shown.take() {
            let _ = self.display.set_app_id(window, CLIENT_APP_ID);
        }
        self.last_shown = None;
    }
}
