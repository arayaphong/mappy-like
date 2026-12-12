#include "world/trap_floor.hpp"

#include "core/constants.hpp"

#include <cmath>
#include <utility>

namespace mappy {

namespace {
constexpr int kOpenSteps = 180;
constexpr int kBlinkColours = 8;
constexpr int kBlinkStepsPerColour = 4;
constexpr int kRedrawFrame = 8;
constexpr int kHoleFrame = 10;
constexpr double kTileW = 8.0;
constexpr double kTileRowBelowFloor = 16.0;  // the floor's tile row is drawn 16 px under its uy
}  // namespace

TrapFloor::TrapFloor(const TrapFloorDef& def)
    : column_(def.column), floor_uy_(def.uy) {}

int TrapFloor::tile_bit(int foot_col, double floor_uy) const {
    if (state_ != State::Armed || std::abs(floor_uy - floor_uy_) > 0.5) {
        return 0;
    }
    if (foot_col == column_ + 1) {
        return 1;
    }
    if (foot_col == column_) {
        return 2;
    }
    return 0;
}

void TrapFloor::open() {
    state_ = State::Open;
    marks_ = 0;
    open_steps_ = kOpenSteps;
    fresh_open_ = true;
}

void TrapFloor::step() {
    switch (state_) {
        case State::Armed:
            blink_steps_ = (blink_steps_ + 1) & 0xFF;
            blinking_ = true;
            break;
        case State::Open:
            if (fresh_open_) {
                fresh_open_ = false;  // opened this step: the count starts on the next one
                break;
            }
            if (--open_steps_ <= 0) {
                open_steps_ = 0;
                state_ = State::Closed;
            }
            break;
        case State::Closed:
            break;
    }
}

bool TrapFloor::is_hole_at(int foot_col, double floor_uy) const {
    return state_ == State::Open && std::abs(floor_uy - floor_uy_) <= 0.5
        && (foot_col == column_ || foot_col == column_ + 1);
}

const char* TrapFloor::state_name() const {
    switch (state_) {
        case State::Armed: return "armed";
        case State::Open: return "open";
        case State::Closed: return "closed";
    }
    return "armed";
}

void TrapFloor::emit_draw(FrameDrawList& out, const Camera& cam) const {
    if (state_ == State::Closed) {
        return;  // plain floor again: the house beam under it shows
    }
    const int frame = (state_ == State::Open)
        ? kHoleFrame
        : (blinking_ ? (blink_steps_ / kBlinkStepsPerColour) % kBlinkColours : kRedrawFrame);
    for (int i = 0; i < 2; ++i) {
        const double sx = cam.world_to_screen_x((column_ + i) * kTileW);
        if (sx + kTileW <= 0.0 || sx >= kRefW) {
            continue;
        }
        ImageDrawCmd cmd;
        cmd.image = "house/trap_floor";
        cmd.frame_index = frame;
        cmd.frame_w = 8;
        cmd.rel_x = sx / kRefW;
        cmd.rel_y = Camera::to_rel_y(floor_uy_ + kTileRowBelowFloor);
        cmd.rel_w = kTileW / kRefW;
        // The game writes the colour in the frame it counts the blink.
        cmd.same_frame = true;
        out.bg_images.push_back(std::move(cmd));
    }
}

}  // namespace mappy
