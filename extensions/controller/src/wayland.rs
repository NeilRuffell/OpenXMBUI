//! Keeps apps in the sandbox away from the compositor of the desktop. Wayland libraries look for
//! the socket "wayland-0" if there is no WAYLAND_DISPLAY, and Gamescope only removes the variable.
//! The sockets lead to Gamescope instead, so apps without support for X11 still work.

use std::{
    env, fs, io,
    os::unix::fs::{FileTypeExt, MetadataExt},
    path::Path,
};

use nix::mount::{mount, MsFlags};

/// Has to be called again when the desktop may have created new sockets
pub fn redirect() -> io::Result<()> {
    let variables = (env::var_os("XDG_RUNTIME_DIR"), env::var_os("GAMESCOPE_WAYLAND_DISPLAY"));
    let (Some(directory), Some(name)) = variables else {
        return Ok(());
    };
    let own = Path::new(&directory).join(name);
    let own_data = fs::metadata(&own)?;
    for entry in fs::read_dir(&directory)?.flatten() {
        if !entry.file_name().to_string_lossy().starts_with("wayland-") {
            continue;
        }
        let path = entry.path();
        let Ok(data) = fs::metadata(&path) else {
            continue;
        };
        let is_own = (data.dev(), data.ino()) == (own_data.dev(), own_data.ino());
        if is_own || !data.file_type().is_socket() {
            continue;
        }
        let nothing = None::<&str>;
        mount(Some(&own), &path, nothing, MsFlags::MS_BIND, nothing)?;
    }
    Ok(())
}
