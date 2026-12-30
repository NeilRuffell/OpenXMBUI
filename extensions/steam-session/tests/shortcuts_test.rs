//! Lists shortcuts of a home directory that only exists for the test

use std::{env, fs, path::PathBuf, process::Command};

const ID: u32 = 3_000_000_001;
const USER: u64 = 76561197960265728;

struct Home(PathBuf);

impl Home {
    fn new(name: &str) -> Self {
        let path = env::temp_dir().join(format!("openxmbui-{name}-{}", std::process::id()));
        let home = Self(path);
        fs::create_dir_all(home.0.join(".steam/steam/config")).unwrap();
        for user in [1, 2] {
            fs::create_dir_all(home.config(user)).unwrap();
        }
        let users = format!(
            r#""users" {{ "{}" {{ "Timestamp" "20" }} "{}" {{ "Timestamp" "10" }} }}"#,
            USER + 1,
            USER + 2
        );
        fs::write(home.0.join(".steam/steam/config/loginusers.vdf"), users).unwrap();
        home
    }

    fn config(&self, user: u32) -> PathBuf {
        self.0.join(format!(".steam/steam/userdata/{user}/config"))
    }

    fn write(&self, user: u32, data: &[u8]) {
        fs::write(self.config(user).join("shortcuts.vdf"), data).unwrap();
    }

    /// Returns the printed games and errors
    fn list(&self) -> (Vec<String>, String) {
        let program = env!("CARGO_BIN_EXE_steam-session");
        let output = Command::new(program).arg("list").env("HOME", &self.0).output().unwrap();
        assert!(output.status.success());
        let games = String::from_utf8(output.stdout).unwrap();
        let errors = String::from_utf8(output.stderr).unwrap();
        (games.lines().map(str::to_string).collect(), errors)
    }
}

