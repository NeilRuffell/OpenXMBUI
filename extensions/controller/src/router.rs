//! Decides who gets the input of every controller. This does not access any device.

use std::{
    collections::{BTreeMap, BTreeSet, HashMap, HashSet},
    time::Duration,
};

use crate::{
    button::{Button, GamepadState},
    device::{codes::*, AxisRange, DeviceInfo, RawEvent},
    report::ReportFilter,
};

/// How long apps have no input after the guide button was released, unless the user
/// interface opens
const GUIDE_TIMEOUT: Duration = Duration::from_secs(1);
/// How long the guide button of a released controller has to be held to use it again
const REACQUIRE_TIME: Duration = Duration::from_millis(1500);

#[derive(Clone, Debug, PartialEq)]
pub enum Output {
    /// Controllers were connected, disconnected, released or acquired
    Changed,
    Button {
        id: String,
        button: Button,
        is_pressed: bool,
        /// Set if the button was not released by the user
        is_cancelled: bool,
    },
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Status {
    pub id: String,
    pub name: String,
    pub is_virtual: bool,
    /// Whether the session has exclusive use of it
    pub is_acquired: bool,
}

struct Controller {
    info: DeviceInfo,
    state: GamepadState,
    keys: BTreeSet<u16>,
    axes: BTreeMap<u16, i32>,
    /// What apps see, which is different while they have no input
    app_keys: BTreeSet<u16>,
    app_axes: BTreeMap<u16, i32>,
    /// Held when apps got their input back. They only see these again after a release.
    held_keys: HashSet<u16>,
    held_axes: HashSet<u16>,
    /// Events for apps since the last complete packet
    packet: Vec<RawEvent>,
    is_open: bool,
    is_acquired: bool,
    guide_pressed_at: Option<Duration>,
    /// Buttons that the user interface has to see the release of
    routed: BTreeSet<Button>,
    report: Option<ReportFilter>,
    is_guide_reported: bool,
}

impl Controller {
    /// Start or end the input of apps
    fn set_open(&mut self, is_open: bool) {
        if self.is_open == is_open {
            return;
        }
        self.is_open = is_open;
        if is_open {
            self.held_keys = self.keys.iter().copied().collect();
            let axes = self.axes.iter();
            let held = axes.filter(|(code, value)| !self.state.is_at_rest(**code, **value));
            self.held_axes = held.map(|(code, _)| *code).collect();
            let axes: Vec<(u16, i32)> = self.axes.iter().map(|a| (*a.0, *a.1)).collect();
            for (code, value) in axes {
                self.send_axis(code, value);
            }
        } else {
            let keys = std::mem::take(&mut self.app_keys);
            let released = keys.into_iter().map(|code| RawEvent::new(EV_KEY, code, 0));
            self.packet.extend(released);
            let axes: Vec<u16> = self.axes.keys().copied().collect();
            for code in axes {
                // Axes without a rest position, like a throttle, stay where they are
                if let Some(value) = self.state.rest_value(code) {
                    self.send_axis_value(code, value);
                }
            }
        }
        self.finish_packet();
    }

    fn send_axis(&mut self, code: u16, value: i32) {
        if self.held_axes.contains(&code) {
            if !self.state.is_at_rest(code, value) {
                return;
            }
            self.held_axes.remove(&code);
        }
        self.send_axis_value(code, value);
    }

    fn send_axis_value(&mut self, code: u16, value: i32) {
        if self.app_axes.insert(code, value) != Some(value) {
            self.packet.push(RawEvent::new(EV_ABS, code, value));
        }
    }

    fn send_key(&mut self, event: RawEvent) {
        if event.value == 0 {
            self.held_keys.remove(&event.code);
            if self.app_keys.remove(&event.code) {
                self.packet.push(event);
            }
            return;
        }
        if self.held_keys.contains(&event.code) {
            return;
        }
        self.app_keys.insert(event.code);
        self.packet.push(event);
    }

    fn finish_packet(&mut self) {
        if self.packet.last().is_some_and(|event| event.kind != EV_SYN) {
            self.packet.push(RawEvent::new(EV_SYN, SYN_REPORT, 0));
        }
    }
}

#[derive(Default)]
pub struct Router {
    controllers: BTreeMap<String, Controller>,
    /// Controllers that the user has released, which also applies when they reconnect
    released: HashSet<String>,
    /// Whether the user interface has input, instead of an app
    is_capturing: bool,
    /// Set while the desktop is locked. Nobody has input then.
    is_locked: bool,
    /// Set since the guide button was pressed, until the user interface has decided
    is_deciding: bool,
    guide_released_at: Duration,
    outputs: Vec<Output>,
}

impl Router {
    pub fn new(is_capturing: bool) -> Self {
        Self {
            is_capturing,
            ..Default::default()
        }
    }

