#ifndef MAPPY_REIMPL_APP_INPUT_SCRIPT_HPP
#define MAPPY_REIMPL_APP_INPUT_SCRIPT_HPP

#include "core/control_events.hpp"

#include <cstddef>
#include <cstdint>
#include <filesystem>
#include <string>
#include <vector>

namespace mappy {

// Timed script of button press/release transitions loaded from `--input <path>`.
class InputScript {
public:
    enum class Button {
        Coin1,
        Coin2,
        Service1,
        Start1,
        Start2,
        P1Left,
        P1Right,
        P1Button,
        P2Left,
        P2Right,
        P2Button,
    };

    struct Event {
        uint64_t step_index = 0;
        std::size_t order = 0;
        Button button = Button::Coin1;
        bool pressed = false;
    };

    bool load(const std::filesystem::path& path, std::string& error);
    void reset();
    ControlStepEvents step_events(uint64_t step_index);
    // The switches as the events so far leave them.
    const ControlState& held() const { return held_; }

private:
    std::vector<Event> events_;
    std::size_t cursor_ = 0;
    ControlState held_{};
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_APP_INPUT_SCRIPT_HPP
