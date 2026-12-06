#include "scenes/demo_script.hpp"

#include "core/constants.hpp"

#include <algorithm>
#include <fstream>
#include <sstream>

namespace mappy {

bool DemoScript::load(const std::filesystem::path& inputs_tsv, std::string& error) {
    std::ifstream in(inputs_tsv);
    if (!in) {
        error = "Failed to open demo play script: " + inputs_tsv.string();
        return false;
    }
    steps_.clear();
    std::string line;
    while (std::getline(in, line)) {
        if (line.empty() || line[0] == '#') {
            continue;
        }
        std::istringstream ss(line);
        std::string tag;
        double dur_sec = 0.0;
        int move_x = 0;
        int action_door = 0;
        if (!(ss >> tag >> dur_sec >> move_x >> action_door) || tag != "STEP") {
            error = "Malformed line in " + inputs_tsv.string() + ": " + line;
            return false;
        }
        steps_.push_back(Step{dur_sec, move_x, action_door != 0});
    }
    if (steps_.empty()) {
        error = "No STEP entries loaded from " + inputs_tsv.string();
        return false;
    }
    return true;
}

void DemoScriptPlayer::start(const DemoScript* script) {
    script_ = script;
    idx_ = 0;
    step_sec_ = 0.0;
    pressed_idx_ = static_cast<std::size_t>(-1);
}

PlayerInput DemoScriptPlayer::current() {
    if (script_ == nullptr || idx_ >= script_->steps().size()) {
        return PlayerInput{0, false};
    }
    const auto& steps = script_->steps();
    // The step that holds a step from now.
    std::size_t ahead = idx_;
    double ahead_sec = step_sec_ + kSimStepSec;
    while (ahead < steps.size() && ahead_sec + kTimeEpsilon >= steps[ahead].dur_sec) {
        ahead_sec -= steps[ahead].dur_sec;
        ++ahead;
    }
    bool door_pulse = false;
    if (ahead < steps.size() && steps[ahead].action_door && pressed_idx_ != ahead) {
        pressed_idx_ = ahead;
        door_pulse = true;
    }
    return PlayerInput{steps[idx_].move_x, door_pulse};
}

void DemoScriptPlayer::advance(double dt_sec) {
    if (script_ == nullptr) {
        return;
    }
    const auto& steps = script_->steps();
    step_sec_ += dt_sec;
    while (idx_ < steps.size() && step_sec_ + kTimeEpsilon >= steps[idx_].dur_sec) {
        step_sec_ = std::max(0.0, step_sec_ - steps[idx_].dur_sec);
        ++idx_;
    }
}

double DemoScriptPlayer::time_to_next_change() const {
    if (script_ == nullptr || idx_ >= script_->steps().size()) {
        return 1e9;
    }
    return std::max(0.0, script_->steps()[idx_].dur_sec - step_sec_);
}

}  // namespace mappy
