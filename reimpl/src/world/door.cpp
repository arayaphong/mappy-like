#include "world/door.hpp"

#include "core/constants.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace mappy {

namespace {
// Power-door color cycle: 8 steps [cyan, cyan, red, red, gold, pink, pink, gold] advancing one step on each door clock beat.
constexpr std::array<int, 8> kPowerDoorColorCycle = {1, 1, 2, 2, 3, 4, 4, 3};
// The door clock counter at the first step, its beat value, and the mask that reads it.
constexpr int kClockStartCount = 0xB8;
constexpr int kClockBeatValue = 5;
constexpr int kClockBeatMask = 7;
// The beat count the colour cycle reads before the first beat of the game.
constexpr long kFlashBeatBase = 0;
// The palette a swinging power door's leaf takes on a beat (a game-wide count of beats).
constexpr long kLeafBeatBase = 6;
// The power door sends its wave on the beat that swings it fully open; the sound starts a step later.
constexpr double kMicrowaveSfxLagSec = 1.0 * kSimStepSec;

struct DoorClockState {
    int count = kClockStartCount;
    bool running = false;
    long beats = 0;
    double carry_sec = 0.0;
    // The count just before this step's beat, while the beat is still this step's.
    int count_before_beat = -1;
    bool beat_last_step = false;
};
DoorClockState g_clock;
}  // namespace

namespace {
// The chimney counter at the first step: the game holds it for the first steps after power-on
// and counts it down from there; counted down from the first step it reads the same later on.
constexpr int kChimneyClockStartCount = 0xF0;
constexpr int kChimneyBeatBit = 0x20;
struct ChimneyClockState {
    int count = kChimneyClockStartCount;
    long steps = 0;
    double carry_sec = 0.0;
};
ChimneyClockState g_chimney;
}  // namespace

void ChimneyClock::reset() {
    g_chimney = ChimneyClockState{};
}

void ChimneyClock::advance(double dt_sec) {
    g_chimney.carry_sec += dt_sec;
    while (g_chimney.carry_sec + kTimeEpsilon >= kSimStepSec) {
        g_chimney.carry_sec -= kSimStepSec;
        g_chimney.count = (g_chimney.count + 255) & 255;
        ++g_chimney.steps;
    }
}

void ChimneyClock::clear() {
    // Cleared in the game's next step: 0 then, counting down from the step after.
    g_chimney.count = 1;
}

long ChimneyClock::steps() {
    return g_chimney.steps;
}

bool ChimneyClock::take_beat() {
    if ((g_chimney.count & kChimneyBeatBit) != 0) {
        return false;
    }
    g_chimney.count = 0;
    return true;
}

void DoorClock::reset() {
    g_clock = DoorClockState{};
}

void DoorClock::advance(double dt_sec) {
    g_clock.carry_sec += dt_sec;
    while (g_clock.carry_sec + kTimeEpsilon >= kSimStepSec) {
        g_clock.carry_sec -= kSimStepSec;
        g_clock.count = (g_clock.count + 255) & 255;
        g_clock.beat_last_step = g_clock.count_before_beat >= 0;
        g_clock.count_before_beat = -1;
        if (g_clock.running && (g_clock.count & kClockBeatMask) == kClockBeatValue) {
            g_clock.count_before_beat = g_clock.count;
            g_clock.count = 0;
            ++g_clock.beats;
        }
    }
}

void DoorClock::set_running(bool running) {
    if (!running && g_clock.running && g_clock.count_before_beat >= 0) {
        // Stopping the doors comes first within a step, so this step had no beat.
        g_clock.count = g_clock.count_before_beat;
        --g_clock.beats;
    }
    g_clock.count_before_beat = -1;
    g_clock.running = running;
}

bool DoorClock::start_with_this_step() {
    g_clock.running = true;
    if ((g_clock.count & kClockBeatMask) == kClockBeatValue) {
        g_clock.count_before_beat = g_clock.count;
        g_clock.count = 0;
        ++g_clock.beats;
        return true;
    }
    return false;
}

bool DoorClock::running() {
    return g_clock.running;
}

long DoorClock::beats() {
    return g_clock.beats;
}

bool DoorClock::beat_last_step() {
    return g_clock.beat_last_step;
}

long DoorClock::beats_before_step() {
    return g_clock.beats - (g_clock.count_before_beat >= 0 ? 1 : 0);
}

Door::Door(double wx, double uy, bool is_power, bool opens_right)
    : wx_(wx), uy_(uy), is_power_(is_power), was_power_(is_power), opens_right_(opens_right) {}

void Door::enable_flashing(bool enabled) {
    if (enabled && !flashing_) {
        // The colour holds until the next beat.
        flashing_ = true;
        flash_start_beats_ = DoorClock::beats();
    } else if (!enabled) {
        flashing_ = false;
    }
}

void Door::update_flash(double dt_sec) {
    if (!is_power_ || !flashing_ || dt_sec <= 0.0 || DoorClock::beats() == flash_start_beats_) {
        return;
    }
    // The colour follows the game-wide beat count, so every power door shows the same colour.
    const int idx = static_cast<int>((DoorClock::beats() + kFlashBeatBase) & 7);
    closed_color_idx_ = kPowerDoorColorCycle[static_cast<std::size_t>(idx)];
}

void Door::show_beat_color() {
    if (is_power_ && flashing_) {
        closed_color_idx_ = kPowerDoorColorCycle[static_cast<std::size_t>((DoorClock::beats() + kFlashBeatBase) & 7)];
    }
}

void Door::refresh_flash_color() {
    if (is_power_ && flashing_ && DoorClock::beats() != flash_start_beats_) {
        closed_color_idx_ = kPowerDoorColorCycle[static_cast<std::size_t>((DoorClock::beats() + kFlashBeatBase) & 7)];
    }
}

bool Door::open() {
    if (opening_ || closing_ || progress_ > 0.0) {
        return false;
    }
    opening_ = true;
    open_sec_ = 0.0;
    microwave_due_ = false;
    swing_seen_beats_ = DoorClock::beats_before_step();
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
    return closing_ && progress_ >= 3.0 - 1e-6 && DoorClock::beats() > swing_seen_beats_;
}

bool Door::close() {
    if (!is_open()) {
        return false;
    }
    opening_ = false;
    closing_ = true;
    swing_seen_beats_ = DoorClock::beats_before_step();
    mappy_request_ = false;
    power_leaf_ = fired_microwave_ && is_power_;
    if (fired_microwave_) {
        is_power_ = false;
    }
    return true;
}

void Door::take_last_beat() {
    if (DoorClock::beat_last_step() && swing_seen_beats_ == DoorClock::beats()) {
        --swing_seen_beats_;
        same_frame_due_ = true;
    }
}

Door::UpdateEvents Door::update(double dt_sec) {
    UpdateEvents ev;
    if (dt_sec <= 0.0) {
        return ev;
    }
    same_frame_draw_ = same_frame_due_;
    same_frame_due_ = false;
    progress_before_ = progress_;
    closing_before_ = closing_;
    moved_by_beat_ = false;
    // One swing step for each beat of the door clock since the last update.
    const long new_beats = DoorClock::beats() - swing_seen_beats_;
    swing_seen_beats_ = DoorClock::beats();
    moved_by_beat_ = new_beats > 0 && !same_frame_draw_;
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
        leaf_palette_ = static_cast<int>((DoorClock::beats() + kLeafBeatBase) & 7);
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
    cmd.leaf_palette = leaf_palette_;
    cmd.same_frame = same_frame_draw_;
    cmd.wx = wx_;
    out.bg_doors.push_back(cmd);
}

}  // namespace mappy
