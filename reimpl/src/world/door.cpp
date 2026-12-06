#include "world/door.hpp"

#include "core/constants.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace mappy {

namespace {
// Power-door color cycle: 8 steps [cyan, cyan, red, red, gold, pink, pink, gold] advancing every kFlashStepSec.
constexpr std::array<int, 8> kPowerDoorColorCycle = {1, 1, 2, 2, 3, 4, 4, 3};
constexpr double kFlashStepSec = 3.0 * kSimStepSec;
constexpr double kSwingLeadSec = 1.0 * kSimStepSec;
constexpr double kSwingStepSec = 3.0 * kSimStepSec;
constexpr double kMicrowaveFireSec = 8.0 * kSimStepSec;
constexpr double kMicrowaveSfxSec = 10.0 * kSimStepSec;

// Swing progress 0..3 after sec seconds of moving: a short lead to step 1, then one step every kSwingStepSec.
double swing_progress(double sec) {
    if (sec <= 0.0) {
        return 0.0;
    }
    if (sec <= kSwingLeadSec) {
        return sec / kSwingLeadSec;
    }
    return std::min(3.0, 1.0 + (sec - kSwingLeadSec) / kSwingStepSec);
}
}  // namespace

Door::Door(double wx, double uy, bool is_power, bool opens_right)
    : wx_(wx), uy_(uy), is_power_(is_power), opens_right_(opens_right) {}

void Door::enable_flashing(bool enabled, int initial_step) {
    if (enabled && !flashing_) {
        flashing_ = true;
        flash_sec_ = 0.0;
        flash_initial_step_ = ((initial_step % 8) + 8) % 8;
        closed_color_idx_ = kPowerDoorColorCycle[static_cast<std::size_t>(flash_initial_step_)];
    } else if (!enabled) {
        flashing_ = false;
    }
}

void Door::update_flash(double dt_sec) {
    if (!is_power_ || !flashing_ || dt_sec <= 0.0) {
        return;
    }
    flash_sec_ += dt_sec;
    const int idx = (static_cast<int>(std::floor(flash_sec_ / kFlashStepSec + 1e-6)) + flash_initial_step_) % 8;
    closed_color_idx_ = kPowerDoorColorCycle[static_cast<std::size_t>(idx)];
}

bool Door::open() {
    if (opening_ || closing_ || progress_ > 0.0) {
        return false;
    }
    opening_ = true;
    open_sec_ = 0.0;
    mappy_request_ = false;
    return true;
}

bool Door::open_without_beam() {
    if (!open()) {
        return false;
    }
    emitted_microwave_ = true;
    emitted_microwave_sfx_ = true;
    return true;
}

bool Door::close() {
    if (!is_open()) {
        return false;
    }
    opening_ = false;
    closing_ = true;
    close_sec_ = 0.0;
    mappy_request_ = false;
    if (fired_microwave_) {
        is_power_ = false;
    }
    return true;
}

Door::UpdateEvents Door::update(double dt_sec) {
    UpdateEvents ev;
    if (dt_sec <= 0.0) {
        return ev;
    }
    if (closing_) {
        close_sec_ += dt_sec;
        progress_ = 3.0 - swing_progress(close_sec_);
        if (progress_ <= kTimeEpsilon) {
            // Shut: the next open() swings it again from the start.
            progress_ = 0.0;
            closing_ = false;
            open_sec_ = 0.0;
            emitted_slam_ = false;
            if (is_power_) {
                emitted_microwave_ = false;
                emitted_microwave_sfx_ = false;
            }
        }
        return ev;
    }
    if (!opening_) {
        return ev;
    }

    open_sec_ += dt_sec;
    progress_ = swing_progress(open_sec_);

    if (!is_power_ && !emitted_slam_ && open_sec_ + kTimeEpsilon >= kSwingLeadSec) {
        emitted_slam_ = true;
        ev.slammed = true;
    }
    if (is_power_ && !emitted_microwave_ && open_sec_ + kTimeEpsilon >= kMicrowaveFireSec) {
        emitted_microwave_ = true;
        fired_microwave_ = true;
        ev.fire_microwave = true;
    }
    if (is_power_ && !emitted_microwave_sfx_ && open_sec_ + kTimeEpsilon >= kMicrowaveSfxSec) {
        emitted_microwave_sfx_ = true;
        ev.microwave_sfx = true;
    }

    return ev;
}

bool Door::is_near_actor(double actor_wx, double actor_uy) const {
    const double floor_uy = uy_ + 8.0;
    return std::abs(actor_uy - floor_uy) < 6.0 && std::abs(actor_wx - wx_) <= 24.0;
}

void Door::emit_draw(FrameDrawList& out, const Camera& cam) const {
    const double sx = cam.world_to_screen_x(wx_);
    if (sx + 24.0 <= 0.0 || sx >= kRefW) {
        return;
    }
    DoorDrawCmd cmd;
    cmd.rel_x = sx / kRefW;
    cmd.rel_y = Camera::to_rel_y(uy_);
    // The door is drawn only at its swing steps: it holds each step until the next one.
    cmd.progress = closing_ ? std::ceil(progress_ - kTimeEpsilon) : std::floor(progress_ + kTimeEpsilon);
    cmd.is_power = is_power_;
    cmd.opens_right = opens_right_;
    cmd.closed_color_idx = closed_color_idx_;
    out.bg_doors.push_back(cmd);
}

}  // namespace mappy