    /// Add a controller with the current value of its keys and axes
    pub fn connect(
        &mut self,
        info: DeviceInfo,
        ranges: HashMap<u16, AxisRange>,
        state: &[RawEvent],
        report: Option<ReportFilter>,
    ) {
        let mut controller = Controller {
            state: GamepadState::new(ranges, info.is_positional),
            keys: BTreeSet::new(),
            axes: BTreeMap::new(),
            app_keys: BTreeSet::new(),
            app_axes: BTreeMap::new(),
            held_keys: HashSet::new(),
            held_axes: HashSet::new(),
            packet: vec![],
            is_open: false,
            is_acquired: info.is_private || !self.released.contains(&info.key()),
            guide_pressed_at: None,
            routed: BTreeSet::new(),
            report,
            is_guide_reported: false,
            info,
        };
        for event in state {
            controller.state.apply(*event);
            if event.kind == EV_KEY && event.value != 0 && event.code != BTN_MODE {
                controller.keys.insert(event.code);
            }
            if event.kind == EV_ABS {
                let rest = controller.state.rest_value(event.code);
                controller.axes.insert(event.code, event.value);
                controller.app_axes.insert(event.code, rest.unwrap_or(event.value));
            }
        }
        self.controllers.insert(controller.info.id.clone(), controller);
        self.outputs.push(Output::Changed);
        self.update();
    }

    pub fn disconnect(&mut self, id: &str) {
        let Some(controller) = self.controllers.remove(id) else {
            return;
        };
        let buttons = controller.routed.into_iter();
        self.outputs.extend(buttons.map(|button| cancel(id, button)));
        self.outputs.push(Output::Changed);
        // The release of the guide button never arrives, and apps would wait for it
        if controller.guide_pressed_at.is_some() || controller.is_guide_reported {
            self.is_deciding = false;
            self.update();
        }
    }

    /// Give input to the user interface, or to the running app
    pub fn set_capturing(&mut self, is_capturing: bool) {
        // This is also repeated while nothing changes
        if self.is_capturing == is_capturing {
            return;
        }
        self.is_capturing = is_capturing;
        self.is_deciding = false;
        if !is_capturing {
            self.cancel_routed(false);
        }
        self.update();
    }

    pub fn set_locked(&mut self, is_locked: bool) {
        if self.is_locked == is_locked {
            return;
        }
        self.is_locked = is_locked;
        self.is_deciding = false;
        self.cancel_routed(true);
        self.update();
    }

    /// Give a controller back to the desktop, or use it again. This applies to all
    /// controllers if there is no ID.
    pub fn set_released(&mut self, id: &str, is_released: bool) {
        for (key, controller) in &mut self.controllers {
            if controller.info.is_private || !id.is_empty() && id != key {
                continue;
            }
            if is_released {
                self.released.insert(controller.info.key());
            } else {
                self.released.remove(&controller.info.key());
            }
            if controller.is_acquired != is_released {
                continue;
            }
            controller.is_acquired = !is_released;
            controller.guide_pressed_at = None;
            let routed = std::mem::take(&mut controller.routed);
            self.outputs.extend(routed.into_iter().map(|button| cancel(key, button)));
            self.outputs.push(Output::Changed);
        }
        self.update();
    }

    /// Whether the session should have exclusive use of a controller
    pub fn is_acquired(&self, id: &str) -> bool {
        self.controllers.get(id).is_some_and(|c| c.is_acquired)
    }

    /// Whether apps may use the motors, lights and triggers of a controller
    pub fn is_open(&self, id: &str) -> bool {
        self.controllers.get(id).is_some_and(|c| c.is_open)
    }

    pub fn handle_event(&mut self, id: &str, event: RawEvent, now: Duration) {
        let is_guide = event.kind == EV_KEY && event.code == BTN_MODE;
        let is_private = self.controllers.get(id).is_some_and(|c| c.info.is_private);
        if is_guide && event.value != 2 && !is_private {
            self.handle_guide(id, event.value != 0, now);
        }
        let Some(controller) = self.controllers.get_mut(id) else {
            return;
        };
        let is_open = controller.is_open;
        match event.kind {
            EV_KEY if !is_guide => {
                if event.value == 0 {
                    controller.keys.remove(&event.code);
                } else {
                    controller.keys.insert(event.code);
                }
                if is_open {
                    controller.send_key(event);
                }
            }
            EV_ABS => {
                controller.axes.insert(event.code, event.value);
                if is_open {
                    controller.send_axis(event.code, event.value);
                }
            }
            EV_SYN if event.code == SYN_REPORT => controller.finish_packet(),
            // Others are not forwarded, because EV_MSC reveals the guide button
            _ => (),
        }
        let buttons = controller.state.apply(event);
        // This is the input of another controller again
        if is_private {
            return;
        }
        for (button, is_pressed) in buttons {
            self.route(id, button, is_pressed);
        }
    }

