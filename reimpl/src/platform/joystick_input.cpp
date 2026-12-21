#include "platform/joystick_input.hpp"

#include <algorithm>
#include <cmath>
#include <cstdlib>

namespace mappy {

namespace {

std::string guid_to_string(SDL_JoystickGUID guid) {
    char buf[64]{};
    SDL_JoystickGetGUIDString(guid, buf, static_cast<int>(sizeof(buf)));
    return normalize_guid(buf);
}

uint8_t hat_dir_mask(JoyHatDir dir) {
    switch (dir) {
        case JoyHatDir::Up:    return SDL_HAT_UP;
        case JoyHatDir::Down:  return SDL_HAT_DOWN;
        case JoyHatDir::Left:  return SDL_HAT_LEFT;
        case JoyHatDir::Right: return SDL_HAT_RIGHT;
    }
    return 0;
}

bool binding_from_sdl_bind(const SDL_GameControllerButtonBind& bind,
                           int axis_sign,
                           JoyBinding& out) {
    if (bind.bindType == SDL_CONTROLLER_BINDTYPE_BUTTON) {
        out = JoyBinding{JoyBindKind::Button, bind.value.button, JoyHatDir::Up, 1};
        return true;
    }
    if (bind.bindType == SDL_CONTROLLER_BINDTYPE_HAT) {
        const int mask = bind.value.hat.hat_mask;
        JoyHatDir dir = JoyHatDir::Up;
        if ((mask & SDL_HAT_UP) != 0) {
            dir = JoyHatDir::Up;
        } else if ((mask & SDL_HAT_DOWN) != 0) {
            dir = JoyHatDir::Down;
        } else if ((mask & SDL_HAT_LEFT) != 0) {
            dir = JoyHatDir::Left;
        } else if ((mask & SDL_HAT_RIGHT) != 0) {
            dir = JoyHatDir::Right;
        } else {
            return false;
        }
        out = JoyBinding{JoyBindKind::Hat, bind.value.hat.hat, dir, 1};
        return true;
    }
    if (bind.bindType == SDL_CONTROLLER_BINDTYPE_AXIS) {
        out = JoyBinding{JoyBindKind::Axis, bind.value.axis, JoyHatDir::Up, axis_sign < 0 ? -1 : 1};
        return true;
    }
    return false;
}

bool binding_used_by_other_action(const JoyProfile& profile, JoyAction self, const JoyBinding& b) {
    if (b.is_none()) {
        return false;
    }
    const std::size_t self_idx = static_cast<std::size_t>(self);
    for (std::size_t a = 0; a < kJoyActionCount; ++a) {
        if (a == self_idx) {
            continue;
        }
        if (profile.bindings[a][0] == b || profile.bindings[a][1] == b) {
            return true;
        }
    }
    return false;
}

bool binding_used_by_any_action(const JoyProfile& profile, const JoyBinding& b) {
    if (b.is_none()) {
        return false;
    }
    for (std::size_t a = 0; a < kJoyActionCount; ++a) {
        if (profile.bindings[a][0] == b || profile.bindings[a][1] == b) {
            return true;
        }
    }
    return false;
}

bool eval_digital_binding(const JoyBinding& b, const RawJoystickSnapshot& snap) {
    if (b.kind == JoyBindKind::Button) {
        return b.index >= 0 &&
               static_cast<std::size_t>(b.index) < snap.buttons.size() &&
               snap.buttons[static_cast<std::size_t>(b.index)];
    }
    if (b.kind == JoyBindKind::Hat) {
        return b.index >= 0 &&
               static_cast<std::size_t>(b.index) < snap.hats.size() &&
               (snap.hats[static_cast<std::size_t>(b.index)] & hat_dir_mask(b.hat_dir)) != 0;
    }
    return false;
}

}  // namespace

std::string format_joy_binding_display(const JoyBinding& binding, const ControllerHintMap& hints) {
    if (binding.is_none()) {
        return "-";
    }
    const std::string key = format_joy_binding(binding);
    const auto it = hints.find(key);
    if (it != hints.end() && !it->second.empty()) {
        return key + " (" + it->second + ")";
    }
    return key;
}

void JoyProfileEvaluator::reset() {
    for (auto& pair : latch_) {
        pair[0] = false;
        pair[1] = false;
    }
    menu_axis_up_latch_ = false;
    menu_axis_down_latch_ = false;
}

EvaluatedJoyActions JoyProfileEvaluator::evaluate(const JoyProfile& profile,
                                                  const RawJoystickSnapshot& snap,
                                                  const JoyBinding& auto_dpad_left,
                                                  const JoyBinding& auto_dpad_right,
                                                  const JoyBinding& auto_dpad_up,
                                                  const JoyBinding& auto_dpad_down,
                                                  const JoyBinding& auto_axis_up,
                                                  const JoyBinding& auto_axis_down) {
    EvaluatedJoyActions out;
    if (!snap.connected) {
        reset();
        return out;
    }

    const double dz = clamp_deadzone(profile.deadzone);
    const int act_thresh = static_cast<int>(std::lround(dz * 32767.0));
    const int rel_thresh = static_cast<int>(std::lround(std::max(0.08, dz - 0.08) * 32767.0));

    for (std::size_t a = 0; a < kJoyActionCount; ++a) {
        bool any = false;
        for (int c = 0; c < 2; ++c) {
            const JoyBinding& b = profile.bindings[a][c];
            bool pressed = false;
            switch (b.kind) {
                case JoyBindKind::None:
                    pressed = false;
                    break;
                case JoyBindKind::Button:
                    if (b.index >= 0 && static_cast<std::size_t>(b.index) < snap.buttons.size()) {
                        pressed = snap.buttons[static_cast<std::size_t>(b.index)];
                    }
                    break;
                case JoyBindKind::Hat:
                    if (b.index >= 0 && static_cast<std::size_t>(b.index) < snap.hats.size()) {
                        pressed = (snap.hats[static_cast<std::size_t>(b.index)] & hat_dir_mask(b.hat_dir)) != 0;
                    }
                    break;
                case JoyBindKind::Axis:
                    if (b.index >= 0 && static_cast<std::size_t>(b.index) < snap.axes.size()) {
                        const int val = static_cast<int>(snap.axes[static_cast<std::size_t>(b.index)]);
                        const int thresh = latch_[a][c] ? rel_thresh : act_thresh;
                        if (b.axis_sign < 0) {
                            pressed = (val <= -thresh);
                        } else {
                            pressed = (val >= thresh);
                        }
                    }
                    break;
            }
            latch_[a][c] = pressed;
            any = any || pressed;
        }
        out.active[a] = any;
    }

    // Automatic D-pad Left/Right without requiring manual setup in joystick.ini,
    // unless the user explicitly bound that D-pad input to a different action.
    const std::size_t left_idx = static_cast<std::size_t>(JoyAction::P1Left);
    const std::size_t right_idx = static_cast<std::size_t>(JoyAction::P1Right);
    if (!out.active[left_idx] &&
        !auto_dpad_left.is_none() &&
        !binding_used_by_other_action(profile, JoyAction::P1Left, auto_dpad_left) &&
        eval_digital_binding(auto_dpad_left, snap)) {
        out.active[left_idx] = true;
    }
    if (!out.active[right_idx] &&
        !auto_dpad_right.is_none() &&
        !binding_used_by_other_action(profile, JoyAction::P1Right, auto_dpad_right) &&
        eval_digital_binding(auto_dpad_right, snap)) {
        out.active[right_idx] = true;
    }

    out.controls.p1_left = out.active[left_idx];
    out.controls.p1_right = out.active[right_idx];
    out.controls.p1_button = out.active[static_cast<std::size_t>(JoyAction::P1Button)];
    out.controls.start1 = out.active[static_cast<std::size_t>(JoyAction::Start1)];

    out.shortcuts.reset = out.active[static_cast<std::size_t>(JoyAction::Reset)];
    out.shortcuts.next_scene = out.active[static_cast<std::size_t>(JoyAction::NextScene)];
    out.shortcuts.toggle_loop = out.active[static_cast<std::size_t>(JoyAction::ToggleLoop)];
    out.shortcuts.quit = out.active[static_cast<std::size_t>(JoyAction::Quit)];

    auto eval_axis_menu = [&](const JoyBinding& b, bool& latch) {
        bool pressed = false;
        if (b.kind == JoyBindKind::Axis &&
            !binding_used_by_any_action(profile, b) &&
            b.index >= 0 &&
            static_cast<std::size_t>(b.index) < snap.axes.size()) {
            const int val = static_cast<int>(snap.axes[static_cast<std::size_t>(b.index)]);
            const int thresh = latch ? rel_thresh : act_thresh;
            pressed = (b.axis_sign < 0) ? (val <= -thresh) : (val >= thresh);
        }
        latch = pressed;
        return pressed;
    };

    const bool dpad_up = !auto_dpad_up.is_none() &&
                         !binding_used_by_any_action(profile, auto_dpad_up) &&
                         eval_digital_binding(auto_dpad_up, snap);
    const bool dpad_down = !auto_dpad_down.is_none() &&
                           !binding_used_by_any_action(profile, auto_dpad_down) &&
                           eval_digital_binding(auto_dpad_down, snap);
    const bool axis_up = eval_axis_menu(auto_axis_up, menu_axis_up_latch_);
    const bool axis_down = eval_axis_menu(auto_axis_down, menu_axis_down_latch_);
    out.menu_up = dpad_up || axis_up;
    out.menu_down = dpad_down || axis_down;
    return out;
}

void JoyInputCapturer::begin(const JoyBinding& wait_release_of) {
    active_ = true;
    armed_ = false;
    wait_release_ = wait_release_of;
    rest_axes_.clear();
}

void JoyInputCapturer::cancel() {
    active_ = false;
    armed_ = false;
    wait_release_ = JoyBinding{};
    rest_axes_.clear();
}

bool JoyInputCapturer::poll(const RawJoystickSnapshot& snap, double deadzone, JoyBinding& out) {
    if (!active_ || !snap.connected) {
        return false;
    }

    if (!armed_) {
        for (bool pressed : snap.buttons) {
            if (pressed) {
                return false;
            }
        }
        for (uint8_t hat : snap.hats) {
            if (hat != SDL_HAT_CENTERED) {
                return false;
            }
        }
        for (int16_t axis : snap.axes) {
            if (static_cast<int>(axis) > 12000) {
                return false;
            }
        }
        if (wait_release_.kind == JoyBindKind::Axis &&
            wait_release_.index >= 0 &&
            static_cast<std::size_t>(wait_release_.index) < snap.axes.size()) {
            const int v = static_cast<int>(snap.axes[static_cast<std::size_t>(wait_release_.index)]);
            if (wait_release_.axis_sign < 0 && v < -10000) {
                return false;
            }
            if (wait_release_.axis_sign > 0 && v > 8000) {
                return false;
            }
        }
        rest_axes_ = snap.axes;
        armed_ = true;
        return false;
    }

    for (std::size_t b = 0; b < snap.buttons.size(); ++b) {
        if (snap.buttons[b]) {
            out = JoyBinding{JoyBindKind::Button, static_cast<int>(b), JoyHatDir::Up, 1};
            cancel();
            return true;
        }
    }

    for (std::size_t h = 0; h < snap.hats.size(); ++h) {
        const uint8_t mask = snap.hats[h];
        if (mask == SDL_HAT_CENTERED) {
            continue;
        }
        JoyHatDir dir = JoyHatDir::Up;
        if ((mask & SDL_HAT_LEFT) != 0) {
            dir = JoyHatDir::Left;
        } else if ((mask & SDL_HAT_RIGHT) != 0) {
            dir = JoyHatDir::Right;
        } else if ((mask & SDL_HAT_UP) != 0) {
            dir = JoyHatDir::Up;
        } else if ((mask & SDL_HAT_DOWN) != 0) {
            dir = JoyHatDir::Down;
        } else {
            continue;
        }
        out = JoyBinding{JoyBindKind::Hat, static_cast<int>(h), dir, 1};
        cancel();
        return true;
    }

    const int stick_thresh = std::max(16384, static_cast<int>(std::lround(clamp_deadzone(deadzone) * 32767.0)));
    for (std::size_t a = 0; a < snap.axes.size(); ++a) {
        const int rest = (a < rest_axes_.size()) ? static_cast<int>(rest_axes_[a]) : 0;
        const int val = static_cast<int>(snap.axes[a]);
        if (rest < -20000) {
            // Analog triggers commonly rest at -32768; only fire when pushed clearly positive.
            if (val > 8000 && (val - rest) > 28000) {
                out = JoyBinding{JoyBindKind::Axis, static_cast<int>(a), JoyHatDir::Up, 1};
                cancel();
                return true;
            }
        } else if (std::abs(rest) <= 12000) {
            if (val >= stick_thresh) {
                out = JoyBinding{JoyBindKind::Axis, static_cast<int>(a), JoyHatDir::Up, 1};
                cancel();
                return true;
            }
            if (val <= -stick_thresh) {
                out = JoyBinding{JoyBindKind::Axis, static_cast<int>(a), JoyHatDir::Up, -1};
                cancel();
                return true;
            }
        }
    }

    return false;
}

JoystickManager::~JoystickManager() {
    shutdown();
}

bool JoystickManager::init(const JoystickConfig& cfg, std::string& warning_out) {
    shutdown();
    config_ = cfg;
    const Uint32 flags = SDL_INIT_JOYSTICK | SDL_INIT_GAMECONTROLLER;
    if ((SDL_WasInit(flags) & flags) != flags) {
        if (SDL_InitSubSystem(flags) != 0) {
            warning_out = std::string("SDL_InitSubSystem failed: ") + SDL_GetError();
            return false;
        }
        owned_subsystem_ = true;
    }
    initialized_ = true;
    SDL_JoystickEventState(SDL_ENABLE);
    SDL_GameControllerEventState(SDL_ENABLE);

    const int count = SDL_NumJoysticks();
    for (int i = 0; i < count; ++i) {
        open_device_at(i);
    }
    choose_preferred_device();
    return true;
}

void JoystickManager::shutdown() {
    close_all();
    evaluator_.reset();
    if (initialized_ && owned_subsystem_) {
        SDL_QuitSubSystem(SDL_INIT_JOYSTICK | SDL_INIT_GAMECONTROLLER);
    }
    initialized_ = false;
    owned_subsystem_ = false;
}

void JoystickManager::set_config(const JoystickConfig& cfg) {
    config_ = cfg;
    evaluator_.reset();
}

void JoystickManager::open_device_at(int sdl_index) {
    if (sdl_index < 0 || sdl_index >= SDL_NumJoysticks()) {
        return;
    }
    SDL_Joystick* joy = SDL_JoystickOpen(sdl_index);
    if (!joy) {
        return;
    }
    const SDL_JoystickID inst = SDL_JoystickInstanceID(joy);
    for (const DeviceEntry& existing : devices_) {
        if (existing.instance_id == inst) {
            SDL_JoystickClose(joy);
            return;
        }
    }

    DeviceEntry entry;
    entry.joystick = joy;
    entry.instance_id = inst;
    entry.guid = guid_to_string(SDL_JoystickGetGUID(joy));
    const char* raw_name = SDL_JoystickName(joy);
    entry.name = (raw_name != nullptr && raw_name[0] != '\0') ? raw_name : "Unknown Joystick";
    if (SDL_IsGameController(sdl_index) == SDL_TRUE) {
        entry.controller = SDL_GameControllerOpen(sdl_index);
        entry.is_game_controller = (entry.controller != nullptr);
    }
    entry.has_rumble = (SDL_JoystickHasRumble(joy) == SDL_TRUE);
    if (entry.controller) {
        JoyBinding dpad_bind;
        if (binding_from_sdl_bind(
                SDL_GameControllerGetBindForButton(entry.controller, SDL_CONTROLLER_BUTTON_DPAD_LEFT),
                1, dpad_bind)) {
            entry.auto_dpad_left = dpad_bind;
        }
        if (binding_from_sdl_bind(
                SDL_GameControllerGetBindForButton(entry.controller, SDL_CONTROLLER_BUTTON_DPAD_RIGHT),
                1, dpad_bind)) {
            entry.auto_dpad_right = dpad_bind;
        }
        if (binding_from_sdl_bind(
                SDL_GameControllerGetBindForButton(entry.controller, SDL_CONTROLLER_BUTTON_DPAD_UP),
                1, dpad_bind)) {
            entry.auto_dpad_up = dpad_bind;
        }
        if (binding_from_sdl_bind(
                SDL_GameControllerGetBindForButton(entry.controller, SDL_CONTROLLER_BUTTON_DPAD_DOWN),
                1, dpad_bind)) {
            entry.auto_dpad_down = dpad_bind;
        }
        const SDL_GameControllerButtonBind lefty_bind =
            SDL_GameControllerGetBindForAxis(entry.controller, SDL_CONTROLLER_AXIS_LEFTY);
        if (binding_from_sdl_bind(lefty_bind, -1, dpad_bind)) {
            entry.auto_axis_up = dpad_bind;
        }
        if (binding_from_sdl_bind(lefty_bind, 1, dpad_bind)) {
            entry.auto_axis_down = dpad_bind;
        }
    }
    entry.hints = build_hints_for(entry);
    entry.fallback_preset = build_preset_for(entry);
    devices_.push_back(std::move(entry));
}

void JoystickManager::close_device_by_instance(SDL_JoystickID instance_id) {
    for (std::size_t i = 0; i < devices_.size(); ++i) {
        if (devices_[i].instance_id != instance_id) {
            continue;
        }
        const bool was_active = (static_cast<int>(i) == active_index_);
        if (devices_[i].joystick && devices_[i].has_rumble) {
            (void)SDL_JoystickRumble(devices_[i].joystick, 0, 0, 0);
        }
        if (devices_[i].controller) {
            SDL_GameControllerClose(devices_[i].controller);
        }
        if (devices_[i].joystick) {
            SDL_JoystickClose(devices_[i].joystick);
        }
        devices_.erase(devices_.begin() + static_cast<std::ptrdiff_t>(i));
        if (devices_.empty()) {
            active_index_ = -1;
            evaluator_.reset();
        } else if (was_active) {
            active_index_ = -1;
            evaluator_.reset();
            choose_preferred_device();
        } else if (static_cast<int>(i) < active_index_) {
            --active_index_;
        }
        return;
    }
}

void JoystickManager::close_all() {
    for (DeviceEntry& entry : devices_) {
        if (entry.joystick && entry.has_rumble) {
            (void)SDL_JoystickRumble(entry.joystick, 0, 0, 0);
        }
        if (entry.controller) {
            SDL_GameControllerClose(entry.controller);
            entry.controller = nullptr;
        }
        if (entry.joystick) {
            SDL_JoystickClose(entry.joystick);
            entry.joystick = nullptr;
        }
    }
    devices_.clear();
    active_index_ = -1;
}

void JoystickManager::choose_preferred_device() {
    if (devices_.empty()) {
        active_index_ = -1;
        return;
    }
    const std::string pref = normalize_guid(config_.preferred_guid);
    if (!pref.empty()) {
        for (std::size_t i = 0; i < devices_.size(); ++i) {
            if (devices_[i].guid == pref) {
                active_index_ = static_cast<int>(i);
                return;
            }
        }
    }
    for (std::size_t i = 0; i < devices_.size(); ++i) {
        if (config_.find_profile(devices_[i].guid) != nullptr) {
            active_index_ = static_cast<int>(i);
            return;
        }
    }
    active_index_ = 0;
}

ControllerHintMap JoystickManager::build_hints_for(const DeviceEntry& entry) const {
    ControllerHintMap map;
    if (!entry.controller) {
        return map;
    }
    const struct BtnHint {
        SDL_GameControllerButton btn;
        const char* label;
    } btn_hints[] = {
        {SDL_CONTROLLER_BUTTON_A, "A"},
        {SDL_CONTROLLER_BUTTON_B, "B"},
        {SDL_CONTROLLER_BUTTON_X, "X"},
        {SDL_CONTROLLER_BUTTON_Y, "Y"},
        {SDL_CONTROLLER_BUTTON_BACK, "Back"},
        {SDL_CONTROLLER_BUTTON_GUIDE, "Guide"},
        {SDL_CONTROLLER_BUTTON_START, "Start"},
        {SDL_CONTROLLER_BUTTON_LEFTSTICK, "L3"},
        {SDL_CONTROLLER_BUTTON_RIGHTSTICK, "R3"},
        {SDL_CONTROLLER_BUTTON_LEFTSHOULDER, "LB"},
        {SDL_CONTROLLER_BUTTON_RIGHTSHOULDER, "RB"},
        {SDL_CONTROLLER_BUTTON_DPAD_UP, "D-Up"},
        {SDL_CONTROLLER_BUTTON_DPAD_DOWN, "D-Down"},
        {SDL_CONTROLLER_BUTTON_DPAD_LEFT, "D-Left"},
        {SDL_CONTROLLER_BUTTON_DPAD_RIGHT, "D-Right"},
    };
    for (const BtnHint& h : btn_hints) {
        JoyBinding b;
        if (binding_from_sdl_bind(SDL_GameControllerGetBindForButton(entry.controller, h.btn), 1, b)) {
            map[format_joy_binding(b)] = h.label;
        }
    }
    const struct AxisHint {
        SDL_GameControllerAxis axis;
        const char* neg_label;
        const char* pos_label;
        bool trigger;
    } axis_hints[] = {
        {SDL_CONTROLLER_AXIS_LEFTX, "LeftX-", "LeftX+", false},
        {SDL_CONTROLLER_AXIS_LEFTY, "LeftY-", "LeftY+", false},
        {SDL_CONTROLLER_AXIS_RIGHTX, "RightX-", "RightX+", false},
        {SDL_CONTROLLER_AXIS_RIGHTY, "RightY-", "RightY+", false},
        {SDL_CONTROLLER_AXIS_TRIGGERLEFT, "", "L-Trig", true},
        {SDL_CONTROLLER_AXIS_TRIGGERRIGHT, "", "R-Trig", true},
    };
    for (const AxisHint& h : axis_hints) {
        const SDL_GameControllerButtonBind bind = SDL_GameControllerGetBindForAxis(entry.controller, h.axis);
        JoyBinding pos_b;
        if (binding_from_sdl_bind(bind, 1, pos_b)) {
            map[format_joy_binding(pos_b)] = h.pos_label;
        }
        if (!h.trigger) {
            JoyBinding neg_b;
            if (binding_from_sdl_bind(bind, -1, neg_b)) {
                map[format_joy_binding(neg_b)] = h.neg_label;
            }
        }
    }
    return map;
}

JoyProfile JoystickManager::build_preset_for(const DeviceEntry& entry) const {
    JoyProfile profile;
    profile.guid = entry.guid;
    profile.name = entry.name;
    profile.deadzone = kDefaultDeadzone;

    if (entry.controller) {
        JoyBinding b;
        if (binding_from_sdl_bind(
                SDL_GameControllerGetBindForButton(entry.controller, SDL_CONTROLLER_BUTTON_DPAD_LEFT), 1, b)) {
            profile.assign_binding(JoyAction::P1Left, 0, b);
        }
        if (binding_from_sdl_bind(
                SDL_GameControllerGetBindForAxis(entry.controller, SDL_CONTROLLER_AXIS_LEFTX), -1, b)) {
            profile.assign_binding(JoyAction::P1Left, 1, b);
        }
        if (binding_from_sdl_bind(
                SDL_GameControllerGetBindForButton(entry.controller, SDL_CONTROLLER_BUTTON_DPAD_RIGHT), 1, b)) {
            profile.assign_binding(JoyAction::P1Right, 0, b);
        }
        if (binding_from_sdl_bind(
                SDL_GameControllerGetBindForAxis(entry.controller, SDL_CONTROLLER_AXIS_LEFTX), 1, b)) {
            profile.assign_binding(JoyAction::P1Right, 1, b);
        }
        if (binding_from_sdl_bind(
                SDL_GameControllerGetBindForButton(entry.controller, SDL_CONTROLLER_BUTTON_A), 1, b)) {
            profile.assign_binding(JoyAction::P1Button, 0, b);
        }
        if (binding_from_sdl_bind(
                SDL_GameControllerGetBindForButton(entry.controller, SDL_CONTROLLER_BUTTON_B), 1, b)) {
            profile.assign_binding(JoyAction::P1Button, 1, b);
        }
        if (binding_from_sdl_bind(
                SDL_GameControllerGetBindForButton(entry.controller, SDL_CONTROLLER_BUTTON_START), 1, b)) {
            profile.assign_binding(JoyAction::Start1, 0, b);
        }
        return profile;
    }

    // Minimal fallback for generic HID joysticks when user explicitly requests preset.
    if (entry.joystick) {
        if (SDL_JoystickNumHats(entry.joystick) > 0) {
            profile.assign_binding(JoyAction::P1Left, 0, JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Left, 1});
            profile.assign_binding(JoyAction::P1Right, 0, JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Right, 1});
        }
        if (SDL_JoystickNumAxes(entry.joystick) > 0) {
            const int col = SDL_JoystickNumHats(entry.joystick) > 0 ? 1 : 0;
            profile.assign_binding(JoyAction::P1Left, col, JoyBinding{JoyBindKind::Axis, 0, JoyHatDir::Up, -1});
            profile.assign_binding(JoyAction::P1Right, col, JoyBinding{JoyBindKind::Axis, 0, JoyHatDir::Up, 1});
        }
        const int num_buttons = SDL_JoystickNumButtons(entry.joystick);
        if (num_buttons > 0) {
            profile.assign_binding(JoyAction::P1Button, 0, JoyBinding{JoyBindKind::Button, 0, JoyHatDir::Up, 1});
        }
        if (num_buttons > 7) {
            profile.assign_binding(JoyAction::Start1, 0, JoyBinding{JoyBindKind::Button, 7, JoyHatDir::Up, 1});
        }
    }
    return profile;
}

