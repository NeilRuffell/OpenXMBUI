//! Keeps keys and mouse buttons from apps while they have no input. Steam Input can hold them
//! for a longer time than the user holds a button of the controller.

use std::error::Error;

use x11rb::{
    connection::Connection,
    protocol::{
        xproto::{
            ConnectionExt as _, EventMask, GrabMode, Window, BUTTON_PRESS_EVENT,
            BUTTON_RELEASE_EVENT, KEY_PRESS_EVENT, KEY_RELEASE_EVENT,
        },
        xtest::ConnectionExt as _,
    },
    rust_connection::RustConnection,
    CURRENT_TIME, NONE,
};

/// Position of the first mouse button in the state of the pointer
const FIRST_BUTTON_BIT: u8 = 8;
const MAX_BUTTON: u8 = 5;

/// Apps have no input from the keyboard and the mouse while this exists
pub struct HeldInput {
    connection: RustConnection,
    root: Window,
    keys: Vec<u8>,
    buttons: Vec<u8>,
}

impl HeldInput {
    /// Release everything that is held on the given display
    pub fn release(display: &str) -> Result<Self, Box<dyn Error>> {
        let (connection, screen) = x11rb::connect(Some(display))?;
        let root = connection.setup().roots[screen].root;
        let keymap = connection.query_keymap()?.reply()?.keys;
        let mask = u16::from(connection.query_pointer(root)?.reply()?.mask);
        let is_pressed = |key: &u8| keymap[usize::from(key / 8)] >> (key % 8) & 1 == 1;
        let is_held = |button: &u8| mask >> (FIRST_BUTTON_BIT + button - 1) & 1 == 1;
        let held = Self {
            keys: (0..=u8::MAX).filter(is_pressed).collect(),
            buttons: (1..=MAX_BUTTON).filter(is_held).collect(),
            connection,
            root,
        };
        // Apps have to see this, so it happens before everything else is kept from them
        held.send(KEY_RELEASE_EVENT, BUTTON_RELEASE_EVENT)?;
        Ok(held)
    }

    /// Keep all further input from apps
    pub fn block(&self) -> Result<(), Box<dyn Error>> {
        let (connection, mode) = (&self.connection, GrabMode::ASYNC);
        connection.grab_keyboard(false, self.root, CURRENT_TIME, mode, mode)?.reply()?;
        // This has no effect if the app does the same
        let mask = EventMask::BUTTON_PRESS | EventMask::BUTTON_RELEASE | EventMask::POINTER_MOTION;
        connection
            .grab_pointer(false, self.root, mask, mode, mode, NONE, NONE, CURRENT_TIME)?
            .reply()?;
        Ok(())
    }

    /// Give input to apps, and hold everything again
    pub fn restore(self) -> Result<(), Box<dyn Error>> {
        self.connection.ungrab_keyboard(CURRENT_TIME)?;
        self.connection.ungrab_pointer(CURRENT_TIME)?;
        self.send(KEY_PRESS_EVENT, BUTTON_PRESS_EVENT)
    }

    fn send(&self, key: u8, button: u8) -> Result<(), Box<dyn Error>> {
        let keys = self.keys.iter().map(|code| (key, *code));
        let buttons = self.buttons.iter().map(|code| (button, *code));
        for (kind, code) in keys.chain(buttons) {
            self.connection
                .xtest_fake_input(kind, code, CURRENT_TIME, NONE, 0, 0, 0)?
                .check()?;
        }
        self.connection.flush()?;
        Ok(())
    }
}
