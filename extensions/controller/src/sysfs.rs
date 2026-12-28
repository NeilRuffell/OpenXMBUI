//! Descriptions of virtual devices in the form that the kernel provides for its own ones.
//! Proton only uses the controllers of Steam Input if it finds them there. The directories
//! are only visible in the sandbox, and also contain everything from the real ones.

use std::{
    fs::{self, File},
    io,
    os::{fd::AsRawFd, unix::fs::symlink},
    path::{Path, PathBuf},
};

use nix::mount::{mount, umount2, MntFlags, MsFlags};

use crate::uinput::VirtualDevice;

const LINKS: &str = "/sys/class/input";
const DEVICES: &str = "/sys/devices/virtual/input";

/// The directories of the kernel, which are hidden by the ones that this creates
pub struct Sysfs {
    links: File,
    devices: File,
    known_links: Vec<String>,
    known_devices: Vec<String>,
}

impl Sysfs {
    /// This has to be called in the sandbox
    pub fn create() -> io::Result<Self> {
        let sysfs = Self {
            links: File::open(LINKS)?,
            devices: File::open(DEVICES)?,
            known_links: vec![],
            known_devices: vec![],
        };
        for path in [DEVICES, LINKS] {
            let kind = Some("tmpfs");
            mount(kind, path, kind, MsFlags::MS_NOSUID | MsFlags::MS_NODEV, Some("mode=755"))?;
        }
        Ok(sysfs)
    }

    /// Follow the changes of the real directories
    pub fn update(&mut self) {
        let path = |file: &File| PathBuf::from(format!("/proc/self/fd/{}", file.as_raw_fd()));
        let (real_links, real_devices) = (path(&self.links), path(&self.devices));
        sync(&real_devices, Path::new(DEVICES), &mut self.known_devices, |source, target| {
            fs::create_dir(target)?;
            let nothing = None::<&str>;
            Ok(mount(Some(source), target, nothing, MsFlags::MS_BIND | MsFlags::MS_REC, nothing)?)
        });
        sync(&real_links, Path::new(LINKS), &mut self.known_links, |source, target| {
            symlink(fs::read_link(source)?, target)
        });
    }
}

fn sync(real: &Path, private: &Path, known: &mut Vec<String>, add: impl Fn(&Path, &Path) -> io::Result<()>) {
    let entries = fs::read_dir(real).into_iter().flatten().flatten();
    let found: Vec<String> = entries.map(|e| e.file_name().to_string_lossy().into_owned()).collect();
    for name in known.iter().filter(|name| !found.contains(name)) {
        let path = private.join(name);
        let _ = umount2(&path, MntFlags::MNT_DETACH);
        let _ = fs::remove_file(&path).or_else(|_| fs::remove_dir(&path));
    }
    known.retain(|name| found.contains(name));
    for name in found {
        if known.contains(&name) {
            continue;
        }
        match add(&real.join(&name), &private.join(&name)) {
            Ok(()) => known.push(name),
            Err(e) => log::debug!("Unable to provide {}: {e}", private.join(name).display()),
        }
    }
}

/// Describe a virtual device
pub fn add(device: &VirtualDevice) -> io::Result<()> {
    let number = device.number;
    let (input, event) = (format!("input{number}"), format!("event{number}"));
    let path = Path::new(DEVICES).join(&input);
    let node = path.join(&event);
    fs::create_dir_all(&node)?;
    for (name, text) in device.attributes() {
        let file = path.join(name);
        fs::create_dir_all(file.parent().unwrap_or(&path))?;
        fs::write(file, text)?;
    }
    let (major, minor) = device.device_number();
    fs::write(node.join("dev"), format!("{major}:{minor}\n"))?;
    let text = format!("MAJOR={major}\nMINOR={minor}\nDEVNAME=input/{event}\n");
    fs::write(node.join("uevent"), text)?;
    symlink(&path, node.join("device"))?;
    for (name, directory) in [(&input, &path), (&event, &node)] {
        symlink(LINKS, directory.join("subsystem"))?;
        symlink(directory, Path::new(LINKS).join(name))?;
    }
    Ok(())
}

pub fn remove(number: u32) {
    let input = format!("input{number}");
    for name in [&input, &format!("event{number}")] {
        let _ = fs::remove_file(Path::new(LINKS).join(name));
    }
    let _ = fs::remove_dir_all(Path::new(DEVICES).join(input));
}
