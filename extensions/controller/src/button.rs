use std::collections::{BTreeSet, HashMap, HashSet};

use crate::device::{codes::*, AxisRange, RawEvent};

/// How far a stick or trigger has to move to count as pressed
const PRESS_THRESHOLD: f32 = 0.5;
/// How far it has to return to count as released
const RELEASE_THRESHOLD: f32 = 0.4;
/// Sticks and triggers do not always return to zero
const NEUTRAL_THRESHOLD: f32 = 0.3;

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Button {
    Guide,
    FaceBottom,
    FaceRight,
    FaceLeft,
    FaceTop,
    LeftShoulder,
    RightShoulder,
    LeftTrigger,
    RightTrigger,
    Up,
    Down,
    Left,
    Right,
}

impl Button {
    /// Name of the action in the input map of the project
    pub fn action(self) -> &'static str {
        match self {
            Self::Guide => "ogui_guide",
            Self::FaceBottom => "ogui_south",
            Self::FaceRight => "ogui_east",
            Self::FaceLeft => "ogui_north",
            Self::FaceTop => "ogui_west",
            Self::LeftShoulder => "ogui_tab_left",
            Self::RightShoulder => "ogui_tab_right",
            Self::LeftTrigger => "ogui_left_trigger",
            Self::RightTrigger => "ogui_right_trigger",
            Self::Up => "ui_up",
            Self::Down => "ui_down",
            Self::Left => "ui_left",
            Self::Right => "ui_right",
        }
    }
}

/// Tracks what is pressed on a gamepad
#[derive(Default)]
pub struct GamepadState {
    ranges: HashMap<u16, AxisRange>,
    triggers: Option<(u16, u16)>,
    is_positional: bool,
    keys: HashSet<u16>,
    axes: HashMap<u16, f32>,
    pressed: BTreeSet<Button>,
}

impl GamepadState {
    pub fn new(mut ranges: HashMap<u16, AxisRange>, is_positional: bool) -> Self {
        // Drivers use the Z axes for the triggers or for the right stick
        let has = |code| ranges.contains_key(&code);
        let triggers = if has(ABS_RX) && has(ABS_Z) && has(ABS_RZ) {
            Some((ABS_Z, ABS_RZ))
        } else if has(ABS_BRAKE) && has(ABS_GAS) {
            Some((ABS_BRAKE, ABS_GAS))
        } else {
            None
        };
        let trigger_axes = triggers.map(|t| [t.0, t.1]).unwrap_or_default();
        let sticks = [ABS_X, ABS_Y, ABS_RX, ABS_RY, ABS_Z, ABS_RZ];
        ranges.retain(|code, range| {
            let is_used = sticks.contains(code)
                || trigger_axes.contains(code)
                || [ABS_HAT0X, ABS_HAT0Y].contains(code);
            is_used && range.max > range.min
        });
        Self {
            ranges,
            triggers,
            is_positional,
            ..Default::default()
        }
    }

    /// Apply the given events and return the buttons that changed
    pub fn apply(&mut self, event: RawEvent) -> Vec<(Button, bool)> {
        match event.kind {
            EV_KEY if event.value == 0 => {
                self.keys.remove(&event.code);
            }
            EV_KEY => {
                self.keys.insert(event.code);
            }
            EV_ABS => {
                let Some(value) = self.normalize(event.code, event.value) else {
                    return vec![];
                };
                self.axes.insert(event.code, value);
            }
            _ => return vec![],
        }

        let pressed = self.get_pressed();
        let released = self.pressed.difference(&pressed).map(|b| (*b, false));
        let changes = released
            .chain(pressed.difference(&self.pressed).map(|b| (*b, true)))
            .collect();
        self.pressed = pressed;
        changes
    }

    /// The value of an axis that is not touched, or nothing if there is no such value
    pub fn rest_value(&self, code: u16) -> Option<i32> {
        let range = self.ranges.get(&code)?;
        if self.is_trigger(code) {
            return Some(range.min);
        }
        Some(range.min + (range.max - range.min + 1) / 2)
    }

    pub fn is_at_rest(&self, code: u16, value: i32) -> bool {
        let value = self.normalize(code, value).unwrap_or_default();
        value.abs() < NEUTRAL_THRESHOLD
    }

    fn is_trigger(&self, code: u16) -> bool {
        self.triggers.is_some_and(|t| t.0 == code || t.1 == code)
    }

    fn normalize(&self, code: u16, value: i32) -> Option<f32> {
        let range = self.ranges.get(&code)?;
        let progress = (value - range.min) as f32 / (range.max - range.min) as f32;
        if self.is_trigger(code) {
            return Some(progress);
        }
        Some(progress * 2.0 - 1.0)
    }

    fn get_pressed(&self) -> BTreeSet<Button> {
        let key = |code: u16| self.keys.contains(&code);
        let axis = |code: u16| self.axes.get(&code).copied().unwrap_or_default();
        let is_far = |button: Button, value: f32| {
            let was_pressed = self.pressed.contains(&button);
            value
                > if was_pressed {
                    RELEASE_THRESHOLD
                } else {
                    PRESS_THRESHOLD
                }
        };
        let direction = |button: Button, dpad: u16, happy: u16, sign: f32, axes: [u16; 2]| {
            key(dpad)
                || key(BTN_TRIGGER_HAPPY1 + happy)
                || axes.iter().any(|code| is_far(button, axis(*code) * sign))
        };
        let trigger = |button: Button, code: Option<u16>, digital: u16| match code {
            Some(code) => is_far(button, axis(code)),
            None => key(digital),
        };
        let (left, top) = if self.is_positional {
            (BTN_WEST, BTN_NORTH)
        } else {
            (BTN_NORTH, BTN_WEST)
        };
        let horizontal = [ABS_X, ABS_HAT0X];
        let vertical = [ABS_Y, ABS_HAT0Y];

        use Button::*;
        let states = [
            (Guide, key(BTN_MODE)),
            (FaceBottom, key(BTN_SOUTH)),
            (FaceRight, key(BTN_EAST)),
            (FaceLeft, key(left)),
            (FaceTop, key(top)),
            (LeftShoulder, key(BTN_TL)),
            (RightShoulder, key(BTN_TR)),
            (LeftTrigger, trigger(LeftTrigger, self.triggers.map(|t| t.0), BTN_TL2)),
            (RightTrigger, trigger(RightTrigger, self.triggers.map(|t| t.1), BTN_TR2)),
            (Left, direction(Left, BTN_DPAD_LEFT, 0, -1.0, horizontal)),
            (Right, direction(Right, BTN_DPAD_RIGHT, 1, 1.0, horizontal)),
            (Up, direction(Up, BTN_DPAD_UP, 2, -1.0, vertical)),
            (Down, direction(Down, BTN_DPAD_DOWN, 3, 1.0, vertical)),
        ];
        states.iter().filter(|s| s.1).map(|s| s.0).collect()
    }
}
