#include "world/cat_actor.hpp"

#include "core/arcade_constants.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace mappy {

namespace {
// Continuous knockback deceleration offsets from initial impact (relative to impact anchor 86 px).
constexpr std::array<double, 15> kDoorKnockbackDx = {
    0.0, 1.0, 8.0, 12.0, 16.0, 20.0, 24.0, 28.0,
    30.0, 32.0, 34.0, 35.0, 36.0, 37.0, 38.0,
};

constexpr double kMicrowaveSweepFrames = 83.0;  // visible across swept trajectory before despawn
}  // namespace

void CatActor::reset() {
    state_ = State::Inactive;
    wx_ = 0.0;
    uy_ = 240.0;
    facing_right_ = false;
    dir_ = -1;
    state_frames_ = 0.0;
    sweep_start_wx_ = 0.0;
}

void CatActor::spawn(Kind kind, double wx, double uy, bool facing_right) {
    kind_ = kind;
    state_ = State::Walk;
    wx_ = wx;
    uy_ = uy;
    facing_right_ = facing_right;
    dir_ = facing_right ? 1 : -1;
    state_frames_ = 0.0;
}

void CatActor::spawn_idle(Kind kind, double wx, double uy, bool facing_right) {
    spawn(kind, wx, uy, facing_right);
    state_ = State::Idle;
}

void CatActor::hit_by_door(int dir) {
    if (state_ == State::Inactive || state_ == State::SweptByMicrowave) {
        return;
    }
    state_ = State::Knockback;
    dir_ = (dir >= 0) ? 1 : -1;
    state_frames_ = 0.0;
    sweep_start_wx_ = wx_;
    wx_ = sweep_start_wx_ + dir_;
}

void CatActor::sweep_by_microwave(int dir) {
    if (state_ == State::Inactive || state_ == State::SweptByMicrowave) {
        return;
    }
    state_ = State::SweptByMicrowave;
    dir_ = (dir >= 0) ? 1 : -1;
    state_frames_ = 0.0;
    sweep_start_wx_ = wx_ + dir_ * 2.0;  // aligns at 124.0 from stunned 126.0 when swept left
    wx_ = sweep_start_wx_;
}

void CatActor::nudge_x(double dx) {
    wx_ += dx;
}

void CatActor::update(double dt_frames) {
    switch (state_) {
        case State::Inactive:
        case State::Idle:
        case State::Stunned:
            break;

        case State::Walk:
            state_frames_ += dt_frames;
            wx_ += dir_ * dt_frames;
            break;

        case State::Knockback: {
            state_frames_ += dt_frames;
            const double max_idx = static_cast<double>(kDoorKnockbackDx.size() - 1);
            if (state_frames_ + 1e-6 >= max_idx) {
                wx_ = sweep_start_wx_ + dir_ * kDoorKnockbackDx.back() + dir_;
                state_ = State::Stunned;
                state_frames_ = 0.0;
            } else {
                const std::size_t i0 = static_cast<std::size_t>(std::floor(state_frames_));
                const double frac = state_frames_ - static_cast<double>(i0);
                const double dx = kDoorKnockbackDx[i0]
                                + (kDoorKnockbackDx[i0 + 1] - kDoorKnockbackDx[i0]) * frac;
                wx_ = sweep_start_wx_ + dir_ * dx + dir_;
            }
            break;
        }

        case State::SweptByMicrowave:
            state_frames_ += dt_frames;
            if (state_frames_ + 1e-6 >= kMicrowaveSweepFrames) {
                state_ = State::Inactive;
            } else {
                wx_ = sweep_start_wx_ + dir_ * std::floor((state_frames_ * 5.0) / 4.0 + 1e-6);
            }
            break;
    }
}

void CatActor::emit_draw(FrameDrawList& out, const Camera& cam) const {
    if (state_ == State::Inactive) {
        return;
    }
    const double sx = cam.world_to_screen_x(wx_);
    if (sx + 16.0 <= 0.0 || sx >= kRefW) {
        return;
    }

    int sp = 0;
    if (state_ == State::Knockback || state_ == State::Stunned || state_ == State::SweptByMicrowave) {
        sp = 6;
    } else {
        const int k = static_cast<int>(std::floor(state_frames_ + 1e-6));
        sp = (k == 2) ? 1 : (k < 3 ? 0 : (((k - 3) / 4) & 1));
    }

    ImageDrawCmd cmd;
    cmd.image = (kind_ == Kind::Goro) ? "sprites/goro" : "sprites/meowky";
    cmd.frame_index = sp;
    cmd.frame_w = 16;
    cmd.rel_x = sx / kRefW;
    cmd.rel_y = Camera::to_rel_y(uy_);
    cmd.flip_h = facing_right_;
    out.sprites.push_back(std::move(cmd));
}

}  // namespace mappy
