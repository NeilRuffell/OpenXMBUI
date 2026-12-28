//! The command line of Gamescope 3.16.24, parsed with the rules of `getopt_long`.

use std::{
    ffi::{OsStr, OsString},
    os::unix::ffi::{OsStrExt, OsStringExt},
};

/// What happens to an option when the game runs in the session that already exists
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Effect {
    /// Describes the compositor or window that is not created
    Redundant,
    /// Changes the picture or behaviour of the game. The game runs without it, and the user
    /// is told.
    NotApplied,
    /// The game may not work without it, so it is not started
    Unsupported,
    /// Prints information and exits
    Information,
}
use Effect::*;

/// Name, short name, whether it has a value, effect
type Spec = (&'static str, Option<u8>, bool, Effect);

const OPTIONS: &[Spec] = &[
    ("help", None, false, Information),
    ("version", None, false, Information),
    ("nested-width", Some(b'w'), true, NotApplied),
    ("nested-height", Some(b'h'), true, NotApplied),
    ("nested-refresh", Some(b'r'), true, NotApplied),
    ("max-scale", Some(b'm'), true, NotApplied),
    ("scaler", Some(b'S'), true, NotApplied),
    ("filter", Some(b'F'), true, NotApplied),
    ("output-width", Some(b'W'), true, Redundant),
    ("output-height", Some(b'H'), true, Redundant),
    ("sharpness", None, true, NotApplied),
    ("fsr-sharpness", None, true, NotApplied),
    ("rt", None, false, Redundant),
    ("prefer-vk-device", None, true, Redundant),
    ("expose-wayland", None, false, Unsupported),
    ("mouse-sensitivity", Some(b's'), true, NotApplied),
    ("mangoapp", None, false, NotApplied),
    ("adaptive-sync", None, false, NotApplied),
    ("backend", None, true, Redundant),
    ("nested-unfocused-refresh", Some(b'o'), true, NotApplied),
    ("borderless", Some(b'b'), false, Redundant),
    ("fullscreen", Some(b'f'), false, Redundant),
    ("grab", Some(b'g'), false, NotApplied),
    ("force-grab-cursor", None, false, NotApplied),
    ("display-index", None, true, Redundant),
    ("disable-layers", None, false, Redundant),
    ("debug-layers", None, false, Redundant),
    ("prefer-output", Some(b'O'), true, Redundant),
    ("default-touch-mode", None, true, NotApplied),
    ("generate-drm-mode", None, true, Redundant),
    ("immediate-flips", None, false, NotApplied),
    ("framerate-limit", None, true, NotApplied),
    ("vr-overlay-key", None, true, Unsupported),
    ("vr-app-overlay-key", None, true, Unsupported),
    ("vr-overlay-explicit-name", None, true, Unsupported),
    ("vr-overlay-default-name", None, true, Unsupported),
    ("vr-overlay-icon", None, true, Unsupported),
    ("vr-overlay-show-immediately", None, false, Unsupported),
    ("vr-overlay-enable-control-bar", None, false, Unsupported),
    ("vr-overlay-enable-control-bar-keyboard", None, false, Unsupported),
    ("vr-overlay-enable-control-bar-close", None, false, Unsupported),
    ("vr-overlay-enable-click-stabilization", None, false, Unsupported),
    ("vr-overlay-modal", None, false, Unsupported),
    ("vr-overlay-physical-width", None, true, Unsupported),
    ("vr-overlay-physical-curvature", None, true, Unsupported),
    ("vr-overlay-physical-pre-curve-pitch", None, true, Unsupported),
    ("vr-scroll-speed", None, true, Unsupported),
    ("vr-session-manager", None, false, Unsupported),
    ("xwayland-count", None, true, Redundant),
    ("cursor", None, true, NotApplied),
    ("cursor-hotspot", None, true, NotApplied),
    ("cursor-scale-height", None, true, NotApplied),
    ("virtual-connector-strategy", None, true, Unsupported),
    ("ready-fd", Some(b'R'), true, Unsupported),
    ("stats-path", Some(b'T'), true, Unsupported),
    ("hide-cursor-delay", Some(b'C'), true, NotApplied),
    ("debug-focus", None, false, Redundant),
    ("synchronous-x11", None, false, Redundant),
    ("debug-hud", Some(b'v'), false, Redundant),
    ("debug-events", None, false, Redundant),
    ("steam", Some(b'e'), false, Redundant),
    ("force-composition", Some(b'c'), false, Redundant),
    ("composite-debug", None, false, Redundant),
    ("disable-xres", Some(b'x'), false, Redundant),
    ("fade-out-duration", None, true, Redundant),
    ("force-orientation", None, true, NotApplied),
    ("force-windows-fullscreen", None, false, NotApplied),
    ("disable-color-management", None, false, NotApplied),
    ("sdr-gamut-wideness", None, true, NotApplied),
    ("hdr-enabled", None, false, NotApplied),
    ("hdr-sdr-content-nits", None, true, NotApplied),
    ("hdr-itm-enabled", None, false, NotApplied),
    ("hdr-itm-sdr-nits", None, true, NotApplied),
    ("hdr-itm-target-nits", None, true, NotApplied),
    ("hdr-debug-force-support", None, false, NotApplied),
    ("hdr-debug-force-output", None, false, NotApplied),
    ("hdr-debug-heatmap", None, false, NotApplied),
    ("reshade-effect", None, true, NotApplied),
    ("reshade-technique-idx", None, true, NotApplied),
    ("mura-map", None, true, Unsupported),
    ("allow-deferred-backend", None, false, Redundant),
    ("keep-alive", None, false, Unsupported),
];

/// Backends that only decide where the window of the compositor is
const WINDOW_BACKENDS: &[&str] = &["auto", "sdl", "wayland"];

#[derive(Debug, Default)]
pub struct CommandLine {
    /// Options as the user would write them, with their effect
    pub options: Vec<(String, Effect)>,
    pub command: Vec<OsString>,
}

/// Parse the arguments after the name of the program. Options may follow the first word of
/// the command if there is no "--", because `getopt_long` reorders them.
pub fn parse(args: impl IntoIterator<Item = OsString>) -> Result<CommandLine, String> {
    let mut args = args.into_iter();
    let mut line = CommandLine::default();
    while let Some(arg) = args.next() {
        let bytes = arg.as_bytes();
        if bytes == b"--" {
            line.command.extend(args);
            break;
        }
        if let Some(name) = bytes.strip_prefix(b"--") {
            parse_long(name, &mut args, &mut line)?;
        } else if bytes.len() > 1 && bytes[0] == b'-' {
            parse_short(&bytes[1..], &mut args, &mut line)?;
        } else {
            line.command.push(arg);
        }
    }
    Ok(line)
}

fn parse_long(
    text: &[u8],
    args: &mut impl Iterator<Item = OsString>,
    line: &mut CommandLine,
) -> Result<(), String> {
    let end = text.iter().position(|b| *b == b'=').unwrap_or(text.len());
    let name = String::from_utf8_lossy(&text[..end]);
    let spec = find_long(&name)?;
    let inline = text.get(end + 1..).map(|v| OsString::from_vec(v.to_vec()));
    if inline.is_some() && !spec.2 {
        return Err(format!("option '--{}' does not allow a value", spec.0));
    }
    let value = if spec.2 { inline.or_else(|| args.next()) } else { None };
    add(spec, value, line)
}

/// Exact names win, and other names may be shortened while they are unique
fn find_long(name: &str) -> Result<&'static Spec, String> {
    if let Some(spec) = OPTIONS.iter().find(|spec| spec.0 == name) {
        return Ok(spec);
    }
    let mut matches = OPTIONS.iter().filter(|spec| spec.0.starts_with(name));
    match (matches.next(), matches.next()) {
        (Some(spec), None) => Ok(spec),
        (Some(_), Some(_)) => Err(format!("option '--{name}' is ambiguous")),
        _ => Err(format!("unknown option '--{name}'")),
    }
}

