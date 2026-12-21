#ifndef MAPPY_REIMPL_PLATFORM_JOYSTICK_INPUT_HPP
#define MAPPY_REIMPL_PLATFORM_JOYSTICK_INPUT_HPP

#include "core/control_events.hpp"
#include "core/rumble_events.hpp"
#include "platform/joystick_config.hpp"

#include <SDL.h>

#include <array>
#include <cstdint>
#include <string>
#include <unordered_map>
#include <vector>

namespace mappy {

struct WindowShortcutState {
    bool reset = false;
    bool next_scene = false;
    bool toggle_loop = false;
    bool quit = false;
};

struct EvaluatedJoyActions {
    std::array<bool, kJoyActionCount> active{};
    ControlState controls{};
    WindowShortcutState shortcuts{};
    bool menu_up = false;
    bool menu_down = false;
};

struct RawJoystickSnapshot {
    bool connected = false;
    int instance_id = -1;
    std::string guid;
    std::string name;
    bool is_game_controller = false;
    bool has_rumble = false;
    std::vector<bool> buttons;
    std::vector<uint8_t> hats;
    std::vector<int16_t> axes;
};

using ControllerHintMap = std::unordered_map<std::string, std::string>;

std::string format_joy_binding_display(const JoyBinding& binding, const ControllerHintMap& hints);

// Evaluates a JoyProfile against raw device state using deadzone + release hysteresis.
// D-pad Left/Right also work automatically unless explicitly bound to another action.
class JoyProfileEvaluator {
public:
    void reset();
    EvaluatedJoyActions evaluate(
        const JoyProfile& profile,
        const RawJoystickSnapshot& snap,
        const JoyBinding& auto_dpad_left = JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Left, 1},
        const JoyBinding& auto_dpad_right = JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Right, 1},
        const JoyBinding& auto_dpad_up = JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Up, 1},
        const JoyBinding& auto_dpad_down = JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Down, 1},
        const JoyBinding& auto_axis_up = JoyBinding{JoyBindKind::Axis, 1, JoyHatDir::Up, -1},
        const JoyBinding& auto_axis_down = JoyBinding{JoyBindKind::Axis, 1, JoyHatDir::Up, 1});

private:
    std::array<std::array<bool, 2>, kJoyActionCount> latch_{};
    bool menu_axis_up_latch_ = false;
    bool menu_axis_down_latch_ = false;
};

// Captures the next fresh button/hat/axis activation relative to the resting baseline.
// Prevents analog triggers resting at -32768 from auto-binding and guards against held
// controls carried over from a preceding wizard step.
class JoyInputCapturer {
public:
    void begin(const JoyBinding& wait_release_of = JoyBinding{});
    void cancel();
    bool is_active() const { return active_; }
    bool is_armed() const { return armed_; }

    bool poll(const RawJoystickSnapshot& snap, double deadzone, JoyBinding& out);

private:
    bool active_ = false;
    bool armed_ = false;
    JoyBinding wait_release_{};
    std::vector<int16_t> rest_axes_;
};

// Manages SDL2 joystick/controller handles, hotplug events, hints, and presets.
class JoystickManager {
public:
    JoystickManager() = default;
    ~JoystickManager();

    JoystickManager(const JoystickManager&) = delete;
    JoystickManager& operator=(const JoystickManager&) = delete;

    bool init(const JoystickConfig& cfg, std::string& warning_out);
    void shutdown();

    void set_config(const JoystickConfig& cfg);
    // Returns true if the connected device list or active device changed.
    bool handle_sdl_event(const SDL_Event& ev);

    int device_count() const { return static_cast<int>(devices_.size()); }
    int active_device_index() const { return active_index_; }
    bool select_device_index(int index);

    std::vector<RawJoystickSnapshot> capture_all_snapshots() const;
    RawJoystickSnapshot capture_raw_snapshot(int index = -1) const;
    ControllerHintMap active_hints() const;
    JoyBinding active_auto_dpad_left() const;
    JoyBinding active_auto_dpad_right() const;
    JoyProfile build_default_profile_for_device(int index = -1) const;

    bool active_has_rumble() const;
    bool is_active_rumble_enabled() const;
    bool trigger_rumble(RumbleEvent ev, bool respect_config = true);
    void stop_rumble();

    EvaluatedJoyActions poll_active();

private:
    struct DeviceEntry {
        SDL_Joystick* joystick = nullptr;
        SDL_GameController* controller = nullptr;
        SDL_JoystickID instance_id = -1;
        std::string guid;
        std::string name;
        bool is_game_controller = false;
        bool has_rumble = false;
        JoyBinding auto_dpad_left{JoyBindKind::Hat, 0, JoyHatDir::Left, 1};
        JoyBinding auto_dpad_right{JoyBindKind::Hat, 0, JoyHatDir::Right, 1};
        JoyBinding auto_dpad_up{JoyBindKind::Hat, 0, JoyHatDir::Up, 1};
        JoyBinding auto_dpad_down{JoyBindKind::Hat, 0, JoyHatDir::Down, 1};
        JoyBinding auto_axis_up{JoyBindKind::Axis, 1, JoyHatDir::Up, -1};
        JoyBinding auto_axis_down{JoyBindKind::Axis, 1, JoyHatDir::Up, 1};
        ControllerHintMap hints;
        JoyProfile fallback_preset;
    };

    void open_device_at(int sdl_index);
    void close_device_by_instance(SDL_JoystickID instance_id);
    void close_all();
    void choose_preferred_device();
    ControllerHintMap build_hints_for(const DeviceEntry& entry) const;
    JoyProfile build_preset_for(const DeviceEntry& entry) const;

    bool initialized_ = false;
    bool owned_subsystem_ = false;
    JoystickConfig config_;
    std::vector<DeviceEntry> devices_;
    int active_index_ = -1;
    JoyProfileEvaluator evaluator_;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_PLATFORM_JOYSTICK_INPUT_HPP
