#ifndef MAPPY_REIMPL_PLATFORM_JOYSTICK_CONFIG_HPP
#define MAPPY_REIMPL_PLATFORM_JOYSTICK_CONFIG_HPP

#include <array>
#include <cstddef>
#include <cstdint>
#include <filesystem>
#include <string>
#include <vector>

namespace mappy {

enum class JoyAction : int {
    P1Left = 0,
    P1Right,
    P1Button,
    Start1,
    Reset,
    NextScene,
    ToggleLoop,
    Quit,
    Count
};

constexpr std::size_t kJoyActionCount = static_cast<std::size_t>(JoyAction::Count);
constexpr double kMinDeadzone = 0.10;
constexpr double kMaxDeadzone = 0.90;
constexpr double kDefaultDeadzone = 0.30;

enum class JoyBindKind {
    None,
    Button,
    Hat,
    Axis
};

enum class JoyHatDir {
    Up,
    Down,
    Left,
    Right
};

struct JoyBinding {
    JoyBindKind kind = JoyBindKind::None;
    int index = 0;
    JoyHatDir hat_dir = JoyHatDir::Up;
    int axis_sign = 1;  // +1 or -1

    bool is_none() const { return kind == JoyBindKind::None; }

    bool operator==(const JoyBinding& other) const;
    bool operator!=(const JoyBinding& other) const { return !(*this == other); }
};

struct JoyProfile {
    std::string guid;
    std::string name;
    double deadzone = kDefaultDeadzone;
    bool rumble_enabled = true;
    // Column 0 = Primary binding, Column 1 = Secondary binding.
    std::array<std::array<JoyBinding, 2>, kJoyActionCount> bindings{};

    std::vector<JoyAction> find_conflicts(JoyAction action) const;
    void assign_binding(JoyAction action, int col, const JoyBinding& binding);
};

inline constexpr std::size_t kKeyboardBindingCount = 3;

struct KeyBinding {
    std::int32_t keycode = 0;

    bool is_none() const { return keycode == 0; }
    bool operator==(const KeyBinding& other) const { return keycode == other.keycode; }
};

using KeyboardBindingTable =
    std::array<std::array<KeyBinding, kKeyboardBindingCount>, kJoyActionCount>;

KeyboardBindingTable default_keyboard_bindings();

struct KeyboardConfig {
    KeyboardBindingTable bindings = default_keyboard_bindings();

    std::vector<JoyAction> find_conflicts(JoyAction action) const;
    void assign_binding(JoyAction action, int col, const KeyBinding& binding);
};

struct JoystickConfig {
    int version = 1;
    std::string preferred_guid;
    KeyboardConfig keyboard;
    std::vector<JoyProfile> profiles;

    const JoyProfile* find_profile(const std::string& guid) const;
    JoyProfile* find_profile_mut(const std::string& guid);
    JoyProfile& upsert_profile(const std::string& guid, const std::string& name);
};

const char* joy_action_key(JoyAction action);
const char* joy_action_label(JoyAction action);
bool joy_action_is_shortcut(JoyAction action);
bool parse_joy_action(const std::string& key, JoyAction& out);

std::string normalize_guid(const std::string& guid);
double clamp_deadzone(double value);

std::string format_joy_binding(const JoyBinding& binding);
bool parse_joy_binding(const std::string& token, JoyBinding& out, std::string& error);
std::string format_key_binding(const KeyBinding& binding);
bool parse_key_binding(const std::string& token, KeyBinding& out, std::string& error);

std::filesystem::path default_joystick_config_path();
std::filesystem::path resolve_joystick_config_path(const std::filesystem::path& cli_override);

std::string serialize_joystick_config(const JoystickConfig& cfg);
bool parse_joystick_config(const std::string& text, JoystickConfig& out, std::string& error);

bool load_joystick_config_file(const std::filesystem::path& path,
                               JoystickConfig& out,
                               bool& file_existed,
                               std::string& error);
bool save_joystick_config_atomic(const std::filesystem::path& path,
                                 const JoystickConfig& cfg,
                                 std::string& error);

}  // namespace mappy

#endif  // MAPPY_REIMPL_PLATFORM_JOYSTICK_CONFIG_HPP