/// Short options can be joined, and the rest of the text can be the value of the last one
fn parse_short(
    text: &[u8],
    args: &mut impl Iterator<Item = OsString>,
    line: &mut CommandLine,
) -> Result<(), String> {
    for (i, short) in text.iter().enumerate() {
        let Some(spec) = OPTIONS.iter().find(|spec| spec.1 == Some(*short)) else {
            return Err(format!("unknown option '-{}'", *short as char));
        };
        if !spec.2 {
            add(spec, None, line)?;
            continue;
        }
        let rest = &text[i + 1..];
        let value = if rest.is_empty() {
            args.next()
        } else {
            Some(OsStr::from_bytes(rest).to_owned())
        };
        return add(spec, value, line);
    }
    Ok(())
}

fn add(spec: &Spec, value: Option<OsString>, line: &mut CommandLine) -> Result<(), String> {
    let (name, _, has_value, mut effect) = *spec;
    if !has_value {
        line.options.push((format!("--{name}"), effect));
        return Ok(());
    }
    let Some(value) = value else {
        return Err(format!("option '--{name}' needs a value"));
    };
    let value = value.to_string_lossy();
    if name == "backend" && !WINDOW_BACKENDS.contains(&value.as_ref()) {
        effect = Unsupported;
    }
    line.options.push((format!("--{name} {value}"), effect));
    Ok(())
}
