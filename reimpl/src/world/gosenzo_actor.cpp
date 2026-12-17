#include "world/gosenzo_actor.hpp"

#include "core/constants.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace mappy {

namespace {

struct Vec2d {
    double x;
    double y;
};

constexpr std::array<Vec2d, 22> kHopArc = {{
    {0.0, 0.0},
    {1.0, 0.0},   {1.0, -1.0},  {1.0, -2.0},  {2.0, -3.0},  {2.0, -4.0},
    {3.0, -5.0},  {4.0, -6.0},  {5.0, -6.0},  {6.0, -7.0},  {7.0, -7.0},
    {8.0, -7.0},  {9.0, -7.0},  {10.0, -7.0}, {11.0, -6.0}, {12.0, -6.0},
    {13.0, -5.0}, {14.0, -4.0}, {14.0, -3.0}, {15.0, -2.0}, {15.0, -1.0},
    {15.0, 0.0},
}};

constexpr std::array<Vec2d, 20> kBounceArc = {{
    {0.0, 0.0},
    {1.0, -1.0},  {2.0, -2.0},  {3.0, -2.0},  {4.0, -3.0},  {5.0, -3.0},
    {6.0, -4.0},  {7.0, -4.0},  {8.0, -4.0},  {9.0, -4.0},  {10.0, -4.0},
    {11.0, -4.0}, {12.0, -3.0}, {13.0, -3.0}, {14.0, -3.0}, {15.0, -2.0},
    {16.0, -1.0}, {16.0, 0.0},  {17.0, 1.0},  {17.0, 2.0},
}};

constexpr std::array<double, 12> kCeilingBounceDy = {
    0.0, -2.0, -3.0, -4.0, -5.0, -5.0, -5.0, -5.0, -4.0, -3.0, -2.0, 0.0,
};

constexpr double kChimneyDropWx = 220.0;
constexpr double kChimneySpawnUy = 16.0;
constexpr double kTopDefaultFloorUy = 80.0;
constexpr double kBottomFloorUy = 240.0;
constexpr double kFloorSpacing = 32.0;

constexpr double kHopDurationSec = 21.0 * kSimStepSec;
constexpr double kBounceDurationSec = 19.0 * kSimStepSec;
constexpr double kCeilingBounceDurationSec = 11.0 * kSimStepSec;
constexpr int kDoorPauseSteps = 60;
// Its wait after landing under a trap floor.
constexpr int kTrapLandingWaitSteps = 60;
constexpr int kWaitCounterWrap = 256;
constexpr double kFloorCatchDy = 2.0;
constexpr double kShaftCatchDy = 4.0;
constexpr double kCatchDx = 4.5;
constexpr double kCeilingToFloorUy = 4.0;
constexpr double kSpinAnimStepSec = 4.0 * kSimStepSec;

template <std::size_t N>
double interpolate_1d(const std::array<double, N>& samples, double sample_pos) {
    const double clamped = std::clamp(sample_pos, 0.0, static_cast<double>(N - 1));
    const std::size_t i0 = static_cast<std::size_t>(std::floor(clamped));
    if (i0 + 1 >= N) {
        return samples.back();
    }
    const double frac = clamped - static_cast<double>(i0);
    return samples[i0] + (samples[i0 + 1] - samples[i0]) * frac;
}

template <std::size_t N>
Vec2d interpolate_2d(const std::array<Vec2d, N>& samples, double sample_pos) {
    const double clamped = std::clamp(sample_pos, 0.0, static_cast<double>(N - 1));
    const std::size_t i0 = static_cast<std::size_t>(std::floor(clamped));
    if (i0 + 1 >= N) {
        return samples.back();
    }
    const double frac = clamped - static_cast<double>(i0);
    return {
        samples[i0].x + (samples[i0 + 1].x - samples[i0].x) * frac,
        samples[i0].y + (samples[i0 + 1].y - samples[i0].y) * frac,
    };
}

bool shaft_has_floor_on_side(const TrampolineShaftDef& sh, int dir) {
    return (dir < 0) ? sh.has_left_floors : sh.has_right_floors;
}

const TrampolineShaftDef* find_ledge_shaft(const MansionLayout& layout,
                                           double wx,
                                           double uy,
                                           int move_dir) {
    for (const TrampolineShaftDef& s : layout.shafts) {
        if (!shaft_serves_floor(s, uy)) {
            continue;
        }
        if (move_dir < 0 && s.has_right_floors && std::abs(wx - s.right_ledge_wx) <= 3.0) {
            return &s;
        }
        if (move_dir > 0 && s.has_left_floors && std::abs(wx - s.left_ledge_wx) <= 3.0) {
            return &s;
        }
    }
    return nullptr;
}

int find_exit_floor_segment(const MansionLayout& layout,
                            const TrampolineShaftDef& sh,
                            int dir,
                            double target_uy) {
    if (!shaft_has_floor_on_side(sh, dir)) {
        return -1;
    }
    for (std::size_t i = 0; i < layout.floors.size(); ++i) {
        const FloorSegment& f = layout.floors[i];
        if (std::abs(f.uy - target_uy) > 2.0) {
            continue;
        }
        if (dir < 0 && std::abs(f.x_max - sh.left_ledge_wx) <= 4.0) {
            return static_cast<int>(i);
        }
        if (dir > 0 && std::abs(f.x_min - sh.right_ledge_wx) <= 4.0) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

}  // namespace

void GosenzoActor::reset() {
    state_ = State::Inactive;
    wx_ = kChimneyDropWx;
    uy_ = kChimneySpawnUy;
    walk_speed_px_per_sec_ = 1.125 / kSimStepSec;
    shaft_speed_px_per_sec_ = 2.125 / kSimStepSec;
    move_dir_ = -1;
    facing_right_ = false;
    chimney_drop_ = false;
    state_sec_ = 0.0;
    anim_sec_ = 0.0;
    shaft_idx_ = 2;
    arc_origin_wx_ = 0.0;
    arc_origin_uy_ = kTopDefaultFloorUy;
    arc_dir_ = 1;
    target_floor_uy_ = kTopDefaultFloorUy;
    dip_start_uy_ = kBottomFloorUy;
    dip_duration_sec_ = 0.0;
    ceil_base_uy_ = 76.0;
    wait_steps_ = 0;
    skip_wait_step_ = false;
    ceiling_exit_ = false;
    ceiling_exit_uy_ = kTopDefaultFloorUy;
}

void GosenzoActor::count_wait_step() {
    wait_steps_ = (wait_steps_ + kWaitCounterWrap - 1) % kWaitCounterWrap;
}

void GosenzoActor::spawn(double wx,
                         double uy,
                         double walk_speed_px_per_sec,
                         double shaft_speed_px_per_sec) {
    reset();
    wx_ = wx;
    uy_ = uy;
    walk_speed_px_per_sec_ = walk_speed_px_per_sec;
    shaft_speed_px_per_sec_ = shaft_speed_px_per_sec;
    count_wait_step();  // the brain runs once on the spawn step, still standing
    enter_chimney_drop();
}

void GosenzoActor::enter_chimney_drop() {
    wx_ = kChimneyDropWx;
    uy_ = kChimneySpawnUy;
    state_ = State::ShaftFall;
    chimney_drop_ = true;
    shaft_idx_ = 2;
    state_sec_ = 0.0;
    anim_sec_ = 0.0;
}

void GosenzoActor::on_door_slammed() {
    if (state_ != State::Walk) {
        return;
    }
    state_ = State::DoorPause;
    state_sec_ = 0.0;
    wait_steps_ = kDoorPauseSteps;
}

void GosenzoActor::begin_trap_fall(double land_uy) {
    if (state_ != State::Walk) {
        return;
    }
    state_ = State::TrapFall;
    state_sec_ = 0.0;
    trap_land_uy_ = land_uy;
    uy_ += shaft_speed_px_per_sec_ * kSimStepSec;  // the first drop is in the step it steps on it
}

void GosenzoActor::test_place_walking(double wx, double uy, int dir) {
    wx_ = wx;
    uy_ = uy;
    move_dir_ = (dir >= 0) ? 1 : -1;
    facing_right_ = (move_dir_ > 0);
    state_ = State::Walk;
    state_sec_ = 0.0;
    chimney_drop_ = false;
    wait_steps_ = 0;
    skip_wait_step_ = false;
}

const FloorSegment* GosenzoActor::find_floor_at(const MansionLayout& layout,
                                                double wx,
                                                double uy) const {
    for (const FloorSegment& fl : layout.floors) {
        if (std::abs(fl.uy - uy) <= 2.0 && wx + 2.0 >= fl.x_min && wx - 2.0 <= fl.x_max) {
            return &fl;
        }
    }
    return nullptr;
}

void GosenzoActor::update(double dt_sec,
                          const MansionLayout& layout,
                          std::vector<Door>& doors,
                          std::vector<Trampoline>& trampolines,
                          double mappy_wx,
                          double mappy_uy,
                          bool mappy_in_air,
                          bool& mappy_caught_out) {
    if (state_ == State::Inactive || dt_sec <= 0.0) {
        return;
    }

    (void)mappy_in_air;
    // Catch: walking on Mappy's row (|dy| <= 2), or anywhere in a shaft with
    // |dy| <= 4; never while standing.
    if (state_ != State::Stand && state_ != State::DoorPause) {
        const double dy_tol = (state_ == State::Walk) ? kFloorCatchDy : kShaftCatchDy;
        if (std::abs(mappy_uy - uy_) <= dy_tol && std::abs(mappy_wx - wx_) <= kCatchDx) {
            mappy_caught_out = true;
            return;
        }
    }

    switch (state_) {
        case State::Inactive:
            return;

        case State::DoorPause:
        case State::Stand:
            state_sec_ += dt_sec;
            if (state_ == State::DoorPause) {
                anim_sec_ += dt_sec;
            }
            if (skip_wait_step_) {
                skip_wait_step_ = false;  // the landing step is not counted
                return;
            }
            count_wait_step();
            if (wait_steps_ == 0) {
                move_dir_ = (mappy_wx >= wx_) ? 1 : -1;
                facing_right_ = (move_dir_ > 0);
                state_ = State::Walk;
                state_sec_ = 0.0;
            }
            return;

        case State::Walk: {
            const FloorSegment* fl = find_floor_at(layout, wx_, uy_);
            // On Mappy's row he turns towards him every step; elsewhere he
            // keeps going the way he was.
            if (std::abs(mappy_uy - uy_) <= kFloorCatchDy) {
                move_dir_ = (mappy_wx >= wx_) ? 1 : -1;
            }
            facing_right_ = (move_dir_ > 0);

            // Push open closed doors cleanly without firing microwave beams.
            const double probe_wx = (move_dir_ < 0) ? (wx_ - 1.0) : (wx_ + 14.0);
            for (Door& d : doors) {
                if (std::abs(d.floor_uy() - uy_) > 2.0) {
                    continue;
                }
                const double hinge = d.hinge_wx();
                if (d.is_closed() && probe_wx >= hinge - 0.5 && probe_wx < hinge + 7.5) {
                    d.open_without_beam();
                }
            }

            wx_ += move_dir_ * walk_speed_px_per_sec_ * dt_sec;
            anim_sec_ += dt_sec;

            if (fl != nullptr) {
                if ((move_dir_ < 0 && wx_ <= fl->x_min) || (move_dir_ > 0 && wx_ >= fl->x_max)) {
                    const TrampolineShaftDef* sh = find_ledge_shaft(layout, wx_, uy_, move_dir_);
                    if (sh != nullptr) {
                        shaft_idx_ = static_cast<std::size_t>(sh->id);
                        arc_origin_wx_ = (move_dir_ < 0) ? sh->right_ledge_wx : sh->left_ledge_wx;
                        arc_origin_uy_ = uy_;
                        arc_dir_ = move_dir_;
                        state_ = State::HopOffLedge;
                        state_sec_ = 0.0;
                        return;
                    }
                    wx_ = std::clamp(wx_, fl->x_min, fl->x_max);
                    move_dir_ = -move_dir_;  // a wall turns him back
                    facing_right_ = (move_dir_ > 0);
                }
            }
            return;
        }

        case State::TrapFall:
            uy_ += shaft_speed_px_per_sec_ * dt_sec;
            anim_sec_ += dt_sec;
            if (uy_ + 1e-9 >= trap_land_uy_) {
                // No stun and no points: it stands out a fresh wait, then walks.
                uy_ = trap_land_uy_;
                state_ = State::Stand;
                state_sec_ = 0.0;
                wait_steps_ = kTrapLandingWaitSteps;
                skip_wait_step_ = true;
                return;
            }
            count_wait_step();
            return;

        case State::HopOffLedge: {
            state_sec_ += dt_sec;
            const double t = std::min(1.0, state_sec_ / kHopDurationSec);
            const Vec2d off = interpolate_2d(kHopArc, t * (kHopArc.size() - 1));
            wx_ = arc_origin_wx_ + arc_dir_ * off.x;
            uy_ = arc_origin_uy_ + off.y;
            if (state_sec_ + 1e-9 >= kHopDurationSec) {
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                wx_ = sh.actor_center_wx;
                uy_ = arc_origin_uy_ + shaft_speed_px_per_sec_ * kSimStepSec;
                chimney_drop_ = false;
                state_ = State::ShaftFall;
                state_sec_ = 0.0;
            }
            return;
        }

        case State::ShaftFall: {
            uy_ += shaft_speed_px_per_sec_ * dt_sec;
            anim_sec_ += dt_sec;

            // From the chimney he stops on the first floor under it, or falls on into
            // the shaft under it.
            double chimney_floor_uy = -1.0;
            if (chimney_drop_) {
                chimney_floor_uy = drop_landing_uy(layout, wx_, kChimneySpawnUy, shaft_idx_);
                if (chimney_floor_uy < 0.0) {
                    chimney_drop_ = false;
                }
            }
            if (chimney_drop_ && uy_ >= chimney_floor_uy) {
                // Landed from the chimney: he stands until the wait counter is out.
                uy_ = chimney_floor_uy;
                chimney_drop_ = false;
                state_ = State::Stand;
                state_sec_ = 0.0;
                skip_wait_step_ = true;
                ceiling_exit_ = false;
                return;
            }
            count_wait_step();

            const double shaft_bottom_uy = (shaft_idx_ < layout.shafts.size())
                ? layout.shafts[shaft_idx_].bottom_floor_uy : layout.bottom_floor_uy;
            if (uy_ >= shaft_bottom_uy) {
                const bool pit_broken =
                    (shaft_idx_ < trampolines.size() && trampolines[shaft_idx_].is_broken());
                if (pit_broken) {
                    if (uy_ >= shaft_bottom_uy + 16.0) {
                        enter_chimney_drop();
                    }
                    return;
                }
                state_sec_ = 0.0;
                if (shaft_idx_ < trampolines.size()) {
                    // The game's dip: its path by the trampoline's frame at the landing.
                    dip_path_.begin(trampolines[shaft_idx_], false);
                    state_ = State::TrampolineDip;
                    step_dip(trampolines);
                } else {
                    state_ = State::TrampolineRise;
                }
            }
            return;
        }

        case State::TrampolineDip: {
            state_sec_ += dt_sec;
            step_dip(trampolines);
            return;
        }

        case State::TrampolineRise: {
            const double prev_uy = uy_;
            uy_ -= shaft_speed_px_per_sec_ * dt_sec;
            anim_sec_ += dt_sec;

            if (shaft_idx_ < layout.shafts.size()) {
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                for (int f = 0; sh.bottom_floor_uy - kFloorSpacing * f >= sh.top_floor_uy - 1e-6; ++f) {
                    const double fl_uy = sh.bottom_floor_uy - static_cast<double>(f) * kFloorSpacing;
                    const double win_top = fl_uy - 4.0;
                    const double win_bot = fl_uy - 0.5;
                    const bool crossed = (uy_ >= win_top && uy_ <= win_bot)
                                         || (prev_uy > win_bot && uy_ < win_top);
                    if (!crossed) {
                        continue;
                    }
                    // Rising he leaves at the first floor not below Mappy; after
                    // a ceiling bounce only at the floor under that ceiling.
                    const bool leave = ceiling_exit_
                        ? (std::abs(fl_uy - ceiling_exit_uy_) <= 2.0)
                        : (fl_uy <= mappy_uy + 0.5);
                    if (!leave) {
                        continue;
                    }
                    int want_dir = (mappy_wx >= sh.actor_center_wx) ? 1 : -1;
                    int fl_idx = find_exit_floor_segment(layout, sh, want_dir, fl_uy);
                    if (fl_idx < 0) {
                        want_dir = -want_dir;
                        fl_idx = find_exit_floor_segment(layout, sh, want_dir, fl_uy);
                    }
                    if (fl_idx >= 0) {
                        target_floor_uy_ = fl_uy;
                        arc_origin_wx_ = sh.actor_center_wx;
                        arc_origin_uy_ = fl_uy - 3.0;
                        arc_dir_ = want_dir;
                        facing_right_ = (arc_dir_ > 0);
                        state_ = State::BounceToFloor;
                        state_sec_ = 0.0;
                        return;
                    }
                }

                if (uy_ <= sh.ceiling_bounce_uy) {
                    ceiling_exit_ = true;
                    ceiling_exit_uy_ = sh.ceiling_bounce_uy + kCeilingToFloorUy;
                    ceil_base_uy_ = uy_;
                    state_ = State::CeilingBounce;
                    state_sec_ = 0.0;
                }
            }
            return;
        }

        case State::CeilingBounce: {
            state_sec_ += dt_sec;
            const double t = std::min(1.0, state_sec_ / kCeilingBounceDurationSec);
            uy_ = ceil_base_uy_ + interpolate_1d(kCeilingBounceDy, t * (kCeilingBounceDy.size() - 1));
            if (state_sec_ + 1e-9 >= kCeilingBounceDurationSec) {
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                wx_ = sh.actor_center_wx;
                uy_ += shaft_speed_px_per_sec_ * kSimStepSec;
                chimney_drop_ = false;
                state_ = State::ShaftFall;
                state_sec_ = 0.0;
            }
            return;
        }

        case State::BounceToFloor: {
            state_sec_ += dt_sec;
            const double t = std::min(1.0, state_sec_ / kBounceDurationSec);
            const Vec2d off = interpolate_2d(kBounceArc, t * (kBounceArc.size() - 1));
            wx_ = arc_origin_wx_ + arc_dir_ * off.x;
            uy_ = arc_origin_uy_ + off.y;
            if (state_sec_ + 1e-9 >= kBounceDurationSec) {
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                wx_ = sh.actor_center_wx + arc_dir_ * 18.0;
                uy_ = target_floor_uy_;
                move_dir_ = arc_dir_;  // the side he left by, chosen towards Mappy
                facing_right_ = (move_dir_ > 0);
                state_ = State::Walk;
                state_sec_ = 0.0;
                ceiling_exit_ = false;
            }
            return;
        }
    }
}

void GosenzoActor::step_dip(std::vector<Trampoline>& trampolines) {
    const TrampolineDipPath::Step st = dip_path_.step(trampolines[shaft_idx_], false, uy_);
    uy_ = st.uy;
    if (st.ended) {
        state_ = State::TrampolineRise;
        state_sec_ = 0.0;
    }
}

const char* GosenzoActor::state_name() const {
    switch (state_) {
        case State::Inactive: return "inactive";
        case State::Walk: return "walk";
        case State::HopOffLedge: return "hop_off_ledge";
        case State::ShaftFall: return "shaft_fall";
        case State::TrampolineDip: return "trampoline_dip";
        case State::TrampolineRise: return "trampoline_rise";
        case State::CeilingBounce: return "ceiling_bounce";
        case State::BounceToFloor: return "bounce_to_floor";
        case State::DoorPause: return "door_pause";
        case State::Stand: return "stand";
        case State::TrapFall: return "trap_fall";
    }
    return "unknown";
}

void GosenzoActor::emit_draw(FrameDrawList& out, const Camera& cam) const {
    if (state_ == State::Inactive) {
        return;
    }
    // Set up at the top of the chimney, the coin is first drawn once it has moved.
    if (state_ == State::ShaftFall && anim_sec_ < kTimeEpsilon) {
        return;
    }
    // The coin's x is the game's; its picture sits a pixel to the right of it. Its position has
    // a fraction: the picture is at the whole pixels.
    const double sx = cam.sprite_to_screen_x(std::floor(wx_ + 1e-6) + 1.0);
    if (sx + 16.0 <= 0.0 || sx >= kRefW) {
        return;
    }

    int sp = 0;
    switch (state_) {
        case State::Walk:
        case State::DoorPause:
            sp = static_cast<int>(std::floor(anim_sec_ / kSpinAnimStepSec + 1e-6)) & 3;
            break;

        case State::HopOffLedge:
        case State::BounceToFloor:
            sp = 7;
            break;

        case State::Stand:  // a landing keeps the pose of the fall until the walk
        case State::ShaftFall:
        case State::TrapFall: {
            // The fall turns between two pictures: the first for a step, the second for three,
            // then four steps each, counted from the coin's first move.
            const int k = static_cast<int>(std::floor(anim_sec_ / kSimStepSec + 1e-6)) - 1;
            sp = (k <= 0) ? 4 : 4 + ((k / 4 + 1) & 1);
            break;
        }

        case State::TrampolineDip:
        case State::TrampolineRise:
        case State::CeilingBounce:
            sp = 4;
            break;

        default:
            sp = 0;
            break;
    }

    ImageDrawCmd cmd;
    cmd.image = "sprites/gosenzo";
    cmd.frame_index = sp;
    cmd.frame_w = 16;
    cmd.rel_x = sx / kRefW;
    cmd.rel_y = Camera::to_rel_y(std::floor(uy_ + 1e-6));
    cmd.flip_h = (state_ == State::HopOffLedge || state_ == State::BounceToFloor) && (arc_dir_ > 0);
    out.sprites.push_back(std::move(cmd));
}

}  // namespace mappy
