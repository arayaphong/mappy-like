#ifndef MAPPY_REIMPL_SCENES_DEMO_SCRIPT_HPP
#define MAPPY_REIMPL_SCENES_DEMO_SCRIPT_HPP

#include "core/input.hpp"

#include <cstddef>
#include <filesystem>
#include <string>
#include <vector>

namespace mappy {

// The attract demo's lever and button script: each step holds the lever (or presses the button
// once) for a time. The demo is a normal game whose controls come from this script.
class DemoScript {
public:
    struct Step {
        double dur_sec = 0.0;
        int move_x = 0;
        bool action_door = false;
    };

    bool load(const std::filesystem::path& inputs_tsv, std::string& error);
    const std::vector<Step>& steps() const { return steps_; }

private:
    std::vector<Step> steps_;
};

// Plays a DemoScript from its start.
class DemoScriptPlayer {
public:
    void start(const DemoScript* script);
    // The controls for the next step of play; then advance(dt) moves the script on.
    // The lever is the script's now; the button is pressed a step ahead of it, because the press
    // reaches the doors in the same step it is made while the lever shows in Mappy a step later.
    PlayerInput current();
    void advance(double dt_sec);
    // Time to the next change of the controls (or a large value at the end).
    double time_to_next_change() const;

private:
    const DemoScript* script_ = nullptr;
    std::size_t idx_ = 0;
    double step_sec_ = 0.0;
    // The script step whose button press has been given (one press per step).
    std::size_t pressed_idx_ = static_cast<std::size_t>(-1);
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SCENES_DEMO_SCRIPT_HPP
