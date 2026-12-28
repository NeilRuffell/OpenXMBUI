//! Controllers that apps in the sandbox create, for example Steam Input. This stands in for
//! the uinput module of the kernel, whose devices could be used by every program.
//! See linux/uinput.h and linux/input.h for the structures.

use std::collections::HashMap;

use nix::errno::Errno;

use crate::device::{codes::*, AxisRange, DeviceInfo, RawEvent};

/// Lower numbers are used by devices of the kernel
pub const FIRST_NUMBER: u32 = 600;
const NUMBERS: u32 = 400;
pub const MAX_DEVICES: usize = 16;
pub const MAX_EFFECTS: usize = 16;
pub const EFFECT_SIZE: usize = 48;
/// Size of an effect in 32-bit apps
const SHORT_EFFECT_SIZE: usize = 44;

const NAME_SIZE: usize = 80;
const AXES: usize = 64;
/// Size of the structure that older programs write to describe their device
const DESCRIPTION_SIZE: usize = NAME_SIZE + 8 + 4 + 4 * AXES * 4;
const EV_UINPUT: u16 = 0x0101;
const UPLOAD: u16 = 1;
const ERASE: u16 = 2;
const BUS_VIRTUAL: u16 = 0x06;

/// The bits that a device has of every kind of event: the kind, the start of its bits, and
/// the size in bytes
const KINDS: [(u16, usize, usize); 8] = [
    (0x00, 0, 4),
    (0x01, 4, 96),
    (0x02, 100, 2),
    (0x03, 102, 8),
    (0x04, 110, 1),
    (0x11, 111, 2),
    (0x12, 113, 1),
    (0x15, 114, 16),
];
const KIND_NAMES: [(u16, &str); 9] = [
    (0x00, "ev"),
    (0x01, "key"),
    (0x02, "rel"),
    (0x03, "abs"),
    (0x04, "msc"),
    (0x05, "sw"),
    (0x11, "led"),
    (0x12, "snd"),
    (0x15, "ff"),
];
const PROPERTIES: (usize, usize) = (130, 4);
const BITS_SIZE: usize = 134;

/// This is stored in shared memory, so it only contains numbers. All zeros mean that the
/// place is free.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct VirtualDevice {
    /// The open file of the app that provides this device
    pub handle: u64,
    /// Number of the event node, or zero if the device was not created yet
    pub number: u32,
    id: [u16; 4],
    name: [u8; NAME_SIZE],
    bits: [u8; BITS_SIZE],
    /// Value, minimum, maximum, fuzz, flat and resolution
    axes: [[i32; 6]; AXES],
    max_effects: u32,
    /// The open file of the app that has uploaded an effect, or zero
    owners: [u64; MAX_EFFECTS],
    effects: [[u8; EFFECT_SIZE]; MAX_EFFECTS],
}

/// What happens after a request of the app that provides a device
pub enum Change {
    None,
    Created,
    Destroyed,
}

impl VirtualDevice {
    pub fn new(handle: u64) -> Self {
        Self {
            handle,
            number: 0,
            id: [0; 4],
            name: [0; NAME_SIZE],
            bits: [0; BITS_SIZE],
            axes: [[0; 6]; AXES],
            max_effects: 0,
            owners: [0; MAX_EFFECTS],
            effects: [[0; EFFECT_SIZE]; MAX_EFFECTS],
        }
    }

    pub fn is_created(&self) -> bool {
        self.number != 0
    }

    pub fn node_name(&self) -> String {
        format!("event{}", self.number)
    }

    /// The kernel does not use these numbers for input devices
    pub fn device_number(&self) -> (u32, u32) {
        (13, self.number + 424)
    }

