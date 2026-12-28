//! Protects the session from other programs that control Gamescope. Steam does that as soon as
//! it notices Gamescope. This runs in a thread of its own, because Gamescope reacts at once.

use std::{error::Error, thread};

use x11rb::{
    connection::Connection,
    protocol::{
        xproto::{
            Atom, AtomEnum, ChangeWindowAttributesAux, ConnectionExt as _, EventMask, PropMode,
            Window,
        },
        Event,
    },
    rust_connection::RustConnection,
    wrapper::ConnectionExt as _,
    NONE,
};

struct Property {
    connection: RustConnection,
    name: Atom,
}

impl Property {
    fn open(display: &str, name: &str) -> Result<(Self, Window), Box<dyn Error>> {
        let (connection, screen) = x11rb::connect(Some(display))?;
        let root = connection.setup().roots[screen].root;
        let name = connection.intern_atom(false, name.as_bytes())?.reply()?.atom;
        Ok((Self { connection, name }, root))
    }

    fn watch(&self, window: Window, mask: EventMask) -> Result<(), Box<dyn Error>> {
        let attributes = ChangeWindowAttributesAux::new().event_mask(mask);
        Ok(self.connection.change_window_attributes(window, &attributes)?.check()?)
    }

    fn get(&self, window: Window) -> Result<Option<u32>, Box<dyn Error>> {
        let kind = AtomEnum::CARDINAL;
        let request = self.connection.get_property(false, window, self.name, kind, 0, 1)?;
        Ok(request.reply()?.value32().and_then(|mut values| values.next()))
    }

    fn set(&self, window: Window, value: u32) -> Result<(), Box<dyn Error>> {
        let (mode, kind) = (PropMode::REPLACE, AtomEnum::CARDINAL);
        let request = self.connection.change_property32(mode, window, self.name, kind, &[value])?;
        Ok(request.check()?)
    }

    fn replace(&self, window: Window, from: u32, to: u32) -> Result<(), Box<dyn Error>> {
        if self.get(window)? == Some(from) {
            self.set(window, to)?;
        }
        Ok(())
    }

    /// Remove another property from the window and set this one if it was there
    fn supersede(&self, window: Window, other: Atom, value: u32) -> Result<(), Box<dyn Error>> {
        let request = self.connection.get_property(true, window, other, AtomEnum::ANY, 0, 1)?;
        if request.reply()?.type_ != NONE {
            self.set(window, value)?;
        }
        Ok(())
    }
}

/// Keep Gamescope from passing windows to the desktop, until the display is closed
pub fn force_composition(display: &str) -> Result<(), Box<dyn Error>> {
    let (property, root) = Property::open(display, "GAMESCOPE_COMPOSITE_FORCE")?;
    property.watch(root, EventMask::PROPERTY_CHANGE)?;
    property.set(root, 1)?;
    thread::spawn(move || {
        while let Ok(event) = property.connection.wait_for_event() {
            let Event::PropertyNotify(event) = event else {
                continue;
            };
            if event.atom != property.name || matches!(property.get(root), Ok(Some(1))) {
                continue;
            }
            log::info!("Another program has turned off the composition of Gamescope");
            if let Err(e) = property.set(root, 1) {
                log::warn!("Unable to turn on the composition of Gamescope: {e}");
            }
        }
    });
    Ok(())
}

/// Give another app ID to all windows that have the one of Steam, until the display is closed.
/// Steam marks some windows, like that of its updates, with a second property. Gamescope then
/// ignores their app ID and uses the one of Steam.
pub fn replace_app_id(display: &str, from: u32, to: u32) -> Result<(), Box<dyn Error>> {
    let (property, root) = Property::open(display, "STEAM_GAME")?;
    let mark = property.connection.intern_atom(false, b"STEAM_BIGPICTURE")?.reply()?.atom;
    property.watch(root, EventMask::SUBSTRUCTURE_NOTIFY)?;
    let add = move |property: &Property, window: Window| {
        // These fail if the window was closed just now
        let _ = property.watch(window, EventMask::PROPERTY_CHANGE);
        let _ = property.supersede(window, mark, to);
        let _ = property.replace(window, from, to);
    };
    for window in property.connection.query_tree(root)?.reply()?.children {
        add(&property, window);
    }
    thread::spawn(move || {
        while let Ok(event) = property.connection.wait_for_event() {
            match event {
                Event::CreateNotify(event) => add(&property, event.window),
                Event::PropertyNotify(event) if event.atom == property.name => {
                    let _ = property.replace(event.window, from, to);
                }
                Event::PropertyNotify(event) if event.atom == mark => {
                    let _ = property.supersede(event.window, mark, to);
                }
                _ => (),
            }
        }
    });
    Ok(())
}
