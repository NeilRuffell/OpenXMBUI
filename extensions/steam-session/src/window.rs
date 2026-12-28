//! Finds windows of the client on the display of the games

use x11rb::{
    connection::Connection,
    errors::ReplyError,
    protocol::xproto::{
        AtomEnum, ClientMessageEvent, ConnectionExt, EventMask, MapState, PropMode, Window,
    },
    rust_connection::RustConnection,
    wrapper::ConnectionExt as _,
};

const MAX_TITLE_WORDS: u32 = 1024;
/// The launcher assigns this to all windows of the client, so that Gamescope hides them
pub const CLIENT_APP_ID: u32 = 7770;
/// Kinds of windows that never contain a question. Notifications of Steam are "UTILITY".
const PASSIVE_KINDS: [&str; 6] = ["DND", "MENU", "NOTIFICATION", "POPUP_MENU", "TOOLTIP", "UTILITY"];

pub struct Display {
    connection: RustConnection,
    root: Window,
}

impl Display {
    pub fn open() -> Result<Self, String> {
        let (connection, screen) = x11rb::connect(None).map_err(|error| error.to_string())?;
        let root = connection.setup().roots[screen].root;
        Ok(Self { connection, root })
    }

    /// Returns the visible windows and their titles
    pub fn windows(&self) -> Result<Vec<(Window, String)>, ReplyError> {
        let children = self.connection.query_tree(self.root)?.reply()?.children;
        let windows = children.into_iter().filter(|window| self.is_visible(*window));
        // Windows can disappear at any time
        Ok(windows.map(|window| (window, self.title(window).unwrap_or_default())).collect())
    }

    /// Returns the windows of the client that can contain a question, but no menus and
    /// notifications
    pub fn client_dialogs(&self) -> Result<Vec<Window>, ReplyError> {
        let children = self.connection.query_tree(self.root)?.reply()?.children;
        let is_dialog = |window: &Window| self.is_client_dialog(*window).unwrap_or(false);
        Ok(children.into_iter().filter(is_dialog).collect())
    }

    fn is_client_dialog(&self, window: Window) -> Result<bool, ReplyError> {
        let attributes = self.connection.get_window_attributes(window)?.reply()?;
        if attributes.map_state != MapState::VIEWABLE || attributes.override_redirect {
            return Ok(false);
        }
        if self.app_id(window)? != Some(CLIENT_APP_ID) {
            return Ok(false);
        }
        let (name, kind) = (self.atom("_NET_WM_WINDOW_TYPE")?, AtomEnum::ATOM);
        let kinds = self.connection.get_property(false, window, name, kind, 0, 8)?.reply()?;
        let kinds: Vec<u32> = kinds.value32().into_iter().flatten().collect();
        for kind in PASSIVE_KINDS {
            if kinds.contains(&self.atom(&format!("_NET_WM_WINDOW_TYPE_{kind}"))?) {
                return Ok(false);
            }
        }
        Ok(true)
    }

    pub fn is_visible(&self, window: Window) -> bool {
        let request = self.connection.get_window_attributes(window);
        let attributes = request.ok().and_then(|request| request.reply().ok());
        attributes.is_some_and(|attributes| attributes.map_state == MapState::VIEWABLE)
    }

    fn atom(&self, name: &str) -> Result<u32, ReplyError> {
        Ok(self.connection.intern_atom(false, name.as_bytes())?.reply()?.atom)
    }

    fn title(&self, window: Window) -> Result<String, ReplyError> {
        for name in [self.atom("_NET_WM_NAME")?, AtomEnum::WM_NAME.into()] {
            let kind = AtomEnum::ANY;
            let request = self.connection.get_property(false, window, name, kind, 0, MAX_TITLE_WORDS)?;
            let title = String::from_utf8_lossy(&request.reply()?.value).to_string();
            if !title.is_empty() {
                return Ok(title);
            }
        }
        Ok(String::new())
    }

    fn app_id(&self, window: Window) -> Result<Option<u32>, ReplyError> {
        let (name, kind) = (self.atom("STEAM_GAME")?, AtomEnum::CARDINAL);
        let current = self.connection.get_property(false, window, name, kind, 0, 1)?.reply()?;
        Ok(current.value32().and_then(|mut values| values.next()))
    }

    /// Tell Gamescope which app a window belongs to, unless it knows that already
    pub fn set_app_id(&self, window: Window, app_id: u32) -> Result<(), ReplyError> {
        if self.app_id(window)? == Some(app_id) {
            return Ok(());
        }
        let (name, kind) = (self.atom("STEAM_GAME")?, AtomEnum::CARDINAL);
        self.connection
            .change_property32(PropMode::REPLACE, window, name, kind, &[app_id])?
            .check()
    }

    /// Say which window is active, like a window manager. Gamescope does not do this. Steam then
    /// only sees that a part of its window has the input focus, and does not recognize it.
    pub fn set_active(&self, window: Window) -> Result<(), ReplyError> {
        let (name, kind) = (self.atom("_NET_ACTIVE_WINDOW")?, AtomEnum::WINDOW);
        let current = self.connection.get_property(false, self.root, name, kind, 0, 1)?.reply()?;
        if current.value32().and_then(|mut values| values.next()) == Some(window) {
            return Ok(());
        }
        self.connection
            .change_property32(PropMode::REPLACE, self.root, name, kind, &[window])?
            .check()
    }

    pub fn clear_active(&self) -> Result<(), ReplyError> {
        let name = self.atom("_NET_ACTIVE_WINDOW")?;
        self.connection.delete_property(self.root, name)?.check()
    }

    /// Ask the program to close its window
    pub fn close(&self, window: Window) -> Result<(), ReplyError> {
        let (kind, protocol) = (self.atom("WM_PROTOCOLS")?, self.atom("WM_DELETE_WINDOW")?);
        let event = ClientMessageEvent::new(32, window, kind, [protocol, 0, 0, 0, 0]);
        self.connection.send_event(false, window, EventMask::NO_EVENT, event)?.check()
    }
}