bool JoystickManager::handle_sdl_event(const SDL_Event& ev) {
    if (!initialized_) {
        return false;
    }
    if (ev.type == SDL_JOYDEVICEADDED) {
        const SDL_JoystickID prev_active_id =
            (active_index_ >= 0 && active_index_ < device_count())
                ? devices_[static_cast<std::size_t>(active_index_)].instance_id
                : -1;
        open_device_at(ev.jdevice.which);
        if (prev_active_id < 0) {
            choose_preferred_device();
            evaluator_.reset();
        }
        return true;
    }
    if (ev.type == SDL_JOYDEVICEREMOVED) {
        close_device_by_instance(ev.jdevice.which);
        return true;
    }
    return false;
}

bool JoystickManager::select_device_index(int index) {
    if (index < 0 || index >= device_count()) {
        return false;
    }
    if (active_index_ != index) {
        active_index_ = index;
        evaluator_.reset();
    }
    return true;
}

std::vector<RawJoystickSnapshot> JoystickManager::capture_all_snapshots() const {
    std::vector<RawJoystickSnapshot> out;
    out.reserve(devices_.size());
    for (int i = 0; i < device_count(); ++i) {
        out.push_back(capture_raw_snapshot(i));
    }
    return out;
}

RawJoystickSnapshot JoystickManager::capture_raw_snapshot(int index) const {
    RawJoystickSnapshot snap;
    const int target = (index < 0) ? active_index_ : index;
    if (!initialized_ || target < 0 || target >= device_count()) {
        return snap;
    }
    const DeviceEntry& entry = devices_[static_cast<std::size_t>(target)];
    if (!entry.joystick) {
        return snap;
    }
    snap.connected = true;
    snap.instance_id = static_cast<int>(entry.instance_id);
    snap.guid = entry.guid;
    snap.name = entry.name;
    snap.is_game_controller = entry.is_game_controller;
    snap.has_rumble = entry.has_rumble;

    const int nbtn = std::max(0, SDL_JoystickNumButtons(entry.joystick));
    snap.buttons.resize(static_cast<std::size_t>(nbtn), false);
    for (int b = 0; b < nbtn; ++b) {
        snap.buttons[static_cast<std::size_t>(b)] = (SDL_JoystickGetButton(entry.joystick, b) != 0);
    }

    const int nhat = std::max(0, SDL_JoystickNumHats(entry.joystick));
    snap.hats.resize(static_cast<std::size_t>(nhat), SDL_HAT_CENTERED);
    for (int h = 0; h < nhat; ++h) {
        snap.hats[static_cast<std::size_t>(h)] = SDL_JoystickGetHat(entry.joystick, h);
    }

    const int naxis = std::max(0, SDL_JoystickNumAxes(entry.joystick));
    snap.axes.resize(static_cast<std::size_t>(naxis), 0);
    for (int a = 0; a < naxis; ++a) {
        snap.axes[static_cast<std::size_t>(a)] = SDL_JoystickGetAxis(entry.joystick, a);
    }
    return snap;
}

