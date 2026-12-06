#include "world/trampoline.hpp"

#include "core/constants.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace mappy {

namespace {
constexpr std::array<double, 11> kDipWave = {
    0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0, 2.0 / 3.0, 1.0 / 3.0,
    0.0, -1.0 / 3.0, -2.0 / 3.0, -1.0 / 3.0, 0.0,
};
constexpr double kDipWaveDurationSec = 10.0 * kSimStepSec;
}  // namespace

Trampoline::Trampoline(double wx, double uy, double width)
    : wx_(wx), uy_(uy), width_(width) {}

void Trampoline::set_dip(double dip) {
    visual_override_ = true;
    lag_display_ = false;
    dip_ = std::clamp(dip, -1.0, 1.0);
}

void Trampoline::increment_bounce() {
    if (bounce_count_ < 4) {
        ++bounce_count_;
    }
    drawn_count_ = bounce_count_;
}

void Trampoline::reset_bounce() {
    bounce_count_ = 0;
    drawn_count_ = 0;
    dip_ = 0.0;
    bounce_wave_active_ = false;
    visual_override_ = false;
    bounce_wave_sec_ = 0.0;
}

void Trampoline::trigger_bounce_wave() {
    if (!bounce_wave_active_) {
        bounce_wave_active_ = true;
        visual_override_ = false;
        bounce_wave_sec_ = 0.0;
    }
}

void Trampoline::trigger_bounce_wave_lagged() {
    if (!bounce_wave_active_) {
        lag_display_ = true;
        trigger_bounce_wave();
        bounce_wave_sec_ = -kSimStepSec;  // the wave starts the step after the landing
    }
}

void Trampoline::capture_shown() {
    if (lag_display_ && !bounce_wave_active_ && shown_dip_ == dip_) {
        lag_display_ = false;
    }
    shown_dip_ = dip_;
}

double Trampoline::landing_dip_sec() const {
    if (!bounce_wave_active_) {
        return 4.0 * kSimStepSec;
    }
    const double p = bounce_wave_sec_ / kSimStepSec;
    if (p < 1.0) {
        return 4.0 * kSimStepSec;
    }
    if (p < 3.0) {
        return 3.0 * kSimStepSec;
    }
    if (p < 5.0) {
        return 2.0 * kSimStepSec;
    }
    if (p < 7.0) {
        return 1.0 * kSimStepSec;
    }
    if (p < 8.0) {
        return 0.0;
    }
    return 4.0 * kSimStepSec;
}

void Trampoline::update(double dt_sec) {
    if (!bounce_wave_active_ || dt_sec <= 0.0) {
        return;
    }
    bounce_wave_sec_ += dt_sec;
    if (bounce_wave_sec_ + 1e-9 >= kDipWaveDurationSec) {
        bounce_wave_active_ = false;
        bounce_wave_sec_ = 0.0;
        if (!visual_override_) {
            dip_ = 0.0;
        }
        visual_override_ = false;
        return;
    }
    if (bounce_wave_sec_ < 0.0) {
        return;
    }
    if (!visual_override_) {
        const double pos = (bounce_wave_sec_ / kDipWaveDurationSec) * static_cast<double>(kDipWave.size() - 1);
        const std::size_t i0 = std::min<std::size_t>(kDipWave.size() - 2, static_cast<std::size_t>(std::floor(pos)));
        const double frac = pos - static_cast<double>(i0);
        dip_ = kDipWave[i0] + (kDipWave[i0 + 1] - kDipWave[i0]) * frac;
    }
}

RgbColor Trampoline::current_color() const {
    switch (drawn_count_) {
        case 0:  return colors::kGreen;
        case 1:  return colors::kBlue;
        case 2:  return colors::kYellow;
        default: return colors::kRed;
    }
}

void Trampoline::emit_draw(FrameDrawList& out, const Camera& cam) const {
    const double sx = cam.world_to_screen_x(wx_);
    if (sx + width_ <= 0.0 || sx >= kRefW) {
        return;
    }
    TrampolineDrawCmd cmd;
    cmd.rel_x = sx / kRefW;
    cmd.rel_y = Camera::to_rel_y(uy_);
    cmd.rel_w = width_ / kRefW;
    cmd.torn = drawn_count_ >= 4;  // states.yaml draw rule trampoline.dip: torn shape, still red
    cmd.dip = cmd.torn ? 0.0 : (lag_display_ ? shown_dip_ : dip_);
    cmd.color = current_color();
    out.bg_trampolines.push_back(cmd);
}

}  // namespace mappy
