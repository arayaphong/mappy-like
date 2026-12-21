#ifndef MAPPY_REIMPL_PLATFORM_KEYBOARD_INPUT_HPP
#define MAPPY_REIMPL_PLATFORM_KEYBOARD_INPUT_HPP

#include "core/control_events.hpp"
#include "platform/joystick_config.hpp"
#include "platform/joystick_input.hpp"

#include <SDL.h>

#include <cstdint>
#include <set>

namespace mappy {

struct EvaluatedKeyboardActions {
    ControlState controls{};
    WindowShortcutState shortcuts{};
    bool menu_up = false;
    bool menu_down = false;
};

class KeyboardInput {
public:
    explicit KeyboardInput(const KeyboardConfig& config = KeyboardConfig{});

    void set_config(const KeyboardConfig& config);
    void clear();
    void handle_key(SDL_Keycode key, bool down);
    EvaluatedKeyboardActions evaluate() const;

private:
    KeyboardConfig config_;
    std::set<std::int32_t> pressed_keys_;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_PLATFORM_KEYBOARD_INPUT_HPP
