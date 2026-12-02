#include "world/trampoline.hpp"

#include "core/arcade_constants.hpp"

#include <algorithm>

namespace mappy {

Trampoline::Trampoline(double wx, double uy, double width)
    : wx_(wx), uy_(uy), width_(width) {}

void Trampoline::set_dip(double dip) {
    dip_ = std::clamp(dip, -1.0, 1.0);
}

void Trampoline::increment_bounce() {
    if (bounce_count_ < 4) {
        ++bounce_count_;
    }
}

void Trampoline::reset_bounce() {
    bounce_count_ = 0;
    dip_ = 0.0;
    arcade_phase_ = 0;
}

void Trampoline::trigger_cat_dip() {
    if (arcade_phase_ == 0) {
        arcade_phase_ = 1;
    }
}

void Trampoline::step_arcade_phase() {
    if (arcade_phase_ <= 0) {
        return;
    }
    if (arcade_phase_ >= 10) {
        arcade_phase_ = 0;
        dip_ = 0.0;
        return;
    }
    ++arcade_phase_;
    constexpr double kDipByPhase[11] = {
        0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0, 2.0 / 3.0, 1.0 / 3.0,
        0.0, -1.0 / 3.0, -2.0 / 3.0, -1.0 / 3.0, 0.0,
    };
    dip_ = kDipByPhase[arcade_phase_];
}

RgbColor Trampoline::current_color() const {
    switch (bounce_count_) {
        case 0:  return colors::kGreen;
        case 1:  return colors::kBlue;
        case 2:  return colors::kYellow;
        default: return colors::kRed;
    }
}

void Trampoline::emit_draw(FrameDrawList& out, const Camera& cam) const {
    if (is_broken()) {
        return;
    }
    const double sx = cam.world_to_screen_x(wx_);
    if (sx + width_ <= 0.0 || sx >= kRefW) {
        return;
    }
    TrampolineDrawCmd cmd;
    cmd.rel_x = sx / kRefW;
    cmd.rel_y = Camera::to_rel_y(uy_);
    cmd.rel_w = width_ / kRefW;
    cmd.dip = dip_;
    cmd.color = current_color();
    out.bg_trampolines.push_back(cmd);
}

}  // namespace mappy