ControllerHintMap JoystickManager::active_hints() const {
    if (active_index_ < 0 || active_index_ >= device_count()) {
        return {};
    }
    return devices_[static_cast<std::size_t>(active_index_)].hints;
}

JoyBinding JoystickManager::active_auto_dpad_left() const {
    if (active_index_ < 0 || active_index_ >= device_count()) {
        return JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Left, 1};
    }
    return devices_[static_cast<std::size_t>(active_index_)].auto_dpad_left;
}

JoyBinding JoystickManager::active_auto_dpad_right() const {
    if (active_index_ < 0 || active_index_ >= device_count()) {
        return JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Right, 1};
    }
    return devices_[static_cast<std::size_t>(active_index_)].auto_dpad_right;
}

JoyProfile JoystickManager::build_default_profile_for_device(int index) const {
    const int target = (index < 0) ? active_index_ : index;
    if (target < 0 || target >= device_count()) {
        return JoyProfile{};
    }
    return devices_[static_cast<std::size_t>(target)].fallback_preset;
}

bool JoystickManager::active_has_rumble() const {
    if (!initialized_ || active_index_ < 0 || active_index_ >= device_count()) {
        return false;
    }
    return devices_[static_cast<std::size_t>(active_index_)].has_rumble;
}

bool JoystickManager::is_active_rumble_enabled() const {
    if (!initialized_ || active_index_ < 0 || active_index_ >= device_count()) {
        return false;
    }
    const DeviceEntry& entry = devices_[static_cast<std::size_t>(active_index_)];
    if (const JoyProfile* saved = config_.find_profile(entry.guid)) {
        return saved->rumble_enabled;
    }
    return true;
}

