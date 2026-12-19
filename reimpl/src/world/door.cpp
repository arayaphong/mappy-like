#include "world/door.hpp"

#include "core/constants.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace mappy {

namespace {
// Power-door color cycle: 8 steps [cyan, cyan, red, red, gold, pink, pink, gold] advancing one step on each door beat.
constexpr std::array<int, 8> kPowerDoorColorCycle = {1, 1, 2, 2, 3, 4, 4, 3};
constexpr long kLeafColorCycleOffset = 6;
constexpr double kMicrowaveSfxLagSec = 1.0 * kSimStepSec;
const DoorTimer kDefaultDoorTimer{};
}  // namespace

void ChimneyTimer::reset() {
    cooldown_steps_ = 17;
    window_steps_ = kReleaseWindowSteps;
    steps_ = 0;
    carry_sec_ = 0.0;
}

void ChimneyTimer::advance(double dt_sec) {
    carry_sec_ += dt_sec;
    while (carry_sec_ + kTimeEpsilon >= kSimStepSec) {
        carry_sec_ -= kSimStepSec;
        if (cooldown_steps_ > 0) {
            --cooldown_steps_;
            if (cooldown_steps_ == 0) {
                window_steps_ = kReleaseWindowSteps;
            }
        } else if (--window_steps_ <= 0) {
            cooldown_steps_ = kCooldownSteps;
            window_steps_ = kReleaseWindowSteps;
        }
        ++steps_;
    }
}

void ChimneyTimer::restart_cooldown() {
    cooldown_steps_ = 1;
    window_steps_ = kReleaseWindowSteps;
}

bool ChimneyTimer::try_take_release_beat() {
    if (cooldown_steps_ > 0) {
        return false;
    }
    cooldown_steps_ = kCooldownSteps;
    window_steps_ = kReleaseWindowSteps;
    return true;
}

void DoorTimer::reset() {
    steps_until_beat_ = kBeatIntervalSteps;
    running_ = false;
    beats_ = 0;
    carry_sec_ = 0.0;
    saved_steps_before_beat_ = -1;
    beat_this_step_ = false;
    beat_last_step_ = false;
}

void DoorTimer::advance(double dt_sec) {
    carry_sec_ += dt_sec;
    while (carry_sec_ + kTimeEpsilon >= kSimStepSec) {
        carry_sec_ -= kSimStepSec;
        --steps_until_beat_;
        beat_last_step_ = beat_this_step_;
        beat_this_step_ = false;
        saved_steps_before_beat_ = -1;
        if (running_ && steps_until_beat_ == 0) {
            saved_steps_before_beat_ = 0;
            beat_this_step_ = true;
            steps_until_beat_ = kBeatIntervalSteps;
            ++beats_;
        } else if (steps_until_beat_ < 0) {
            steps_until_beat_ += kIdleCycleSteps;
        }
    }
}

void DoorTimer::set_running(bool running) {
    if (!running && running_ && beat_this_step_) {
        steps_until_beat_ = saved_steps_before_beat_;
        beat_this_step_ = false;
        --beats_;
    }
    saved_steps_before_beat_ = -1;
    running_ = running;
}

bool DoorTimer::start_with_this_step() {
    running_ = true;
    if (steps_until_beat_ == 0) {
        saved_steps_before_beat_ = 0;
        beat_this_step_ = true;
        steps_until_beat_ = kBeatIntervalSteps;
        ++beats_;
        return true;
    }
    return false;
}

Door::Door(double wx, double uy, bool is_power, bool opens_right, const DoorTimer* timer)
    : wx_(wx),
      uy_(uy),
      is_power_(is_power),
      was_power_(is_power),
      opens_right_(opens_right),
      timer_(timer != nullptr ? timer : &kDefaultDoorTimer) {}

void Door::enable_flashing(bool enabled) {
    if (enabled && !flashing_) {
        flashing_ = true;
        flash_start_beats_ = timer_->beats();
    } else if (!enabled) {
        flashing_ = false;
    }
}

