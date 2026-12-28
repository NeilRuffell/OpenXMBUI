//! Memory that survives a restart of the broker

use std::{
    cell::UnsafeCell,
    io,
    num::NonZeroUsize,
    os::fd::OwnedFd,
    ptr::NonNull,
    sync::atomic::{AtomicBool, AtomicU32, AtomicU64},
};

use nix::{
    sys::{
        memfd::{memfd_create, MFdFlags},
        mman::{mmap, MapFlags, ProtFlags},
    },
    unistd::ftruncate,
};

use crate::uinput::{VirtualDevice, MAX_DEVICES};

#[repr(C)]
pub struct Shared {
    /// Changes regularly while the broker works
    pub heartbeat: AtomicU64,
    /// Whether the user interface has input
    pub is_capturing: AtomicBool,
    pub is_locked: AtomicBool,
    /// Highest number that the kernel uses for somebody who waits for input
    pub last_poll: AtomicU64,
    /// Highest number of an open file
    pub last_handle: AtomicU64,
    /// Numbers of the event nodes that the holder has to provide, or zero
    pub virtual_nodes: [AtomicU32; MAX_DEVICES],
    /// How many virtual devices were created so far
    pub virtual_count: AtomicU32,
    devices: UnsafeCell<[VirtualDevice; MAX_DEVICES]>,
}

impl Shared {
    /// Returns the virtual devices.
    ///
    /// # Safety
    /// Only the broker may use this, and only once. There is never more than one broker.
    #[allow(clippy::mut_from_ref)]
    pub unsafe fn devices(&self) -> &mut [VirtualDevice] {
        &mut *self.devices.get()
    }

    /// Returns a copy of a virtual device for other processes than the broker. It has to be
    /// complete, which is the case if its number is in [Self::virtual_nodes].
    pub fn read_device(&self, place: usize) -> VirtualDevice {
        // SAFETY: The structure only contains numbers, so any content is valid
        unsafe { self.devices.get().cast::<VirtualDevice>().add(place).read_volatile() }
    }

    /// This is used by several processes, and exists until all of them have ended
    pub fn create() -> io::Result<&'static Self> {
        let size = NonZeroUsize::MIN.saturating_add(size_of::<Self>());
        let file: OwnedFd = memfd_create(c"controller-broker", MFdFlags::MFD_CLOEXEC)?;
        ftruncate(&file, size.get() as i64)?;
        let access = ProtFlags::PROT_READ | ProtFlags::PROT_WRITE;
        // SAFETY: The file is large enough, filled with zeros, and never unmapped
        let memory: NonNull<_> = unsafe { mmap(None, size, access, MapFlags::MAP_SHARED, &file, 0) }?;
        Ok(unsafe { memory.cast::<Self>().as_ref() })
    }
}
