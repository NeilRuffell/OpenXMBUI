//! Gives a gaming session exclusive use of controllers, with the permissions of the user.
//!
//! The broker owns the controllers of the computer. The user interface receives buttons from
//! it, and apps run in a private device directory in which files with the names of the real
//! devices carry filtered input. See [supervisor] for how the processes work together.

pub mod broker;
pub mod button;
pub mod client;
pub mod device;
pub mod evdev;
pub mod fuse;
pub mod hidraw;
pub mod message;
pub mod mounts;
pub mod output;
pub mod report;
pub mod requests;
pub mod router;
pub mod sandbox;
pub mod session;
pub mod shared;
pub mod supervisor;
pub mod sysfs;
pub mod uinput;
pub mod wayland;
