#include "world/microwave.hpp"

#include "core/arcade_constants.hpp"

#include <cmath>

namespace mappy {

namespace {
// Active for 111 frames (e.g. f=2614..2724 while sweeping 139 px off-screen left).
constexpr double kMaxBeamFrames = 111.0;
}  // namespace

void MicrowaveBeam::reset() {
    active_ = false;
    start_wx_ = 0.0;
    wx_ = 0.0;
    uy_ = 224.0;
    dir_ = -1;
    age_frames_ = 0.0;
}

void MicrowaveBeam::fire(double wx, double uy, int dir) {
    active_ = true;
    start_wx_ = wx;
    wx_ = wx;
    uy_ = uy;
    dir_ = (dir >= 0) ? 1 : -1;
    age_frames_ = 0.0;
}

void MicrowaveBeam::update(double dt_frames) {
    if (!active_) {
        return;
    }
    age_frames_ += dt_frames;
    if (age_frames_ + 1e-6 >= kMaxBeamFrames) {
        active_ = false;
        return;
    }
    wx_ = start_wx_ + dir_ * (age_frames_ * 1.25);
}

bool MicrowaveBeam::hits_cat(double cat_wx, double cat_uy) const {
    if (!active_) {
        return false;
    }
    const double floor_uy = uy_ + 16.0;
    return std::abs(cat_uy - floor_uy) < 8.0 && std::abs(wx_ - cat_wx) <= 13.0;
}

void MicrowaveBeam::emit_draw(FrameDrawList& out, const Camera& cam) const {
    if (!active_) {
        return;
    }
    const double sx = cam.world_to_screen_x(wx_);
    if (sx + 16.0 <= 0.0 || sx >= kRefW) {
        return;
    }
    MicrowaveDrawCmd cmd;
    cmd.rel_x = sx / kRefW;
    cmd.rel_y = Camera::to_rel_y(uy_);
    cmd.age_frames = age_frames_;
    cmd.dir_right = (dir_ > 0);
    out.sprite_microwaves.push_back(cmd);
}

}  // namespace mappy