    /// The files that describe this device in the form of the kernel
    pub fn attributes(&self) -> Vec<(String, String)> {
        let [bus, vendor, product, version] = self.id;
        let name = self.name();
        let properties = bitmap(&self.bits[PROPERTIES.0..][..PROPERTIES.1]);
        let mut event = format!("PRODUCT={bus:x}/{vendor:x}/{product:x}/{version:x}\n");
        event += &format!("NAME=\"{name}\"\nPROP={properties}\n");
        let mut files = vec![];
        for (kind, name) in KIND_NAMES {
            let bits = find_bits(kind).map(|(start, size)| bitmap(&self.bits[start..start + size]));
            let bits = bits.unwrap_or("0".to_string());
            if bits != "0" {
                event += &format!("{}={bits}\n", name.to_uppercase());
            }
            files.push((format!("capabilities/{name}"), bits));
        }
        files.extend([
            ("name".to_string(), name),
            ("phys".to_string(), String::new()),
            ("uniq".to_string(), String::new()),
            ("properties".to_string(), properties),
            ("uevent".to_string(), event.trim_end().to_string()),
        ]);
        let ids = [("bustype", bus), ("vendor", vendor), ("product", product), ("version", version)];
        files.extend(ids.map(|(name, id)| (format!("id/{name}"), format!("{id:04x}"))));
        files.into_iter().map(|(name, text)| (name, text + "\n")).collect()
    }

    fn has(&self, kind: u16, code: u16) -> bool {
        let bits = find_bits(kind).map(|(start, size)| &self.bits[start..start + size]);
        bits.is_some_and(|bits| bits.get(code as usize / 8).is_some_and(|b| b >> (code % 8) & 1 == 1))
    }

    fn name(&self) -> String {
        let end = self.name.iter().position(|byte| *byte == 0).unwrap_or(NAME_SIZE);
        String::from_utf8_lossy(&self.name[..end]).into_owned()
    }

    pub fn info(&self) -> DeviceInfo {
        DeviceInfo {
            id: self.node_name(),
            name: self.name(),
            vendor: self.id[1],
            product: self.id[2],
            is_gamepad: self.has(EV_KEY, BTN_SOUTH),
            is_virtual: true,
            is_private: true,
            ..Default::default()
        }
    }

