#include "platform/joystick_config.hpp"

#include <SDL.h>

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iomanip>
#include <sstream>
#include <system_error>

namespace mappy {

namespace {

std::string trim_copy(const std::string& s) {
    std::size_t start = 0;
    while (start < s.size() && std::isspace(static_cast<unsigned char>(s[start])) != 0) {
        ++start;
    }
    std::size_t end = s.size();
    while (end > start && std::isspace(static_cast<unsigned char>(s[end - 1])) != 0) {
        --end;
    }
    return s.substr(start, end - start);
}

std::string to_lower_copy(const std::string& s) {
    std::string out = s;
    for (char& ch : out) {
        ch = static_cast<char>(std::tolower(static_cast<unsigned char>(ch)));
    }
    return out;
}

bool parse_non_negative_index(const std::string& text, int& out) {
    if (text.empty()) {
        return false;
    }
    int value = 0;
    for (char ch : text) {
        if (std::isdigit(static_cast<unsigned char>(ch)) == 0) {
            return false;
        }
        value = value * 10 + (ch - '0');
        if (value > 255) {
            return false;
        }
    }
    out = value;
    return true;
}

}  // namespace

bool JoyBinding::operator==(const JoyBinding& other) const {
    if (kind != other.kind) {
        return false;
    }
    switch (kind) {
        case JoyBindKind::None:
            return true;
        case JoyBindKind::Button:
            return index == other.index;
        case JoyBindKind::Hat:
            return index == other.index && hat_dir == other.hat_dir;
        case JoyBindKind::Axis:
            return index == other.index && axis_sign == other.axis_sign;
    }
    return false;
}

std::vector<JoyAction> JoyProfile::find_conflicts(JoyAction action) const {
    std::vector<JoyAction> conflicts;
    const std::size_t target_idx = static_cast<std::size_t>(action);
    if (target_idx >= kJoyActionCount) {
        return conflicts;
    }
    for (std::size_t other_idx = 0; other_idx < kJoyActionCount; ++other_idx) {
        if (other_idx == target_idx) {
            continue;
        }
        bool shared = false;
        for (int tc = 0; tc < 2 && !shared; ++tc) {
            const JoyBinding& tb = bindings[target_idx][tc];
            if (tb.is_none()) {
                continue;
            }
            for (int oc = 0; oc < 2; ++oc) {
                if (bindings[other_idx][oc] == tb) {
                    shared = true;
                    break;
                }
            }
        }
        if (shared) {
            conflicts.push_back(static_cast<JoyAction>(other_idx));
        }
    }
    return conflicts;
}

void JoyProfile::assign_binding(JoyAction action, int col, const JoyBinding& binding) {
    const std::size_t idx = static_cast<std::size_t>(action);
    if (idx >= kJoyActionCount || (col != 0 && col != 1)) {
        return;
    }
    if (col == 0) {
        bindings[idx][0] = binding;
        if (!binding.is_none() && bindings[idx][1] == binding) {
            bindings[idx][1] = JoyBinding{};
        }
    } else {
        if (!binding.is_none() && bindings[idx][0] == binding) {
            bindings[idx][1] = JoyBinding{};
        } else {
            bindings[idx][1] = binding;
        }
    }
}

KeyboardBindingTable default_keyboard_bindings() {
    KeyboardBindingTable table{};
    const auto set = [&table](JoyAction action, std::size_t col, SDL_Keycode key) {
        table[static_cast<std::size_t>(action)][col].keycode = static_cast<std::int32_t>(key);
    };
    set(JoyAction::P1Left, 0, SDLK_LEFT);
    set(JoyAction::P1Left, 1, SDLK_a);
    set(JoyAction::P1Right, 0, SDLK_RIGHT);
    set(JoyAction::P1Right, 1, SDLK_d);
    set(JoyAction::P1Button, 0, SDLK_SPACE);
    set(JoyAction::P1Button, 1, SDLK_z);
    set(JoyAction::P1Button, 2, SDLK_LCTRL);
    set(JoyAction::Start1, 0, SDLK_1);
    set(JoyAction::Start1, 1, SDLK_RETURN);
    set(JoyAction::Start1, 2, SDLK_KP_ENTER);
    set(JoyAction::Reset, 0, SDLK_r);
    set(JoyAction::NextScene, 0, SDLK_n);
    set(JoyAction::NextScene, 1, SDLK_TAB);
    set(JoyAction::ToggleLoop, 0, SDLK_l);
    set(JoyAction::Quit, 0, SDLK_ESCAPE);
    return table;
}

std::vector<JoyAction> KeyboardConfig::find_conflicts(JoyAction action) const {
    std::vector<JoyAction> conflicts;
    const std::size_t target_idx = static_cast<std::size_t>(action);
    if (target_idx >= kJoyActionCount) {
        return conflicts;
    }
    for (std::size_t other_idx = 0; other_idx < kJoyActionCount; ++other_idx) {
        if (other_idx == target_idx) {
            continue;
        }
        bool shared = false;
        for (std::size_t tc = 0; tc < kKeyboardBindingCount && !shared; ++tc) {
            const KeyBinding& target = bindings[target_idx][tc];
            if (target.is_none()) {
                continue;
            }
            for (std::size_t oc = 0; oc < kKeyboardBindingCount; ++oc) {
                if (bindings[other_idx][oc] == target) {
                    shared = true;
                    break;
                }
            }
        }
        if (shared) {
            conflicts.push_back(static_cast<JoyAction>(other_idx));
        }
    }
    return conflicts;
}

void KeyboardConfig::assign_binding(JoyAction action, int col, const KeyBinding& binding) {
    const std::size_t idx = static_cast<std::size_t>(action);
    if (idx >= kJoyActionCount || col < 0 || static_cast<std::size_t>(col) >= kKeyboardBindingCount) {
        return;
    }
    bindings[idx][static_cast<std::size_t>(col)] = binding;
    if (binding.is_none()) {
        return;
    }
    for (std::size_t other = 0; other < kKeyboardBindingCount; ++other) {
        if (static_cast<int>(other) != col && bindings[idx][other] == binding) {
            bindings[idx][other] = KeyBinding{};
        }
    }
}

const JoyProfile* JoystickConfig::find_profile(const std::string& guid) const {
    const std::string norm = normalize_guid(guid);
    if (norm.empty()) {
        return nullptr;
    }
    for (const JoyProfile& p : profiles) {
        if (normalize_guid(p.guid) == norm) {
            return &p;
        }
    }
    return nullptr;
}

JoyProfile* JoystickConfig::find_profile_mut(const std::string& guid) {
    const std::string norm = normalize_guid(guid);
    if (norm.empty()) {
        return nullptr;
    }
    for (JoyProfile& p : profiles) {
        if (normalize_guid(p.guid) == norm) {
            return &p;
        }
    }
    return nullptr;
}

JoyProfile& JoystickConfig::upsert_profile(const std::string& guid, const std::string& name) {
    const std::string norm = normalize_guid(guid);
    if (JoyProfile* existing = find_profile_mut(norm)) {
        if (!name.empty()) {
            existing->name = name;
        }
        return *existing;
    }
    JoyProfile created;
    created.guid = norm;
    created.name = name;
    created.deadzone = kDefaultDeadzone;
    profiles.push_back(std::move(created));
    return profiles.back();
}

const char* joy_action_key(JoyAction action) {
    switch (action) {
        case JoyAction::P1Left:     return "p1_left";
        case JoyAction::P1Right:    return "p1_right";
        case JoyAction::P1Button:   return "p1_button";
        case JoyAction::Start1:     return "start1";
        case JoyAction::Reset:      return "reset";
        case JoyAction::NextScene:  return "next_scene";
        case JoyAction::ToggleLoop: return "toggle_loop";
        case JoyAction::Quit:       return "quit";
        case JoyAction::Count:      break;
    }
    return "";
}

const char* joy_action_label(JoyAction action) {
    switch (action) {
        case JoyAction::P1Left:     return "เดินซ้าย (Move Left)";
        case JoyAction::P1Right:    return "เดินขวา (Move Right)";
        case JoyAction::P1Button:   return "เปิด/ปิดประตู (Door / OK)";
        case JoyAction::Start1:     return "เริ่มเกม (Start)";
        case JoyAction::Reset:      return "เริ่มฉากใหม่ (Reset: R)";
        case JoyAction::NextScene:  return "ข้ามฉากถัดไป (Next: N)";
        case JoyAction::ToggleLoop: return "สลับวนฉาก (Loop: L)";
        case JoyAction::Quit:       return "ออกจากเกม (Quit: Esc)";
        case JoyAction::Count:      break;
    }
    return "";
}

bool joy_action_is_shortcut(JoyAction action) {
    return action == JoyAction::Reset ||
           action == JoyAction::NextScene ||
           action == JoyAction::ToggleLoop ||
           action == JoyAction::Quit;
}

bool parse_joy_action(const std::string& key, JoyAction& out) {
    const std::string norm = to_lower_copy(trim_copy(key));
    for (std::size_t i = 0; i < kJoyActionCount; ++i) {
        const auto action = static_cast<JoyAction>(i);
        if (norm == joy_action_key(action)) {
            out = action;
            return true;
        }
    }
    return false;
}

std::string normalize_guid(const std::string& guid) {
    return to_lower_copy(trim_copy(guid));
}

double clamp_deadzone(double value) {
    if (!std::isfinite(value)) {
        return kDefaultDeadzone;
    }
    return std::clamp(value, kMinDeadzone, kMaxDeadzone);
}

std::string format_joy_binding(const JoyBinding& binding) {
    switch (binding.kind) {
        case JoyBindKind::None:
            return "none";
        case JoyBindKind::Button:
            return "btn" + std::to_string(binding.index);
        case JoyBindKind::Hat: {
            const char* dir = "up";
            switch (binding.hat_dir) {
                case JoyHatDir::Up:    dir = "up"; break;
                case JoyHatDir::Down:  dir = "down"; break;
                case JoyHatDir::Left:  dir = "left"; break;
                case JoyHatDir::Right: dir = "right"; break;
            }
            return "hat" + std::to_string(binding.index) + ":" + dir;
        }
        case JoyBindKind::Axis:
            return "axis" + std::to_string(binding.index) + ":" + (binding.axis_sign < 0 ? "-" : "+");
    }
    return "none";
}

bool parse_joy_binding(const std::string& token, JoyBinding& out, std::string& error) {
    const std::string norm = to_lower_copy(trim_copy(token));
    if (norm.empty() || norm == "none" || norm == "-") {
        out = JoyBinding{};
        return true;
    }
    if (norm.rfind("btn", 0) == 0) {
        int idx = 0;
        if (!parse_non_negative_index(norm.substr(3), idx)) {
            error = "invalid button binding '" + token + "'";
            return false;
        }
        out = JoyBinding{JoyBindKind::Button, idx, JoyHatDir::Up, 1};
        return true;
    }
    if (norm.rfind("hat", 0) == 0) {
        const std::size_t colon = norm.find(':');
        if (colon == std::string::npos) {
            error = "hat binding requires ':up|down|left|right' in '" + token + "'";
            return false;
        }
        int idx = 0;
        if (!parse_non_negative_index(norm.substr(3, colon - 3), idx)) {
            error = "invalid hat index in '" + token + "'";
            return false;
        }
        const std::string dir_str = norm.substr(colon + 1);
        JoyHatDir dir = JoyHatDir::Up;
        if (dir_str == "up") {
            dir = JoyHatDir::Up;
        } else if (dir_str == "down") {
            dir = JoyHatDir::Down;
        } else if (dir_str == "left") {
            dir = JoyHatDir::Left;
        } else if (dir_str == "right") {
            dir = JoyHatDir::Right;
        } else {
            error = "invalid hat direction '" + dir_str + "' in '" + token + "'";
            return false;
        }
        out = JoyBinding{JoyBindKind::Hat, idx, dir, 1};
        return true;
    }
    if (norm.rfind("axis", 0) == 0) {
        const std::size_t colon = norm.find(':');
        if (colon == std::string::npos) {
            error = "axis binding requires ':+' or ':-' in '" + token + "'";
            return false;
        }
        int idx = 0;
        if (!parse_non_negative_index(norm.substr(4, colon - 4), idx)) {
            error = "invalid axis index in '" + token + "'";
            return false;
        }
        const std::string sign_str = norm.substr(colon + 1);
        int sign = 1;
        if (sign_str == "+") {
            sign = 1;
        } else if (sign_str == "-") {
            sign = -1;
        } else {
            error = "invalid axis direction '" + sign_str + "' in '" + token + "'";
            return false;
        }
        out = JoyBinding{JoyBindKind::Axis, idx, JoyHatDir::Up, sign};
        return true;
    }
    error = "unknown binding token '" + token + "'";
    return false;
}

std::string format_key_binding(const KeyBinding& binding) {
    if (binding.is_none()) {
        return "none";
    }
    const SDL_Keycode key = static_cast<SDL_Keycode>(binding.keycode);
    switch (key) {
        case SDLK_LCTRL: return "LCtrl";
        case SDLK_RCTRL: return "RCtrl";
        case SDLK_RETURN: return "Enter";
        case SDLK_KP_ENTER: return "KPEnter";
        case SDLK_ESCAPE: return "Esc";
        default: break;
    }
    const char* name = SDL_GetKeyName(key);
    if (name != nullptr && name[0] != '\0') {
        return name;
    }
    return "keycode" + std::to_string(binding.keycode);
}

bool parse_key_binding(const std::string& token, KeyBinding& out, std::string& error) {
    const std::string norm = to_lower_copy(trim_copy(token));
    if (norm.empty() || norm == "none" || norm == "-") {
        out = KeyBinding{};
        return true;
    }

    SDL_Keycode key = SDLK_UNKNOWN;
    if (norm == "lctrl" || norm == "left ctrl") key = SDLK_LCTRL;
    else if (norm == "rctrl" || norm == "right ctrl") key = SDLK_RCTRL;
    else if (norm == "enter" || norm == "return") key = SDLK_RETURN;
    else if (norm == "kpenter" || norm == "kp_enter" || norm == "keypad enter") key = SDLK_KP_ENTER;
    else if (norm == "esc" || norm == "escape") key = SDLK_ESCAPE;
    else if (norm == "space" || norm == "spacebar") key = SDLK_SPACE;
    else if (norm.rfind("keycode", 0) == 0) {
        const std::string number = norm.substr(7);
        char* end = nullptr;
        const long value = std::strtol(number.c_str(), &end, 10);
        if (number.empty() || *end != '\0' || value <= 0) {
            error = "invalid keyboard keycode '" + token + "'";
            return false;
        }
        key = static_cast<SDL_Keycode>(value);
    } else {
        key = SDL_GetKeyFromName(trim_copy(token).c_str());
    }
    if (key == SDLK_UNKNOWN) {
        error = "unknown keyboard key '" + token + "'";
        return false;
    }
    out = KeyBinding{static_cast<std::int32_t>(key)};
    return true;
}

std::filesystem::path default_joystick_config_path() {
    if (const char* xdg = std::getenv("XDG_CONFIG_HOME")) {
        if (xdg[0] != '\0') {
            return std::filesystem::path(xdg) / "mappy" / "joystick.ini";
        }
    }
    if (const char* home = std::getenv("HOME")) {
        if (home[0] != '\0') {
            return std::filesystem::path(home) / ".config" / "mappy" / "joystick.ini";
        }
    }
    return std::filesystem::path("joystick.ini");
}

std::filesystem::path resolve_joystick_config_path(const std::filesystem::path& cli_override) {
    if (!cli_override.empty()) {
        return cli_override;
    }
    return default_joystick_config_path();
}

std::string serialize_joystick_config(const JoystickConfig& cfg) {
    std::ostringstream out;
    out << "version = " << cfg.version << "\n";
    out << "preferred_guid = " << normalize_guid(cfg.preferred_guid) << "\n";
    out << "\n[keyboard]\n";
    for (std::size_t i = 0; i < kJoyActionCount; ++i) {
        const auto action = static_cast<JoyAction>(i);
        out << joy_action_key(action) << " = ";
        for (std::size_t col = 0; col < kKeyboardBindingCount; ++col) {
            if (col > 0) {
                out << ", ";
            }
            out << format_key_binding(cfg.keyboard.bindings[i][col]);
        }
        out << "\n";
    }
    for (const JoyProfile& profile : cfg.profiles) {
        out << "\n[profile." << normalize_guid(profile.guid) << "]\n";
        out << "name = " << profile.name << "\n";
        out << std::fixed << std::setprecision(2)
            << "deadzone = " << clamp_deadzone(profile.deadzone) << "\n";
        out << "rumble = " << (profile.rumble_enabled ? "on" : "off") << "\n";
        for (std::size_t i = 0; i < kJoyActionCount; ++i) {
            const auto action = static_cast<JoyAction>(i);
            out << joy_action_key(action) << " = "
                << format_joy_binding(profile.bindings[i][0]) << ", "
                << format_joy_binding(profile.bindings[i][1]) << "\n";
        }
    }
    return out.str();
}

bool parse_joystick_config(const std::string& text, JoystickConfig& out, std::string& error) {
    JoystickConfig parsed;
    parsed.version = 1;
    std::istringstream iss(text);
    std::string raw_line;
    std::size_t line_no = 0;
    JoyProfile* current_profile = nullptr;
    bool in_global = true;
    bool in_keyboard = false;

    while (std::getline(iss, raw_line)) {
        ++line_no;
        if (!raw_line.empty() && raw_line.back() == '\r') {
            raw_line.pop_back();
        }
        const std::string trimmed = trim_copy(raw_line);
        if (trimmed.empty() || trimmed[0] == '#' || trimmed[0] == ';') {
            continue;
        }
        if (trimmed.front() == '[') {
            if (trimmed.back() != ']') {
                error = "line " + std::to_string(line_no) + ": unterminated section header";
                return false;
            }
            const std::string section = trim_copy(trimmed.substr(1, trimmed.size() - 2));
            if (section == "keyboard") {
                in_global = false;
                in_keyboard = true;
                current_profile = nullptr;
                continue;
            }
            const std::string prefix = "profile.";
            if (section.rfind(prefix, 0) != 0) {
                error = "line " + std::to_string(line_no) + ": unknown section '" + section + "'";
                return false;
            }
            const std::string guid = normalize_guid(section.substr(prefix.size()));
            if (guid.empty()) {
                error = "line " + std::to_string(line_no) + ": empty profile GUID";
                return false;
            }
            in_global = false;
            in_keyboard = false;
            current_profile = &parsed.upsert_profile(guid, "");
            continue;
        }

        const std::size_t eq = trimmed.find('=');
        if (eq == std::string::npos) {
            error = "line " + std::to_string(line_no) + ": expected 'key = value'";
            return false;
        }
        const std::string key = to_lower_copy(trim_copy(trimmed.substr(0, eq)));
        const std::string val = trim_copy(trimmed.substr(eq + 1));

        if (in_global) {
            if (key == "version") {
                char* end = nullptr;
                const long v = std::strtol(val.c_str(), &end, 10);
                if (val.empty() || *end != '\0' || v < 1) {
                    error = "line " + std::to_string(line_no) + ": invalid version '" + val + "'";
                    return false;
                }
                parsed.version = static_cast<int>(v);
            } else if (key == "preferred_guid") {
                parsed.preferred_guid = normalize_guid(val);
            } else {
                error = "line " + std::to_string(line_no) + ": unknown global key '" + key + "'";
                return false;
            }
            continue;
        }

        if (in_keyboard) {
            JoyAction action = JoyAction::P1Left;
            if (!parse_joy_action(key, action)) {
                error = "line " + std::to_string(line_no) + ": unknown keyboard action '" + key + "'";
                return false;
            }
            std::array<KeyBinding, kKeyboardBindingCount> bindings{};
            std::size_t start = 0;
            std::size_t count = 0;
            while (start <= val.size()) {
                if (count >= kKeyboardBindingCount) {
                    error = "line " + std::to_string(line_no) + ": expected at most 3 keyboard bindings for '" + key + "'";
                    return false;
                }
                const std::size_t comma = val.find(',', start);
                const std::string token = val.substr(start, comma == std::string::npos ? comma : comma - start);
                std::string bind_err;
                if (!parse_key_binding(token, bindings[count], bind_err)) {
                    error = "line " + std::to_string(line_no) + ": " + bind_err;
                    return false;
                }
                ++count;
                if (comma == std::string::npos) {
                    break;
                }
                start = comma + 1;
            }
            parsed.keyboard.bindings[static_cast<std::size_t>(action)] = bindings;
            continue;
        }

        if (!current_profile) {
            error = "line " + std::to_string(line_no) + ": internal parser state error";
            return false;
        }
        if (key == "name") {
            // Preserve the trimmed device name verbatim (names can contain '#').
            current_profile->name = val;
        } else if (key == "deadzone") {
            char* end = nullptr;
            const double dz = std::strtod(val.c_str(), &end);
            if (val.empty() || *end != '\0' || !std::isfinite(dz)) {
                error = "line " + std::to_string(line_no) + ": invalid deadzone '" + val + "'";
                return false;
            }
            current_profile->deadzone = clamp_deadzone(dz);
        } else if (key == "rumble") {
            const std::string lv = to_lower_copy(val);
            if (lv == "on" || lv == "true" || lv == "1") {
                current_profile->rumble_enabled = true;
            } else if (lv == "off" || lv == "false" || lv == "0") {
                current_profile->rumble_enabled = false;
            } else {
                error = "line " + std::to_string(line_no) + ": invalid rumble value '" + val + "'";
                return false;
            }
        } else if (key == "coin1" || key == "start2") {
            // Silently ignore legacy coin1/start2 entries from older joystick.ini files.
        } else {
            JoyAction action = JoyAction::P1Left;
            if (!parse_joy_action(key, action)) {
                error = "line " + std::to_string(line_no) + ": unknown action key '" + key + "'";
                return false;
            }
            const std::size_t comma = val.find(',');
            std::string first_tok = (comma == std::string::npos) ? val : val.substr(0, comma);
            std::string second_tok = (comma == std::string::npos) ? "" : val.substr(comma + 1);
            if (second_tok.find(',') != std::string::npos) {
                error = "line " + std::to_string(line_no) + ": expected at most 2 bindings for '" + key + "'";
                return false;
            }
            JoyBinding b0;
            JoyBinding b1;
            std::string bind_err;
            if (!parse_joy_binding(first_tok, b0, bind_err)) {
                error = "line " + std::to_string(line_no) + ": " + bind_err;
                return false;
            }
            if (comma != std::string::npos && !parse_joy_binding(second_tok, b1, bind_err)) {
                error = "line " + std::to_string(line_no) + ": " + bind_err;
                return false;
            }
            current_profile->bindings[static_cast<std::size_t>(action)][0] = b0;
            current_profile->bindings[static_cast<std::size_t>(action)][1] = b1;
        }
    }

    out = std::move(parsed);
    return true;
}

bool load_joystick_config_file(const std::filesystem::path& path,
                               JoystickConfig& out,
                               bool& file_existed,
                               std::string& error) {
    std::error_code ec;
    if (!std::filesystem::exists(path, ec)) {
        file_existed = false;
        out = JoystickConfig{};
        return true;
    }
    file_existed = true;
    std::ifstream in(path);
    if (!in) {
        error = "cannot open joystick config: " + path.string();
        return false;
    }
    std::ostringstream buffer;
    buffer << in.rdbuf();
    std::string parse_err;
    if (!parse_joystick_config(buffer.str(), out, parse_err)) {
        error = path.string() + ": " + parse_err;
        return false;
    }
    return true;
}

bool save_joystick_config_atomic(const std::filesystem::path& path,
                                 const JoystickConfig& cfg,
                                 std::string& error) {
    if (path.empty()) {
        error = "joystick config path is empty";
        return false;
    }
    std::error_code ec;
    const std::filesystem::path parent = path.parent_path();
    if (!parent.empty() && !std::filesystem::exists(parent, ec)) {
        if (!std::filesystem::create_directories(parent, ec) && ec) {
            error = "cannot create config directory '" + parent.string() + "': " + ec.message();
            return false;
        }
    }
    const std::filesystem::path tmp_path(path.string() + ".tmp");
    {
        std::ofstream out(tmp_path, std::ios::out | std::ios::trunc | std::ios::binary);
        if (!out) {
            error = "cannot write temporary config file: " + tmp_path.string();
            return false;
        }
        const std::string data = serialize_joystick_config(cfg);
        out.write(data.data(), static_cast<std::streamsize>(data.size()));
        out.flush();
        if (!out.good()) {
            out.close();
            std::filesystem::remove(tmp_path, ec);
            error = "failed writing temporary config file: " + tmp_path.string();
            return false;
        }
    }
    std::filesystem::rename(tmp_path, path, ec);
    if (ec) {
        std::error_code rm_ec;
        std::filesystem::remove(tmp_path, rm_ec);
        error = "failed replacing config file '" + path.string() + "': " + ec.message();
        return false;
    }
    return true;
}

}  // namespace mappy
