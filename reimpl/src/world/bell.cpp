#include "world/bell.hpp"

#include "core/constants.hpp"

#include <cmath>

namespace mappy {

namespace {
// Mappy reaches the bell from below: at the top of a bounce in its shaft, under its rim.
constexpr double kReachUy = 44.0;
constexpr double kReachHalfWidth = 4.0;
// Mappy's world x is 2 px left of a cat's at the same spot.
constexpr double kMappyToCatX = 2.0;
constexpr int kSwingSteps = 60;
constexpr int kFirstSwingExtraSteps = 1;
constexpr double kFallPxPerStep = 4.0;
constexpr double kGoneUy = 268.0;
constexpr double kHitHalfSize = 15.0;
}  // namespace

// Its first picture, from the house load, holds one step longer than the swings after it.
Bell::Bell(const BellDef& def) : wx_(def.wx), uy_(def.uy), swing_steps_(-kFirstSwingExtraSteps) {}

void Bell::step(double mappy_wx, double mappy_uy) {
    dropped_ = false;
    switch (state_) {
        case State::Hanging:
            // It lets go this step and starts to drop on the next one.
            if (mappy_uy <= kReachUy + 1e-6 &&
                std::abs(mappy_wx + kMappyToCatX - wx_) <= kReachHalfWidth + 1e-6) {
                state_ = State::Falling;
                return;
            }
            if (++swing_steps_ >= kSwingSteps) {
                swing_steps_ = 0;
                picture_ ^= 1;
            }
            break;

        case State::Falling:
            uy_ += kFallPxPerStep;
            if (uy_ >= kGoneUy - 1e-6) {
                state_ = State::Gone;
            } else {
                dropped_ = true;
            }
            break;

        case State::Gone:
            break;
    }
}

bool Bell::hits(double cat_wx, double cat_uy) const {
    return dropped_ &&
           std::abs(uy_ - cat_uy) <= kHitHalfSize + 1e-6 &&
           std::abs(wx_ - cat_wx) <= kHitHalfSize + 1e-6;
}

const char* Bell::state_name() const {
    switch (state_) {
        case State::Hanging: return "hanging";
        case State::Falling: return "falling";
        case State::Gone: return "gone";
    }
    return "gone";
}

void Bell::emit_draw(FrameDrawList& out, const Camera& cam) const {
    if (state_ == State::Gone) {
        return;
    }
    const double sx = cam.sprite_to_screen_x(wx_);
    if (sx + 16.0 <= 0.0 || sx >= kRefW) {
        return;
    }
    ImageDrawCmd cmd;
    cmd.image = "sprites/bell";
    cmd.frame_index = picture_;
    cmd.frame_w = 16;
    cmd.rel_x = sx / kRefW;
    cmd.rel_y = Camera::to_rel_y(uy_);
    out.sprites.push_back(std::move(cmd));
}

}  // namespace mappy