    fn codes(&self) -> impl Iterator<Item = u16> + '_ {
        (0..AXES as u16).filter(|code| self.has(EV_ABS, *code))
    }

    pub fn ranges(&self) -> HashMap<u16, AxisRange> {
        let ranges = self.codes().map(|code| {
            let axis = self.axes[code as usize];
            (code, AxisRange { min: axis[1], max: axis[2] })
        });
        ranges.filter(|(_, range)| range.max > range.min).collect()
    }

    /// Remember the position of an axis, so it is known after a restart
    pub fn store(&mut self, event: RawEvent) {
        if event.kind != EV_ABS {
            return;
        }
        if let Some(axis) = self.axes.get_mut(usize::from(event.code)) {
            axis[0] = event.value;
        }
    }

    pub fn state(&self) -> Vec<RawEvent> {
        let axes = self.codes().map(|code| RawEvent::new(EV_ABS, code, self.axes[code as usize][0]));
        axes.collect()
    }

    /// Read a description that was written instead of sent with commands. Returns false if
    /// the data is something else.
    pub fn describe(&mut self, data: &[u8]) -> bool {
        if self.is_created() || data.len() != DESCRIPTION_SIZE {
            return false;
        }
        self.set_identity(&data[NAME_SIZE..], &data[..NAME_SIZE], &data[NAME_SIZE + 8..]);
        let number = |i: usize| read_i32(data, NAME_SIZE + 12 + i * 4);
        for code in 0..AXES {
            let [max, min, fuzz, flat] = [0, 1, 2, 3].map(|table| number(table * AXES + code));
            self.axes[code] = [0, min, max, fuzz, flat, 0];
        }
        true
    }

    fn set_identity(&mut self, id: &[u8], name: &[u8], max_effects: &[u8]) {
        for (i, value) in self.id.iter_mut().enumerate() {
            *value = u16::from_ne_bytes([id[i * 2], id[i * 2 + 1]]);
        }
        self.name.copy_from_slice(name);
        self.max_effects = read_i32(max_effects, 0) as u32;
    }

    /// Add something that the device is able to do. The number of the command selects the
    /// kind of the event.
    pub fn set_bit(&mut self, number: u32, code: u32) -> Result<(), Errno> {
        if self.is_created() {
            return Err(Errno::EINVAL);
        }
        let bits = match number {
            100 => find_bits(EV_SYN),
            101..=103 => find_bits(number as u16 - 100),
            104 => find_bits(EV_MSC),
            105 => find_bits(EV_LED),
            106 => find_bits(0x12),
            107 => find_bits(EV_FF),
            // Switches are not needed by controllers
            109 => return Ok(()),
            110 => Some(PROPERTIES),
            _ => None,
        };
        let (start, size) = bits.ok_or(Errno::EINVAL)?;
        let position = code as usize / 8;
        if position >= size {
            return Err(Errno::EINVAL);
        }
        self.bits[start + position] |= 1 << (code % 8);
        Ok(())
    }

    /// Handle a command of the app that provides this device
    pub fn control(&mut self, command: u32, data: &mut Vec<u8>, next_number: &mut u32) -> Result<(i32, Change), Errno> {
        let done = Ok((0, Change::None));
        match command & 0xff {
            1 if self.is_created() || self.name[0] == 0 => return Err(Errno::EINVAL),
            1 => {
                self.number = FIRST_NUMBER + *next_number % NUMBERS;
                *next_number += 1;
                // Both are always present in devices of the kernel
                self.bits[0] |= 1;
                return Ok((0, Change::Created));
            }
            2 => return Ok((0, Change::Destroyed)),
            3 if !self.is_created() && data.len() >= 92 => {
                let (id, name, effects) = (&data[..8], &data[8..88], &data[88..92]);
                self.set_identity(id, name, effects);
                return done;
            }
            4 if !self.is_created() && data.len() >= 28 => {
                let code = usize::from(u16::from_ne_bytes([data[0], data[1]]));
                let axis = self.axes.get_mut(code).ok_or(Errno::EINVAL)?;
                *axis = [0, 1, 2, 3, 4, 5].map(|i| read_i32(data, 4 + i * 4));
                self.bits[KINDS[3].1 + code / 8] |= 1 << (code % 8);
                self.bits[0] |= 1 << EV_ABS;
                return done;
            }
            // The name of the port is not shown to apps
            108 => return done,
            44 if self.is_created() => {
                let name = format!("input{}\0", self.number);
                let size = data.len().min(name.len());
                data[..size].copy_from_slice(&name.as_bytes()[..size]);
                return Ok((size as i32, Change::None));
            }
            45 if data.len() >= 4 => {
                data[..4].copy_from_slice(&5u32.to_ne_bytes());
                return done;
            }
            200 => self.begin_upload(data)?,
            202 if data.len() >= 12 => {
                let effect = read_i32(data, 0);
                data[4..8].fill(0);
                data[8..12].copy_from_slice(&effect.to_ne_bytes());
            }
            // The app that uses the effect did not wait for this
            201 | 203 => (),
            _ => return Err(Errno::EINVAL),
        }
        done
    }

    /// The number of a request is that of the effect
    fn begin_upload(&self, data: &mut [u8]) -> Result<(), Errno> {
        let effect_size = data.len().checked_sub(8).ok_or(Errno::EINVAL)? / 2;
        let is_known_size = [EFFECT_SIZE, SHORT_EFFECT_SIZE].contains(&effect_size);
        let effect = self.effects.get(read_i32(data, 0) as usize);
        let effect = effect.filter(|_| is_known_size).ok_or(Errno::EINVAL)?;
        data[4..].fill(0);
        data[8..8 + effect_size].copy_from_slice(&effect[..effect_size]);
        Ok(())
    }

    /// Handle a query of an app that uses this device. Values that depend on the input of
    /// the app are not included.
    pub fn query(&self, command: u32, data: &mut [u8]) -> Result<i32, Errno> {
        let number = (command & 0xff) as u16;
        let answer: Vec<u8> = match number {
            0x01 => 0x0001_0001u32.to_ne_bytes().to_vec(),
            0x02 => {
                let bus = if self.id[0] == 0 { BUS_VIRTUAL } else { self.id[0] };
                let id = [bus, self.id[1], self.id[2], self.id[3]];
                id.iter().flat_map(|value| value.to_ne_bytes()).collect()
            }
            0x06 => [self.name().as_bytes(), &[0]].concat(),
            0x07 | 0x08 => return Err(Errno::ENOENT),
            0x09 => self.bits[PROPERTIES.0..][..PROPERTIES.1].to_vec(),
            0x19..=0x1b => vec![0; 8],
            0x20..=0x3f => {
                let bits = find_bits(number - 0x20);
                let bits = bits.map(|(start, size)| self.bits[start..start + size].to_vec());
                bits.unwrap_or_default()
            }
            0x40..=0x7f => {
                if !self.has(EV_ABS, number - 0x40) {
                    return Err(Errno::EINVAL);
                }
                let axis = self.axes[usize::from(number - 0x40)];
                axis.iter().flat_map(|value| value.to_ne_bytes()).collect()
            }
            0x84 => self.effect_count().to_ne_bytes().to_vec(),
            _ => return Err(Errno::EINVAL),
        };
        data.fill(0);
        let size = answer.len().min(data.len());
        data[..size].copy_from_slice(&answer[..size]);
        // Only commands without a fixed size return it
        let has_size = matches!(number, 0x06 | 0x09 | 0x19..=0x3f);
        Ok(if has_size { size as i32 } else { 0 })
    }

    fn effect_count(&self) -> u32 {
        self.max_effects.min(MAX_EFFECTS as u32)
    }

    /// Store an effect of an app. The number is that of an older effect, or negative.
    pub fn upload(&mut self, owner: u64, data: &[u8]) -> Result<i16, Errno> {
        if data.len() < SHORT_EFFECT_SIZE || !self.has(EV_FF, u16::from_ne_bytes([data[0], data[1]])) {
            return Err(Errno::EINVAL);
        }
        let wanted = i16::from_ne_bytes([data[2], data[3]]);
        let mut places = self.owners.iter().take(self.effect_count() as usize);
        let place = if wanted < 0 {
            places.position(|other| *other == 0).ok_or(Errno::ENOSPC)?
        } else {
            let place = wanted as usize;
            let is_own = places.nth(place).is_some_and(|other| *other == owner);
            is_own.then_some(place).ok_or(Errno::EINVAL)?
        };
        let mut effect = [0; EFFECT_SIZE];
        let size = data.len().min(EFFECT_SIZE);
        effect[..size].copy_from_slice(&data[..size]);
        effect[2..4].copy_from_slice(&(place as i16).to_ne_bytes());
        self.effects[place] = effect;
        self.owners[place] = owner;
        Ok(place as i16)
    }

    pub fn owns_effect(&self, owner: u64, effect: u16) -> bool {
        self.owners.get(usize::from(effect)) == Some(&owner)
    }

    pub fn owned_effects(&self, owner: u64) -> Vec<u16> {
        let owned = self.owners.iter().enumerate().filter(|(_, other)| **other == owner);
        owned.map(|(place, _)| place as u16).collect()
    }

    pub fn all_effects(&self) -> Vec<u16> {
        let used = self.owners.iter().enumerate().filter(|(_, owner)| **owner != 0);
        used.map(|(place, _)| place as u16).collect()
    }

    pub fn erase(&mut self, effect: u16) {
        self.owners[usize::from(effect)] = 0;
    }
}