bool JoystickManager::trigger_rumble(RumbleEvent ev, bool respect_config) {
    if (!initialized_ || active_index_ < 0 || active_index_ >= device_count()) {
        return false;
    }
    const DeviceEntry& entry = devices_[static_cast<std::size_t>(active_index_)];
    if (!entry.joystick || !entry.has_rumble) {
        return false;
    }
    if (respect_config && !is_active_rumble_enabled()) {
        return false;
    }
    const RumbleProfileSpec spec = rumble_spec_for(ev);
    if (spec.duration_ms == 0) {
        return false;
    }
    return SDL_JoystickRumble(entry.joystick, spec.low_freq, spec.high_freq, spec.duration_ms) == 0;
}

void JoystickManager::stop_rumble() {
    if (!initialized_ || active_index_ < 0 || active_index_ >= device_count()) {
        return;
    }
    const DeviceEntry& entry = devices_[static_cast<std::size_t>(active_index_)];
    if (entry.joystick && entry.has_rumble) {
        (void)SDL_JoystickRumble(entry.joystick, 0, 0, 0);
    }
}

EvaluatedJoyActions JoystickManager::poll_active() {
    if (!initialized_ || active_index_ < 0 || active_index_ >= device_count()) {
        evaluator_.reset();
        return {};
    }
    const DeviceEntry& entry = devices_[static_cast<std::size_t>(active_index_)];
    const RawJoystickSnapshot snap = capture_raw_snapshot(active_index_);
    if (const JoyProfile* saved = config_.find_profile(entry.guid)) {
        return evaluator_.evaluate(*saved, snap,
                                   entry.auto_dpad_left, entry.auto_dpad_right,
                                   entry.auto_dpad_up, entry.auto_dpad_down,
                                   entry.auto_axis_up, entry.auto_axis_down);
    }
    if (entry.is_game_controller) {
        return evaluator_.evaluate(entry.fallback_preset, snap,
                                   entry.auto_dpad_left, entry.auto_dpad_right,
                                   entry.auto_dpad_up, entry.auto_dpad_down,
                                   entry.auto_axis_up, entry.auto_axis_down);
    }
    return evaluator_.evaluate(JoyProfile{}, snap,
                               entry.auto_dpad_left, entry.auto_dpad_right,
                               entry.auto_dpad_up, entry.auto_dpad_down,
                               entry.auto_axis_up, entry.auto_axis_down);
}

}  // namespace mappy