    /// Filter a raw report. Returns false if apps must not receive it.
    pub fn handle_report(&mut self, id: &str, report: &mut [u8], now: Duration) -> bool {
        let Some(controller) = self.controllers.get_mut(id) else {
            return false;
        };
        let Some(filter) = controller.report.as_ref() else {
            return false;
        };
        // The same press also arrives as an event, which may happen earlier or later
        let is_guide = filter.is_guide_pressed(report);
        let was_guide = std::mem::replace(&mut controller.is_guide_reported, is_guide);
        let is_known = controller.guide_pressed_at.is_some();
        if is_guide != was_guide && !is_known && controller.is_acquired {
            self.set_guide(is_guide, now);
        }
        let Some(controller) = self.controllers.get_mut(id) else {
            return false;
        };
        let is_open = controller.is_open;
        let filter = controller.report.as_mut();
        filter.is_some_and(|filter| filter.apply(report, is_open))
    }

    fn handle_guide(&mut self, id: &str, is_pressed: bool, now: Duration) {
        let Some(controller) = self.controllers.get_mut(id) else {
            return;
        };
        controller.guide_pressed_at = is_pressed.then_some(now);
        if !controller.is_acquired {
            return;
        }
        self.set_guide(is_pressed, now);
    }

    /// Apps lose their input before the user interface can react
    fn set_guide(&mut self, is_pressed: bool, now: Duration) {
        if is_pressed {
            self.is_deciding = !self.is_capturing;
        }
        self.guide_released_at = if is_pressed { Duration::MAX } else { now };
        self.update();
    }

    /// Handle everything that depends on time
    pub fn tick(&mut self, now: Duration) {
        if self.is_deciding && now >= self.guide_released_at.saturating_add(GUIDE_TIMEOUT) {
            self.is_deciding = false;
            self.update();
        }
        let is_held = |c: &Controller| {
            !c.is_acquired && c.guide_pressed_at.is_some_and(|time| now >= time + REACQUIRE_TIME)
        };
        let held = self.controllers.iter().filter(|c| is_held(c.1));
        let ids: Vec<String> = held.map(|c| c.0.clone()).collect();
        for id in ids {
            log::info!("The user wants to use {id} again");
            self.set_released(&id, false);
        }
    }

    fn route(&mut self, id: &str, button: Button, is_pressed: bool) {
        // Programs like Steam send the input of a real controller again
        let has_physical = self.controllers.values().any(|c| !c.info.is_virtual);
        let Some(controller) = self.controllers.get_mut(id) else {
            return;
        };
        if is_pressed {
            let is_wanted = button == Button::Guide || self.is_capturing;
            let is_ignored = self.is_locked || !controller.is_acquired || !controller.info.is_gamepad;
            if !is_wanted || is_ignored || (controller.info.is_virtual && has_physical) {
                return;
            }
            controller.routed.insert(button);
        } else if !controller.routed.remove(&button) {
            return;
        }
        self.outputs.push(Output::Button {
            id: id.to_string(),
            button,
            is_pressed,
            is_cancelled: false,
        });
    }

    /// Release what the user interface sees as pressed. The guide button is used while an
    /// app has input too, so it is only included if nobody has input.
    fn cancel_routed(&mut self, with_guide: bool) {
        for (id, controller) in self.controllers.iter_mut() {
            let routed = std::mem::take(&mut controller.routed);
            for button in routed {
                if button == Button::Guide && !with_guide {
                    controller.routed.insert(button);
                    continue;
                }
                self.outputs.push(cancel(id, button));
            }
        }
    }

    fn update(&mut self) {
        let is_open = !self.is_capturing && !self.is_locked && !self.is_deciding;
        for controller in self.controllers.values_mut() {
            controller.set_open(is_open && controller.is_acquired);
        }
    }

    /// The keys that apps see as pressed
    pub fn app_keys(&self, id: &str) -> impl Iterator<Item = u16> + '_ {
        let controller = self.controllers.get(id);
        controller.into_iter().flat_map(|c| c.app_keys.iter().copied())
    }

    /// The value that apps see for an axis
    pub fn app_axis(&self, id: &str, code: u16) -> Option<i32> {
        self.controllers.get(id)?.app_axes.get(&code).copied()
    }

    /// Returns the complete packets of events for apps
    pub fn take_packets(&mut self) -> Vec<(String, Vec<RawEvent>)> {
        let is_complete = |c: &Controller| c.packet.last().is_some_and(|event| event.kind == EV_SYN);
        let controllers = self.controllers.iter_mut().filter(|c| is_complete(c.1));
        controllers
            .map(|(id, c)| (id.clone(), std::mem::take(&mut c.packet)))
            .collect()
    }

    pub fn take_outputs(&mut self) -> Vec<Output> {
        std::mem::take(&mut self.outputs)
    }

    pub fn status(&self) -> Vec<Status> {
        let controllers = self.controllers.values().filter(|c| !c.info.is_private);
        controllers
            .map(|c| Status {
                id: c.info.id.clone(),
                name: c.info.name.clone(),
                is_virtual: c.info.is_virtual,
                is_acquired: c.is_acquired,
            })
            .collect()
    }
}

fn cancel(id: &str, button: Button) -> Output {
    Output::Button {
        id: id.to_string(),
        button,
        is_pressed: false,
        is_cancelled: true,
    }
}
