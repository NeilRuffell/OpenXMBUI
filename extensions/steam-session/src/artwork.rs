//! Finds the icons and backgrounds of games in the files of Steam. Nothing is downloaded or written.

use crate::vdf::Value;
use std::{
    fs,
    path::{Path, PathBuf},
};

/// Sizes of the icons that Steam installs for the desktop
const SIZES: [u32; 7] = [512, 256, 128, 96, 64, 48, 32];
const HERO_EXTENSIONS: [&str; 3] = ["png", "jpg", "webp"];
const HERO_FILE: &str = "library_hero.jpg";
const EXTENSIONS: [&str; 4] = ["png", "jpg", "webp", "ico"];

/// Returns the icons of an installed game, best first
pub fn icons_of_game(home: &Path, root: &Path, config: &Path, app_id: u64) -> Vec<PathBuf> {
    let theme = home.join(".local/share/icons/hicolor");
    let file = format!("steam_icon_{app_id}.png");
    let mut icons: Vec<_> = SIZES
        .iter()
        .map(|size| theme.join(format!("{size}x{size}/apps")).join(&file))
        .collect();
    let cache = root.join("appcache/librarycache");
    icons.extend(cached_icon(&cache.join(app_id.to_string())));
    icons.push(cache.join(format!("{app_id}_icon.jpg")));
    icons.extend(custom_icons(config, app_id));
    icons.retain(|icon| icon.is_file());
    icons
}

/// Returns the icons of a game that the user has added to Steam, best first. The configured icon
/// can be missing.
pub fn icons_of_shortcut(config: &Path, app_id: u64, shortcut: &Value) -> Vec<PathBuf> {
    let mut icons = vec![PathBuf::from(unquote(shortcut.text(&["icon"])))];
    icons.extend(custom_icons(config, app_id));
    let program = PathBuf::from(unquote(shortcut.text(&["exe"])));
    if program
        .extension()
        .is_some_and(|extension| extension.eq_ignore_ascii_case("exe"))
    {
        icons.push(program);
    }
    icons.retain(|icon| icon.is_absolute() && icon.is_file());
    icons
}

/// Returns the wide images that Steam shows above a game, best first. The one that the user has
/// chosen is preferred. Shortcuts only have that one.
pub fn heroes(root: &Path, config: &Path, app_id: u64) -> Vec<PathBuf> {
    let grid = config.join("grid");
    let mut heroes: Vec<_> = HERO_EXTENSIONS
        .iter()
        .map(|extension| grid.join(format!("{app_id}_hero.{extension}")))
        .collect();
    let cache = root.join("appcache/librarycache");
    let folder = cache.join(app_id.to_string());
    heroes.extend(newest(
        subfolders(&folder).map(|folder| folder.join(HERO_FILE)),
    ));
    heroes.push(folder.join(HERO_FILE));
    heroes.push(cache.join(format!("{app_id}_{HERO_FILE}")));
    heroes.retain(|hero| hero.is_file());
    heroes
}

/// Current versions of Steam put every image into a folder of its own, whose name is a hash
fn subfolders(folder: &Path) -> impl Iterator<Item = PathBuf> {
    let entries = fs::read_dir(folder).into_iter().flatten().flatten();
    entries
        .map(|entry| entry.path())
        .filter(|path| path.is_dir())
}

fn newest(files: impl Iterator<Item = PathBuf>) -> Option<PathBuf> {
    let files = files.filter(|file| file.is_file());
    files.max_by_key(|file| fs::metadata(file).and_then(|data| data.modified()).ok())
}

/// The folder of a game contains several images. Only the name of the icon is a hash. An old
/// one can remain after an update.
fn cached_icon(folder: &Path) -> Option<PathBuf> {
    let files = fs::read_dir(folder)
        .into_iter()
        .flatten()
        .flatten()
        .map(|entry| entry.path());
    let icons = files.filter(|file| {
        let name = file
            .file_stem()
            .and_then(|name| name.to_str())
            .unwrap_or_default();
        let is_hash = name.len() == 40 && name.bytes().all(|byte| byte.is_ascii_hexdigit());
        is_hash && file.extension().is_some_and(|extension| extension == "jpg")
    });
    newest(icons)
}

/// The icons that the user or a tool has assigned to a game in Steam
fn custom_icons(config: &Path, app_id: u64) -> impl Iterator<Item = PathBuf> {
    let grid = config.join("grid");
    EXTENSIONS
        .iter()
        .map(move |extension| grid.join(format!("{app_id}_icon.{extension}")))
}

/// Paths can be quoted, and arguments can follow a quoted path
fn unquote(path: &str) -> &str {
    let path = path.trim();
    let Some(quoted) = path.strip_prefix('"') else {
        return path;
    };
    quoted.split('"').next().unwrap_or_default()
}