void Door::update_flash(double dt_sec) {
    if (!is_power_ || !flashing_ || dt_sec <= 0.0 || timer_->beats() == flash_start_beats_) {
        return;
    }
    const int idx = static_cast<int>(timer_->beats() % static_cast<long>(kPowerDoorColorCycle.size()));
    closed_color_idx_ = kPowerDoorColorCycle[static_cast<std::size_t>(idx)];
}

void Door::show_beat_color() {
    if (is_power_ && flashing_) {
        const int idx = static_cast<int>(timer_->beats() % static_cast<long>(kPowerDoorColorCycle.size()));
        closed_color_idx_ = kPowerDoorColorCycle[static_cast<std::size_t>(idx)];
    }
}

void Door::refresh_flash_color() {
    if (is_power_ && flashing_ && timer_->beats() != flash_start_beats_) {
        const int idx = static_cast<int>(timer_->beats() % static_cast<long>(kPowerDoorColorCycle.size()));
        closed_color_idx_ = kPowerDoorColorCycle[static_cast<std::size_t>(idx)];
    }
}

bool Door::open() {
    if (opening_ || closing_ || progress_ > 0.0) {
        return false;
    }
    opening_ = true;
    open_sec_ = 0.0;
    microwave_due_ = false;
    swing_seen_beats_ = timer_->beats_before_step();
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

bool Door::takes_shut_step_now() const {
    return closing_ && progress_ >= 3.0 - 1e-6 && timer_->beats() > swing_seen_beats_;
}

bool Door::close() {
    if (!is_open()) {
        return false;
    }
    opening_ = false;
    closing_ = true;
    swing_seen_beats_ = timer_->beats_before_step();
    mappy_request_ = false;
    power_leaf_ = fired_microwave_ && is_power_;
    if (fired_microwave_) {
        is_power_ = false;
    }
    return true;
}

void Door::take_last_beat() {
    if (timer_->beat_last_step() && swing_seen_beats_ == timer_->beats()) {
        --swing_seen_beats_;
        press_beat_taken_ = true;
    }
}

Door::UpdateEvents Door::update(double dt_sec) {
    UpdateEvents ev;
    if (dt_sec <= 0.0) {
        return ev;
    }
    const bool press_beat = press_beat_taken_;
    press_beat_taken_ = false;
    progress_before_ = progress_;
    closing_before_ = closing_;
    moved_by_beat_ = false;
    const long new_beats = timer_->beats() - swing_seen_beats_;
    swing_seen_beats_ = timer_->beats();
    moved_by_beat_ = new_beats > 0 && !press_beat;
    if (closing_) {
        progress_ = std::max(0.0, progress_ - static_cast<double>(new_beats));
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
    progress_ = std::min(3.0, progress_ + static_cast<double>(new_beats));
    if (new_beats > 0) {
        leaf_color_idx_ = static_cast<int>((timer_->beats() + kLeafColorCycleOffset) % 8);
    }

    if (!is_power_ && !emitted_slam_ && progress_ >= 1.0) {
        emitted_slam_ = true;
        ev.slammed = true;
    }
    // The wave is a sprite: it shows from the step after the beat that opened the door fully.
    const bool fully_open_before = microwave_due_;
    microwave_due_ = progress_ >= 3.0 - kTimeEpsilon;
    if (is_power_ && !emitted_microwave_ && fully_open_before) {
        emitted_microwave_ = true;
        fired_microwave_ = true;
        ev.fire_microwave = true;
        microwave_fired_sec_ = open_sec_;
    }
    if (is_power_ && emitted_microwave_ && !emitted_microwave_sfx_
        && open_sec_ + kTimeEpsilon >= microwave_fired_sec_ + kMicrowaveSfxLagSec) {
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
    cmd.progress = progress_;
    // A fired power door shutting keeps its open picture until the swing first moves.
    cmd.is_power = is_power_ || (power_leaf_ && closing_ && progress_ >= 3.0 - kTimeEpsilon);
    cmd.opens_right = opens_right_;
    cmd.closed_color_idx = closed_color_idx_;
    cmd.leaf_color_idx = leaf_color_idx_;
    out.bg_doors.push_back(cmd);
}

}  // namespace mappy