/// The provider of a device reads this to find out about a new effect
pub fn upload_event(effect: i16) -> RawEvent {
    RawEvent::new(EV_UINPUT, UPLOAD, effect.into())
}

pub fn erase_event(effect: u16) -> RawEvent {
    RawEvent::new(EV_UINPUT, ERASE, effect.into())
}

/// The kernel prints bits as hexadecimal words, with the highest one first
fn bitmap(bits: &[u8]) -> String {
    let words = bits.chunks(size_of::<usize>()).map(|bytes| {
        let bytes = bytes.iter().enumerate();
        bytes.fold(0u64, |word, (i, byte)| word | u64::from(*byte) << (i * 8))
    });
    let words: Vec<u64> = words.collect();
    let last = words.iter().rposition(|word| *word != 0).unwrap_or(0);
    let words = words[..=last].iter().rev().map(|word| format!("{word:x}"));
    words.collect::<Vec<_>>().join(" ")
}

/// Returns the start and the size of the bits for a kind of event
fn find_bits(kind: u16) -> Option<(usize, usize)> {
    let mut kinds = KINDS.iter();
    kinds.find(|other| other.0 == kind).map(|(_, start, size)| (*start, *size))
}

fn read_i32(data: &[u8], position: usize) -> i32 {
    let bytes = data[position..].first_chunk().copied();
    i32::from_ne_bytes(bytes.unwrap_or_default())
}