impl Drop for Home {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

fn number(name: &str, value: u32) -> Vec<u8> {
    [b"\x02", name.as_bytes(), b"\0", &value.to_le_bytes()].concat()
}

fn text(name: &str, value: &str) -> Vec<u8> {
    [b"\x01", name.as_bytes(), b"\0", value.as_bytes(), b"\0"].concat()
}

fn shortcut(id: u32, name: &str, is_hidden: bool) -> Vec<u8> {
    let mut data = [number("appid", id), text("AppName", name)].concat();
    data.extend(text("LaunchOptions", "gamescope -f -- %command%"));
    data.extend(number("IsHidden", is_hidden.into()));
    data.extend(b"\0tags\0\x010\0favorite\0\x08");
    data
}

fn file(shortcuts: &[Vec<u8>]) -> Vec<u8> {
    let mut data = b"\0shortcuts\0".to_vec();
    for (i, shortcut) in shortcuts.iter().enumerate() {
        data.extend([b"\0", i.to_string().as_bytes(), b"\0", shortcut, b"\x08"].concat());
    }
    data.extend(b"\x08\x08");
    data
}

fn line(id: u32, name: &str) -> String {
    format!("{id}\t{}\t{name}\t", u64::from(id) << 32 | 0x0200_0000)
}

#[test]
fn lists_shortcuts_of_the_current_user() {
    let home = Home::new("list");
    let name = "Spiel: Ü's “Test” 日本 (v1.0) & more";
    home.write(1, &file(&[shortcut(ID, name, false), shortcut(u32::MAX, "Last", false)]));
    home.write(2, &file(&[shortcut(ID + 1, "Other User", false)]));
    let (games, errors) = home.list();
    assert_eq!(games, [line(ID, name), line(u32::MAX, "Last")]);
    assert_eq!(games[0].split('\t').nth(1), Some("12884901892328521728"));
    assert_eq!(errors, "");
}

#[test]
fn skips_hidden_shortcuts_and_those_without_an_id() {
    let home = Home::new("hidden");
    let shortcuts = [shortcut(ID, "A", true), shortcut(0, "B", false), shortcut(ID, "C", false)];
    home.write(1, &file(&shortcuts));
    let (games, errors) = home.list();
    assert_eq!(games, [line(ID, "C")]);
    assert!(errors.contains("\"B\""));
}

#[test]
fn needs_no_shortcuts() {
    let home = Home::new("none");
    assert_eq!(home.list(), (vec![], String::new()));
    home.write(1, &file(&[]));
    assert_eq!(home.list(), (vec![], String::new()));
}

#[test]
fn keeps_shortcuts_before_damaged_data() {
    let home = Home::new("damaged");
    let complete = file(&[shortcut(ID, "A", false), shortcut(ID + 1, "B", false)]);
    let unsupported = [shortcut(ID + 1, "B", false), b"\x05x\0".to_vec()].concat();
    for data in [&complete[..complete.len() - 20], &file(&[shortcut(ID, "A", false), unsupported])] {
        home.write(1, data);
        let (games, errors) = home.list();
        assert_eq!(games, [line(ID, "A")]);
        assert!(errors.contains("damaged after 1 shortcuts"), "{errors}");
    }
    home.write(1, b"text");
    let (games, errors) = home.list();
    assert!(games.is_empty());
    assert!(errors.contains("damaged"));
}

/// Create a file and return its path
fn create(home: &Home, path: &str) -> String {
    let path = home.0.join(path);
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(&path, "").unwrap();
    path.to_str().unwrap().to_string()
}

fn icons(line: &str) -> Vec<&str> {
    line.split('\t').skip(4).collect()
}

#[test]
fn finds_icons_of_shortcuts() {
    let home = Home::new("shortcut-icons");
    let icon = create(&home, "Größe 日本/my icon.png");
    let program = create(&home, "Program Files (x86)/Game.EXE");
    let native = create(&home, "game");
    let custom = create(&home, &format!(".steam/steam/userdata/1/config/grid/{ID}_icon.png"));
    create(&home, &format!(".steam/steam/userdata/2/config/grid/{ID}_icon.jpg"));
    let add = |id: u32, icon: &str, exe: &str| {
        [shortcut(id, "A", false), text("icon", icon), text("Exe", exe)].concat()
    };
    let shortcuts = [
        add(ID, &icon, &format!("\"{program}\" -windowed")),
        add(ID + 1, &format!("\"{icon}\""), &native),
        add(ID + 2, "/missing/icon.png", &program),
        add(ID + 3, "icon.png", "\"C:\\Game.exe\""),
        shortcut(ID + 4, "A", false),
    ];
    home.write(1, &file(&shortcuts));
    let (games, errors) = home.list();
    assert_eq!(errors, "");
    assert_eq!(icons(&games[0]), [&icon, &custom, &program]);
    assert_eq!(icons(&games[1]), [&icon]);
    assert_eq!(icons(&games[2]), [&program]);
    assert!(icons(&games[3]).is_empty());
    assert!(icons(&games[4]).is_empty());
}

#[test]
fn finds_icons_of_games() {
    let home = Home::new("game-icons");
    let apps = ".steam/steam/steamapps";
    create(&home, &format!("{apps}/libraryfolders.vdf"));
    let folders = format!(r#""libraryfolders" {{ "0" {{ "path" "{}" }} }}"#, home.0.join(".steam/steam").display());
    fs::write(home.0.join(apps).join("libraryfolders.vdf"), folders).unwrap();
    for id in [10, 20, 30] {
        let manifest = format!(r#""AppState" {{ "appid" "{id}" "name" "Same" "StateFlags" "4" "installdir" "{id}" }}"#);
        fs::write(home.0.join(apps).join(format!("appmanifest_{id}.acf")), manifest).unwrap();
    }
    let cache = ".steam/steam/appcache/librarycache";
    let current = create(&home, &format!("{cache}/10/{}.jpg", "0a".repeat(20)));
    for other in ["header.jpg", "library_600x900.jpg", "logo.png", &format!("{}/header.jpg", "0b".repeat(20))] {
        create(&home, &format!("{cache}/10/{other}"));
    }
    let small = create(&home, ".local/share/icons/hicolor/32x32/apps/steam_icon_10.png");
    let large = create(&home, ".local/share/icons/hicolor/64x64/apps/steam_icon_10.png");
    let legacy = create(&home, &format!("{cache}/20_icon.jpg"));
    create(&home, &format!("{cache}/20_header.jpg"));

    let (mut games, errors) = home.list();
    games.sort();
    assert_eq!(errors, "");
    assert_eq!(icons(&games[0]), [&large, &small, &current]);
    assert_eq!(icons(&games[1]), [&legacy]);
    assert!(icons(&games[2]).is_empty());
}

#[test]
fn finds_heroes_of_games_and_shortcuts() {
    let home = Home::new("heroes");
    let apps = ".steam/steam/steamapps";
    create(&home, &format!("{apps}/libraryfolders.vdf"));
    let folders = format!(r#""libraryfolders" {{ "0" {{ "path" "{}" }} }}"#, home.0.join(".steam/steam").display());
    fs::write(home.0.join(apps).join("libraryfolders.vdf"), folders).unwrap();
    for id in [10, 20, 30, 40] {
        let manifest = format!(r#""AppState" {{ "appid" "{id}" "name" "Same" "StateFlags" "4" "installdir" "{id}" }}"#);
        fs::write(home.0.join(apps).join(format!("appmanifest_{id}.acf")), manifest).unwrap();
    }
    home.write(1, &file(&[shortcut(ID, "Same", false), shortcut(ID + 1, "Same", false)]));
    let cache = ".steam/steam/appcache/librarycache";
    let grid = ".steam/steam/userdata/1/config/grid";
    let icon = create(&home, &format!("{cache}/10/{}.jpg", "0a".repeat(20)));
    let hashed = create(&home, &format!("{cache}/10/{}/library_hero.jpg", "0b".repeat(20)));
    let custom = create(&home, &format!("{grid}/10_hero.png"));
    let flat = create(&home, &format!("{cache}/20/library_hero.jpg"));
    let legacy = create(&home, &format!("{cache}/30_library_hero.jpg"));
    let shortcut_hero = create(&home, &format!("{grid}/{ID}_hero.jpg"));
    for other in ["10/library_hero_blur.jpg", "40/library_600x900.jpg", "40/library_header.jpg", "50/library_hero.jpg"] {
        create(&home, &format!("{cache}/{other}"));
    }
    create(&home, &format!("{grid}/{}p.png", ID + 1));

    let (games, _) = home.list();
    let images = |id: u32| {
        let line = games.iter().find(|line| line.starts_with(&format!("{id}\t"))).unwrap();
        let fields = line.split('\t').skip(4).map(String::from).collect::<Vec<_>>();
        let end = fields.iter().position(String::is_empty).unwrap_or(fields.len());
        (fields[..end].to_vec(), fields.get(end + 1..).unwrap_or_default().to_vec())
    };
    assert_eq!(images(10), (vec![icon], vec![custom, hashed]));
    assert_eq!(images(20), (vec![], vec![flat]));
    assert_eq!(images(30), (vec![], vec![legacy]));
    assert_eq!(images(40), (vec![], vec![]));
    assert_eq!(images(ID), (vec![], vec![shortcut_hero]));
    assert_eq!(images(ID + 1), (vec![], vec![]));
}
