#include "platform/keyboard_input.hpp"

namespace mappy {

KeyboardInput::KeyboardInput(const KeyboardConfig& config) : config_(config) {}

void KeyboardInput::set_config(const KeyboardConfig& config) {
    config_ = config;
    clear();
}

void KeyboardInput::clear() {
    pressed_keys_.clear();
}

void KeyboardInput::handle_key(SDL_Keycode key, bool down) {
    if (down) {
        pressed_keys_.insert(static_cast<std::int32_t>(key));
    } else {
        pressed_keys_.erase(static_cast<std::int32_t>(key));
    }
}

EvaluatedKeyboardActions KeyboardInput::evaluate() const {
    EvaluatedKeyboardActions out;
    for (std::size_t i = 0; i < kJoyActionCount; ++i) {
        const auto action = static_cast<JoyAction>(i);
        bool active = false;
        for (const KeyBinding& binding : config_.bindings[i]) {
            if (!binding.is_none() && pressed_keys_.count(binding.keycode) != 0) {
                active = true;
                break;
            }
        }
        if (!active) {
            continue;
        }
        switch (action) {
            case JoyAction::P1Left: out.controls.p1_left = true; break;
            case JoyAction::P1Right: out.controls.p1_right = true; break;
            case JoyAction::P1Button: out.controls.p1_button = true; break;
            case JoyAction::Start1: out.controls.start1 = true; break;
            case JoyAction::Reset: out.shortcuts.reset = true; break;
            case JoyAction::NextScene: out.shortcuts.next_scene = true; break;
            case JoyAction::ToggleLoop: out.shortcuts.toggle_loop = true; break;
            case JoyAction::Quit: out.shortcuts.quit = true; break;
            case JoyAction::Count: break;
        }
    }
    return out;
}

}  // namespace mappy
