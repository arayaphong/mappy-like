#include "world/mappy_actor.hpp"

#include "core/constants.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace mappy {

namespace {

struct Vec2 {
    double x;
    double y;
};

// Unified 21-point ledge hop arc relative to (arc_origin_wx_, arc_origin_uy_) * arc_dir_.
constexpr std::array<Vec2, 21> kHopArc = {{
    {0.0, 0.0},   {1.0, 0.0},   {1.0, -1.0},  {1.0, -2.0},  {2.0, -3.0},
    {2.0, -4.0},  {3.0, -5.0},  {4.0, -6.0},  {5.0, -6.0},  {6.0, -7.0},
    {7.0, -7.0},  {8.0, -7.0},  {9.0, -7.0},  {10.0, -7.0}, {11.0, -6.0},
    {12.0, -6.0}, {13.0, -5.0}, {14.0, -4.0}, {14.0, -3.0}, {15.0, -2.0},
    {15.0, -1.0},
}};

// Unified 19-point shaft-exit parabolic arc onto floor (touchdown at +18, +3).
constexpr std::array<Vec2, 19> kBounceArc = {{
    {1.0, -1.0},  {2.0, -2.0},  {3.0, -2.0},  {4.0, -3.0},  {5.0, -3.0},
    {6.0, -4.0},  {7.0, -4.0},  {8.0, -4.0},  {9.0, -4.0},  {10.0, -4.0},
    {11.0, -4.0}, {12.0, -3.0}, {13.0, -3.0}, {14.0, -3.0}, {15.0, -2.0},
    {16.0, -1.0}, {16.0, 0.0},  {17.0, 1.0},  {17.0, 2.0},
}};

// Landing on a red trampoline (knowledge/maps/states.yaml trampoline.bounces 3 -> 4
// and any -> 0, mappy.y in state FallThrough): from the contact height he sinks 3,
// then 2 (the count becomes 4, torn), then falls at 2 px a step from an even height;
// at the bottom edge he is out, a miss like being caught, and the count goes back to 0.
constexpr double kFallThroughFirstDy = 3.0;
constexpr double kFallThroughSecondDy = 2.0;
constexpr double kFallThroughFallDy = 2.0;
constexpr double kFallThroughOutUy = 256.0;
// The ground floor: the dip tables below are written for a trampoline in it and shift with
// the floor of the trampoline in use.
constexpr double kGroundFloorUy = 240.0;

// Where a fall through a torn trampoline ends: below the screen under the ground floor, on
// the floor below for a trampoline higher up (measured: round 8, row 22 -> uy 208).
double fall_out_uy_for(const TrampolineShaftDef& sh) {
    return sh.bottom_floor_uy >= kGroundFloorUy - 1.0 ? kFallThroughOutUy : sh.bottom_floor_uy + 32.0;
}
// Hopping straight from Floor 0 the fall starts one step above the contact height.
constexpr double kDeepContactDy = 2.0;

// Shallow trampoline dip after falling down a shaft (4 steps from uy=241; the rise starts at 247).
constexpr std::array<double, 4> kShallowDipY = {241.0, 243.0, 245.0, 247.0};
constexpr std::array<double, 4> kShallowDipLevel = {0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0};

// Deep trampoline dip when hopping off Floor 0 directly onto the trampoline (6 steps from uy=242).
constexpr std::array<double, 6> kDeepDipY = {242.0, 245.0, 247.0, 249.0, 251.0, 251.0};
constexpr std::array<double, 6> kDeepDipLevel = {0.0, 0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0, 2.0 / 3.0};

constexpr std::array<double, 6> kTrampolineRiseDip = {
    1.0 / 3.0, 0.0, -1.0 / 3.0, -2.0 / 3.0, -1.0 / 3.0, 0.0
};
// After a shallow dip the rise starts one level lower.
constexpr std::array<double, 7> kShallowRiseDip = {
    2.0 / 3.0, 1.0 / 3.0, 0.0, -1.0 / 3.0, -2.0 / 3.0, -1.0 / 3.0, 0.0
};

// CeilingBounce: 11-step cumulative dy from the height where the ceiling was met; the fall
// then starts 1 px lower.
constexpr std::array<double, 11> kCeilingBounceDy = {
    -2.0, -3.0, -4.0, -5.0, -5.0, -5.0, -5.0, -4.0, -3.0, -2.0, 0.0
};
constexpr double kCeilingFallDy = 1.0;

// WallRebound, one point a step from where the rise was caught, toward the wall (px): the
// start of the floor arc, a step held at the wall, back again, then the fall down the shaft
// (states.yaml mappy.state 9-10 -> 8 or 11).
constexpr std::array<Vec2, 10> kWallReboundArc = {{
    {1.0, -1.0}, {2.0, -2.0}, {3.0, -2.0}, {4.0, -3.0}, {5.0, -3.0},
    {5.0, -3.0},
    {4.0, -2.0}, {3.0, -2.0}, {2.0, -1.0}, {1.0, 0.0},
}};
// The fall after it starts this far below where the rise was caught.
constexpr double kWallReboundFallDy = 3.0;

constexpr double kWalkSpeedPxPerSec = 1.0 / kSimStepSec;
constexpr double kShaftSpeedPxPerSec = 2.0 / kSimStepSec;
constexpr double kHopDurationSec = static_cast<double>(kHopArc.size()) * kSimStepSec;
constexpr double kBounceDurationSec = static_cast<double>(kBounceArc.size()) * kSimStepSec;
constexpr double kBounceResetSec = static_cast<double>(kBounceArc.size() - 1) * kSimStepSec;
constexpr double kCeilingBounceDurationSec = static_cast<double>(kCeilingBounceDy.size()) * kSimStepSec;
constexpr double kWallReboundDurationSec = static_cast<double>(kWallReboundArc.size()) * kSimStepSec;
constexpr double kShallowDipDurationSec = static_cast<double>(kShallowDipY.size()) * kSimStepSec;
constexpr double kDeepDipDurationSec = static_cast<double>(kDeepDipY.size()) * kSimStepSec;
constexpr double kWaveTriggerSec = 2.0 * kSimStepSec;
constexpr double kRiseReboundSec = 5.0 * kSimStepSec;
constexpr double kShallowRiseReboundSec = 6.0 * kSimStepSec;
constexpr double kRiseStallDurationSec = 2.5 * kSimStepSec;
// Standing pose and the counter a landing leaves (states.yaml draw rule mappy.stand_pose,
// variable mappy.anim_counter).
constexpr int kStandPose = 1;
constexpr int kWalkCounterAfterLanding = 1;

template <std::size_t N>
Vec2 sample_curve(const std::array<Vec2, N>& pts, double elapsed_sec) {
    const double step = elapsed_sec / kSimStepSec;
    if (step <= 0.0) {
        return pts.front();
    }
    const double max_idx = static_cast<double>(N - 1);
    if (step >= max_idx) {
        return pts.back();
    }
    const std::size_t i0 = std::min<std::size_t>(N - 2, static_cast<std::size_t>(std::floor(step)));
    const double frac = step - static_cast<double>(i0);
    return Vec2{
        pts[i0].x + (pts[i0 + 1].x - pts[i0].x) * frac,
        pts[i0].y + (pts[i0 + 1].y - pts[i0].y) * frac,
    };
}

template <std::size_t N>
double sample_scalar(const std::array<double, N>& vals, double elapsed_sec) {
    const double step = elapsed_sec / kSimStepSec;
    if (step <= 0.0) {
        return vals.front();
    }
    const double max_idx = static_cast<double>(N - 1);
    if (step >= max_idx) {
        return vals.back();
    }
    const std::size_t i0 = std::min<std::size_t>(N - 2, static_cast<std::size_t>(std::floor(step)));
    const double frac = step - static_cast<double>(i0);
    return vals[i0] + (vals[i0 + 1] - vals[i0]) * frac;
}

bool shaft_has_floor_on_side(const TrampolineShaftDef& sh, int dir) {
    return (dir < 0) ? sh.has_left_floors : sh.has_right_floors;
}

}  // namespace

void MappyActor::reset() {
    state_ = State::Hidden;
    wx_ = 0.0;
    uy_ = 240.0;
    facing_right_ = true;
    floor_index_ = 0;
    walk_counter_ = 0;
    walk_pose_ = 0;
    walk_step_accum_sec_ = 0.0;
    state_sec_ = 0.0;
    moving_visual_ = false;
    pose_override_ = -1;
    shaft_idx_ = 0;
    arc_origin_wx_ = 0.0;
    arc_origin_uy_ = 176.0;
    arc_dir_ = 1;
    fall_start_uy_ = 178.0;
    fall_contact_step_ = 0;
    dip_from_floor0_ = false;
    target_floor_idx_ = 0;
    bounce_base_uy_ = 240.0;
    rise_aim_dir_ = 0;
    rise_stall_sec_ = 0.0;
    rise_exit_ready_ = false;
    rise_bounced_ = false;
    landing_reset_done_ = false;
    fell_through_ = false;
    landed_on_trampoline_ = false;
    land_points_next_step_ = false;
    entry_ledge_enabled_ = false;
    entry_jump_ = false;
    entry_shown_ = ShownPose{};
    ceiling_base_uy_ = 64.0;
    walk_speed_px_per_sec_ = kWalkSpeedPxPerSec;
    shaft_speed_px_per_sec_ = kShaftSpeedPxPerSec;
}

void MappyActor::set_speeds(double walk_px_per_sec, double shaft_px_per_sec) {
    walk_speed_px_per_sec_ = walk_px_per_sec;
    shaft_speed_px_per_sec_ = shaft_px_per_sec;
}

void MappyActor::spawn(double wx, double uy, bool facing_right, int floor_index) {
    const double saved_walk = (walk_speed_px_per_sec_ > 0.0) ? walk_speed_px_per_sec_ : kWalkSpeedPxPerSec;
    const double saved_shaft = (shaft_speed_px_per_sec_ > 0.0) ? shaft_speed_px_per_sec_ : kShaftSpeedPxPerSec;
    reset();
    walk_speed_px_per_sec_ = saved_walk;
    shaft_speed_px_per_sec_ = saved_shaft;
    state_ = State::OnFloor;
    turn_shows_late_ = false;
    wx_ = wx;
    uy_ = uy;
    facing_right_ = facing_right;
    floor_index_ = floor_index;
}

bool MappyActor::lands_on_broken(const Trampoline& trampoline) {
    // states.yaml trampoline.bounces 3 -> 4: Mappy on a red trampoline does not bounce;
    // the bounce he marks there is counted one step after contact (FallThrough), so it
    // reads 4 (torn). A trampoline already at 4 does not hold him either.
    return trampoline.bounce_count() >= 3;
}

double MappyActor::fall_through_uy(int step) const {
    // step counts from the contact step (fall_contact_step_ is 1 after a hop from Floor 0).
    const int k = step - fall_contact_step_;
    if (k < 0) {
        return fall_start_uy_ - kDeepContactDy;
    }
    if (k == 0) {
        return fall_start_uy_ + kFallThroughFirstDy;
    }
    const double second = fall_start_uy_ + kFallThroughFirstDy + kFallThroughSecondDy;
    if (k == 1) {
        return second;
    }
    const double even = 2.0 * std::floor(second / 2.0);
    return std::min(fall_out_uy_, even + kFallThroughFallDy * static_cast<double>(k - 1));
}

void MappyActor::walk_anim_step() {
    // states.yaml mappy.anim_counter: one count a step; when bit 1 of the count is set
    // it jumps 4 more and the pose becomes bits 2-3, so the pose changes on two steps of
    // every four (poses 2 and 3 look like 0 and 1).
    walk_counter_ = (walk_counter_ + 1) & 0xFF;
    if ((walk_counter_ & 0x02) != 0) {
        walk_counter_ = (walk_counter_ + 4) & 0xFF;
        walk_pose_ = (walk_counter_ & 0x0C) >> 2;
        turn_shows_late_ = false;
    }
}

void MappyActor::set_pose_override(int sp) {
    pose_override_ = sp;
}

void MappyActor::clear_pose_override() {
    pose_override_ = -1;
}

int MappyActor::find_exit_floor_segment(const MansionLayout& layout,
                                        const TrampolineShaftDef& sh,
                                        int dir,
                                        double target_uy) const {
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

int MappyActor::find_floor_segment_at(const MansionLayout& layout, double wx, double uy) const {
    for (std::size_t i = 0; i < layout.floors.size(); ++i) {
        const FloorSegment& f = layout.floors[i];
        if (std::abs(f.uy - uy) <= 2.0 && wx + 2.0 >= f.x_min && wx - 2.0 <= f.x_max) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

void MappyActor::update(double dt_sec,
                        const PlayerInput& input,
                        const MansionLayout& layout,
                        const std::vector<Door>& doors,
                        std::vector<Trampoline>& mansion_trampolines,
                        std::vector<std::string>& sfx_out) {
    // On the way in his jump leaves the trampoline as it is (a copy takes it).
    std::vector<Trampoline>& trampolines = entry_jump_ ? entry_trampolines_ : mansion_trampolines;
    walk_dir_ = 0;
    landed_on_trampoline_ = land_points_next_step_;
    land_points_next_step_ = false;
    if (state_ != State::OnFloor) {
        turn_shows_late_ = false;
    }
    if (state_ == State::Hidden || dt_sec <= 0.0) {
        return;
    }
    if (entry_ledge_enabled_) {
        entry_shown_ = ShownPose{wx_, uy_, pose_index(), facing_right_, true};
    }

    switch (state_) {
        case State::Hidden:
            return;

        case State::OnFloor: {
            if (input.move_x == 0) {
                moving_visual_ = false;
                walk_pose_ = kStandPose;
                return;
            }
            if (facing_right_ != (input.move_x > 0)) {
                // A turn on the floor shows from his next change of walking pose.
                turn_shows_late_ = !turn_shows_late_;
            }
            facing_right_ = (input.move_x > 0);
            moving_visual_ = true;
            walk_step_accum_sec_ += dt_sec;
            while (walk_step_accum_sec_ + kTimeEpsilon >= kSimStepSec) {
                walk_step_accum_sec_ -= kSimStepSec;
                walk_anim_step();
            }

            double next_wx = wx_ + input.move_x * walk_speed_px_per_sec_ * dt_sec;

            // Closed-door horizontal blocking on the current floor.
            for (const Door& d : doors) {
                if (!d.is_closed() || std::abs(d.floor_uy() - uy_) >= 6.0) {
                    continue;
                }
                const double h_wx = d.hinge_wx();
                if (input.move_x < 0 && wx_ >= h_wx + 4.0 - 1e-6 && next_wx < h_wx + 4.0) {
                    next_wx = h_wx + 4.0;
                } else if (input.move_x > 0 && wx_ <= h_wx - 16.0 + 1e-6 && next_wx > h_wx - 16.0) {
                    next_wx = h_wx - 16.0;
                }
            }

            // Entry doorway ledge hop off right outer foundation into rightmost shaft.
            if (entry_ledge_enabled_ && input.move_x < 0 && std::abs(uy_ - layout.bottom_floor_uy) <= 2.0
                && !layout.shafts.empty() && wx_ >= 442.0 - 1e-6 && next_wx <= 442.0 + 1e-6) {
                shaft_idx_ = static_cast<std::size_t>(layout.entry_shaft);
                arc_origin_wx_ = 442.0;
                arc_origin_uy_ = uy_;
                arc_dir_ = -1;
                wx_ = arc_origin_wx_;
                entry_jump_ = true;
                entry_trampolines_ = mansion_trampolines;
                state_ = State::HopOffLedge;
                state_sec_ = 0.0;
                return;
            }

            // General multi-shaft ledge hop trigger on either side of any floor column.
            const int fl_idx = find_floor_segment_at(layout, wx_, uy_);
            for (const TrampolineShaftDef& s : layout.shafts) {
                // Only the shaft open to this floor (shafts in one column serve different floors).
                if (uy_ < s.top_floor_uy - 2.0 || uy_ > s.bottom_floor_uy + 2.0) {
                    continue;
                }
                if (input.move_x < 0 && s.has_right_floors
                    && wx_ >= s.right_ledge_wx - 1e-6 && next_wx <= s.right_ledge_wx + 1e-6) {
                    shaft_idx_ = static_cast<std::size_t>(s.id);
                    arc_origin_wx_ = s.right_ledge_wx;
                    arc_origin_uy_ = uy_;
                    arc_dir_ = -1;
                    wx_ = arc_origin_wx_;
                    state_ = State::HopOffLedge;
                    state_sec_ = 0.0;
                    return;
                }
                if (input.move_x > 0 && s.has_left_floors
                    && wx_ <= s.left_ledge_wx + 1e-6 && next_wx >= s.left_ledge_wx - 1e-6) {
                    shaft_idx_ = static_cast<std::size_t>(s.id);
                    arc_origin_wx_ = s.left_ledge_wx;
                    arc_origin_uy_ = uy_;
                    arc_dir_ = 1;
                    wx_ = arc_origin_wx_;
                    state_ = State::HopOffLedge;
                    state_sec_ = 0.0;
                    return;
                }
            }

            if (fl_idx >= 0) {
                const FloorSegment& fl = layout.floors[static_cast<std::size_t>(fl_idx)];
                wx_ = std::clamp(next_wx, fl.x_min, fl.x_max);
                floor_index_ = fl_idx;
            } else {
                wx_ = next_wx;
            }
            walk_dir_ = input.move_x;
            return;
        }

        case State::HopOffLedge: {
            state_sec_ += dt_sec;
            if (state_sec_ + kTimeEpsilon >= kHopDurationSec) {
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                wx_ = sh.actor_center_wx;
                state_sec_ = 0.0;
                dip_shift_uy_ = sh.bottom_floor_uy - kGroundFloorUy;
                const bool from_own_floor = arc_origin_uy_ >= sh.bottom_floor_uy - 1.0;
                if (from_own_floor && lands_on_broken(trampolines[shaft_idx_])) {
                    state_ = State::FallThrough;
                    fall_out_uy_ = fall_out_uy_for(sh);
                    fall_start_uy_ = kDeepDipY[0] + dip_shift_uy_ + kDeepContactDy;
                    fall_contact_step_ = 1;
                    uy_ = fall_through_uy(0);
                } else if (from_own_floor) {
                    state_ = State::TrampolineDip;
                    // Straight off his own floor the hop ends in one step of falling first:
                    // the landing (and its points) comes with the next step.
                    land_points_next_step_ = !entry_jump_;
                    dip_from_floor0_ = true;
                    uy_ = kDeepDipY[0] + dip_shift_uy_;
                } else {
                    state_ = State::ShaftFall;
                    dip_from_floor0_ = false;
                    fall_pose_base_ = 0;
                    fall_start_uy_ = arc_origin_uy_ + 2.0;
                    uy_ = fall_start_uy_;
                }
            } else {
                const Vec2 off = sample_curve(kHopArc, state_sec_);
                wx_ = arc_origin_wx_ + arc_dir_ * off.x;
                uy_ = arc_origin_uy_ + off.y;
            }
            return;
        }

        case State::ShaftFall: {
            state_sec_ += dt_sec;
            const double next_uy = fall_start_uy_ + shaft_speed_px_per_sec_ * state_sec_;
            const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
            const double contact_uy = sh.tramp_uy - 21.0;  // 240.0 when trampoline is at 261.0
            dip_shift_uy_ = sh.bottom_floor_uy - kGroundFloorUy;
            if (next_uy + 1e-6 >= contact_uy && lands_on_broken(trampolines[shaft_idx_])) {
                state_ = State::FallThrough;
                fall_out_uy_ = fall_out_uy_for(sh);
                state_sec_ = 0.0;
                fall_start_uy_ = contact_uy;
                fall_contact_step_ = 0;
                uy_ = fall_through_uy(0);
            } else if (next_uy + 1e-6 >= contact_uy) {
                fall_pose_count_ =
                    fall_pose_base_ + static_cast<int>(std::floor((state_sec_ - dt_sec) / kSimStepSec + 1e-6));
                state_ = State::TrampolineDip;
                landed_on_trampoline_ = !entry_jump_;
                dip_from_floor0_ = false;
                state_sec_ = 0.0;
                uy_ = kShallowDipY[0] + dip_shift_uy_;
                trampolines[shaft_idx_].set_dip(kShallowDipLevel[0]);
            } else {
                uy_ = next_uy;
            }
            return;
        }

        case State::TrampolineDip: {
            const double prev_sec = state_sec_;
            state_sec_ += dt_sec;
            if (prev_sec + kTimeEpsilon < kWaveTriggerSec && state_sec_ + kTimeEpsilon >= kWaveTriggerSec) {
                trampolines[shaft_idx_].trigger_bounce_wave();
            }
            const double dip_dur_sec = dip_from_floor0_ ? kDeepDipDurationSec : kShallowDipDurationSec;
            if (state_sec_ + kTimeEpsilon >= dip_dur_sec) {
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                state_ = State::TrampolineRise;
                state_sec_ = 0.0;
                rise_stall_sec_ = 0.0;
                rise_aim_dir_ = 0;
                rise_latch_sec_ = 0.0;
                rise_exit_ready_ = false;
                rise_bounced_ = false;
                facing_right_ = sh.has_right_floors && !sh.has_left_floors;
                trampolines[shaft_idx_].set_dip(dip_from_floor0_ ? kTrampolineRiseDip[0] : kShallowRiseDip[0]);
                sfx_out.emplace_back("sfx_trampoline");
                if ((entry_jump_ || dip_from_floor0_) && input.move_x != 0) {
                    // After the deep dip (the hop off his own floor, or the jump in) the last dip
                    // step is the bounce's own first step: with a direction held, this one
                    // latches it instead of moving. After a shaft fall the rise latches on the
                    // next step, below.
                    rise_aim_dir_ = (input.move_x > 0) ? 1 : -1;
                    facing_right_ = (rise_aim_dir_ > 0);
                    rise_latch_sec_ = kSimStepSec;
                    return;
                }
                uy_ = (dip_from_floor0_ ? 249.0 : 247.0) + dip_shift_uy_;
                return;
            }
            if (dip_from_floor0_) {
                uy_ = sample_scalar(kDeepDipY, state_sec_) + dip_shift_uy_;
                trampolines[shaft_idx_].set_dip(sample_scalar(kDeepDipLevel, state_sec_));
            } else {
                uy_ = sample_scalar(kShallowDipY, state_sec_) + dip_shift_uy_;
                trampolines[shaft_idx_].set_dip(sample_scalar(kShallowDipLevel, state_sec_));
            }
            return;
        }

        case State::TrampolineRise: {
            state_sec_ += dt_sec;

            // Update trampoline rebound parabola for the first 5 steps, then increment bounce fatigue.
            if (state_sec_ + kTimeEpsilon < (dip_from_floor0_ ? kRiseReboundSec : kShallowRiseReboundSec)) {
                trampolines[shaft_idx_].set_dip(dip_from_floor0_ ? sample_scalar(kTrampolineRiseDip, state_sec_)
                                                                 : sample_scalar(kShallowRiseDip, state_sec_));
            } else if (!rise_bounced_) {
                // The rebound is over: the trampoline is left to anyone else who lands on it.
                trampolines[shaft_idx_].set_dip(0.0);
                rise_bounced_ = true;
                trampolines[shaft_idx_].increment_bounce();
            }

            const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];

            if (!rise_exit_ready_) {

                if (rise_aim_dir_ == 0 && input.move_x != 0) {
                    // Taking a direction costs the step: he holds his height on it.
                    rise_aim_dir_ = (input.move_x > 0) ? 1 : -1;
                    facing_right_ = (rise_aim_dir_ > 0);
                    rise_latch_sec_ += dt_sec;
                }

                const double base_uy = (dip_from_floor0_ ? 249.0 : 247.0) + dip_shift_uy_;
                const double candidate_uy = base_uy - shaft_speed_px_per_sec_ * (state_sec_ - rise_latch_sec_);

                // With a direction held and a floor on that side of the trampoline's own floor,
                // Mappy bounces out onto it even when a ceiling is just above (a shaft open to
                // one floor only: he leaves on the first step of the rise).
                const bool own_floor_exit = rise_aim_dir_ != 0
                    && find_exit_floor_segment(layout, sh, rise_aim_dir_, sh.bottom_floor_uy) >= 0
                    && candidate_uy >= sh.bottom_floor_uy - 7.0 - 1e-6;
                // The ceiling is looked for from where he is, before this step's rise: it is met
                // once his head is in the tile row under it, less than a pixel below the bounce height.
                if (!own_floor_exit && uy_ < sh.ceiling_bounce_uy + 1.0 - 1e-6) {
                    ceiling_pose_count_ = rise_pose_count();
                    state_ = State::CeilingBounce;
                    state_sec_ = 0.0;
                    ceiling_base_uy_ = uy_;
                    uy_ = ceiling_base_uy_ + kCeilingBounceDy[0];
                    return;
                }

                if (rise_aim_dir_ != 0) {
                    for (int f = 0; sh.bottom_floor_uy - 32.0 * f >= sh.top_floor_uy - 1e-6; ++f) {
                        const double fl_uy = sh.bottom_floor_uy - static_cast<double>(f) * 32.0;
                        const int fl_idx = find_exit_floor_segment(layout, sh, rise_aim_dir_, fl_uy);
                        if (f == 0) {
                            if (fl_idx >= 0 && candidate_uy - 1e-6 <= fl_uy - 5.0
                                && candidate_uy >= fl_uy - 7.0 - 1e-6) {
                                target_floor_idx_ = fl_idx;
                                bounce_base_uy_ = fl_uy;
                                arc_origin_wx_ = sh.actor_center_wx;
                                arc_origin_uy_ = fl_uy - 3.0;
                                arc_dir_ = rise_aim_dir_;
                                facing_right_ = (arc_dir_ > 0);
                                state_ = State::BounceToFloor;
                                state_sec_ = 0.0;
                                landing_reset_done_ = false;
                                wx_ = arc_origin_wx_ + arc_dir_ * kBounceArc[0].x;
                                uy_ = arc_origin_uy_ + kBounceArc[0].y;
                                return;
                            }
                            // No floor that side: the same exit starts and meets the wall.
                            if (fl_idx < 0 && candidate_uy - 1e-6 <= fl_uy - 5.0
                                && candidate_uy >= fl_uy - 7.0 - 1e-6) {
                                arc_origin_wx_ = sh.actor_center_wx;
                                arc_origin_uy_ = fl_uy - 3.0;
                                arc_dir_ = rise_aim_dir_;
                                state_ = State::WallRebound;
                                state_sec_ = 0.0;
                                wx_ = arc_origin_wx_ + arc_dir_ * kWallReboundArc[0].x;
                                uy_ = arc_origin_uy_ + kWallReboundArc[0].y;
                                return;
                            }
                        } else if (candidate_uy - 1e-6 <= fl_uy - 1.0
                                   && candidate_uy >= fl_uy - 4.0 - 1e-6) {
                            if (fl_idx >= 0) {
                                uy_ = fl_uy - 1.0;
                                bounce_base_uy_ = fl_uy;
                                target_floor_idx_ = fl_idx;
                                rise_stall_sec_ = dt_sec;
                                rise_exit_ready_ = true;
                                return;
                            }
                            arc_origin_wx_ = sh.actor_center_wx;
                            arc_origin_uy_ = fl_uy - 3.0;
                            arc_dir_ = rise_aim_dir_;
                            state_ = State::WallRebound;
                            state_sec_ = 0.0;
                            wx_ = arc_origin_wx_ + arc_dir_ * kWallReboundArc[0].x;
                            uy_ = arc_origin_uy_ + kWallReboundArc[0].y;
                            return;
                        }
                    }
                }
                uy_ = candidate_uy;
            } else {
                rise_stall_sec_ += dt_sec;
                if (rise_stall_sec_ + kTimeEpsilon < kRiseStallDurationSec) {
                    uy_ = bounce_base_uy_ - 3.0;
                } else {
                    arc_origin_wx_ = sh.actor_center_wx;
                    arc_origin_uy_ = bounce_base_uy_ - 3.0;
                    arc_dir_ = rise_aim_dir_;
                    facing_right_ = (arc_dir_ > 0);
                    state_ = State::BounceToFloor;
                    state_sec_ = 0.0;
                    landing_reset_done_ = false;
                    wx_ = arc_origin_wx_ + arc_dir_ * kBounceArc[0].x;
                    uy_ = arc_origin_uy_ + kBounceArc[0].y;
                }
            }
            return;
        }

        case State::CeilingBounce: {
            state_sec_ += dt_sec;
            if (state_sec_ + kTimeEpsilon >= kCeilingBounceDurationSec) {
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                state_ = State::ShaftFall;
                state_sec_ = 0.0;
                wx_ = sh.actor_center_wx;
                fall_start_uy_ = std::round(uy_) + kCeilingFallDy;
                uy_ = fall_start_uy_;
                facing_right_ = false;
                // The falling poses go on from the count before the bounce's first step.
                fall_pose_base_ = ceiling_pose_count_ - 1;
                return;
            }
            uy_ = ceiling_base_uy_ + sample_scalar(kCeilingBounceDy, state_sec_);
            return;
        }

        case State::WallRebound: {
            state_sec_ += dt_sec;
            if (state_sec_ + kTimeEpsilon >= kWallReboundDurationSec) {
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                state_ = State::ShaftFall;
                state_sec_ = 0.0;
                wx_ = sh.actor_center_wx;
                fall_start_uy_ = arc_origin_uy_ + kWallReboundFallDy;
                uy_ = fall_start_uy_;
                facing_right_ = false;
                fall_pose_base_ = 0;
                return;
            }
            const Vec2 off = sample_curve(kWallReboundArc, state_sec_);
            wx_ = arc_origin_wx_ + arc_dir_ * off.x;
            uy_ = arc_origin_uy_ + off.y;
            return;
        }

        case State::FallThrough: {
            state_sec_ += dt_sec;
            const int step = static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6));
            if (step >= fall_contact_step_ + 1 && trampolines[shaft_idx_].bounce_count() == 3) {
                trampolines[shaft_idx_].increment_bounce();
            }
            uy_ = fall_through_uy(step);
            if (!fell_through_ && uy_ + 1e-6 >= fall_out_uy_) {
                fell_through_ = true;
                trampolines[shaft_idx_].clear_count_keep_picture();
            }
            return;
        }

        case State::TrapFall: {
            state_sec_ += dt_sec;
            uy_ += shaft_speed_px_per_sec_ * dt_sec;
            if (uy_ + kTimeEpsilon >= trap_land_uy_) {
                uy_ = trap_land_uy_;
                fell_through_ = true;  // more than 16 px down onto a floor: a miss
            }
            return;
        }

        case State::BounceToFloor: {
            state_sec_ += dt_sec;
            if (!landing_reset_done_ && state_sec_ + kTimeEpsilon >= kBounceResetSec) {
                landing_reset_done_ = true;
                trampolines[shaft_idx_].reset_bounce();
            }
            if (state_sec_ + kTimeEpsilon >= kBounceDurationSec) {
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                const FloorSegment& fl = layout.floors[static_cast<std::size_t>(target_floor_idx_)];
                state_ = State::OnFloor;
                floor_index_ = target_floor_idx_;
                uy_ = fl.uy;
                if (entry_jump_) {
                    // Into the mansion he stays where the arc ended.
                    wx_ = arc_origin_wx_ + arc_dir_ * sample_curve(kBounceArc, kBounceDurationSec).x;
                    entry_jump_ = false;
                } else {
                    wx_ = sh.actor_center_wx + arc_dir_ * 18.0;
                }
                facing_right_ = (arc_dir_ > 0);
                // The landing step shows the first walk pose, then he stands or walks on.
                moving_visual_ = true;
                walk_pose_ = 0;
                walk_counter_ = kWalkCounterAfterLanding;
                walk_step_accum_sec_ = 0.0;
                state_sec_ = 0.0;
                return;
            }
            const Vec2 off = sample_curve(kBounceArc, state_sec_);
            wx_ = arc_origin_wx_ + arc_dir_ * off.x;
            uy_ = arc_origin_uy_ + off.y;
            return;
        }
    }
}

void MappyActor::begin_trap_fall(double land_uy) {
    state_ = State::TrapFall;
    state_sec_ = 0.0;
    moving_visual_ = false;
    trap_land_uy_ = land_uy;
    uy_ += shaft_speed_px_per_sec_ * kSimStepSec;  // the first drop is in the step he steps on it
}

const char* MappyActor::state_name() const {
    switch (state_) {
        case State::Hidden: return "hidden";
        case State::OnFloor: return "on_floor";
        case State::HopOffLedge: return "hop_off_ledge";
        case State::ShaftFall: return "shaft_fall";
        case State::TrampolineDip: return "trampoline_dip";
        case State::TrampolineRise: return "trampoline_rise";
        case State::CeilingBounce: return "ceiling_bounce";
        case State::WallRebound: return "wall_rebound";
        case State::BounceToFloor: return "bounce_to_floor";
        case State::FallThrough: return "fall_through";
        case State::TrapFall: return "trap_fall";
    }
    return "unknown";
}

namespace {
// Falling pose for a count of steps: 4 and 5 by turns every 4 steps.
int fall_pose(int step) {
    return (step == 0) ? 4 : (((step / 4) & 1) ? 4 : 5);
}
}  // namespace

double MappyActor::shaft_lead_uy(double dt_sec) const {
    if (state_ == State::ShaftFall) {
        return uy_ + shaft_speed_px_per_sec_ * dt_sec;
    }
    if (state_ == State::TrampolineRise && !rise_exit_ready_ && rise_aim_dir_ == 0) {
        return uy_ - shaft_speed_px_per_sec_ * dt_sec;
    }
    return uy_;
}

int MappyActor::rise_pose_count() const {
    const int step = static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6));
    // From a shaft fall the count goes on from where the dip held it.
    return dip_from_floor0_ ? step + 1 : fall_pose_count_ + step;
}

int MappyActor::pose_index() const {
    int sp = 1;
    if (pose_override_ >= 0) {
        sp = pose_override_;
    } else if (entry_jump_ && state_ != State::TrampolineDip) {
        sp = (state_ == State::HopOffLedge) ? 8 : 9;
    } else {
        switch (state_) {
            case State::Hidden:
                return sp;

            case State::OnFloor:
                sp = moving_visual_ ? walk_pose_ : kStandPose;
                break;

            case State::HopOffLedge:
            case State::BounceToFloor:
            case State::WallRebound:
                sp = 7;
                break;

            case State::ShaftFall: {
                const int step = static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6));
                sp = fall_pose(fall_pose_base_ + step);
                break;
            }

            case State::FallThrough:
            case State::TrapFall: {
                const int step = static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6));
                sp = fall_pose(step);
                break;
            }

            case State::TrampolineDip:
                sp = dip_from_floor0_ ? 4 : fall_pose(fall_pose_count_);
                break;

            case State::CeilingBounce:
                // The count holds through the bounce.
                sp = fall_pose(ceiling_pose_count_);
                break;

            case State::TrampolineRise:
                // With a direction taken he is leaving the shaft (7); with none the falling
                // poses go on, 4 and 5 by turns every 4 steps.
                sp = (rise_exit_ready_ || rise_aim_dir_ != 0) ? 7 : fall_pose(rise_pose_count());
                break;
        }
    }

    return sp;
}

void MappyActor::emit_draw(FrameDrawList& out, const Camera& cam) const {
    if (state_ == State::Hidden) {
        return;
    }
    double wx = wx_;
    double uy = uy_;
    int sp = 0;
    bool flip = facing_right_;
    if (state_ == State::OnFloor && turn_shows_late_ && pose_override_ < 0) {
        flip = !flip;
    }
    if (entry_ledge_enabled_) {
        // Outside the mansion, until he stands inside, he is shown a frame late
        // and 2 px further right.
        if (!entry_shown_.valid) {
            return;
        }
        wx = entry_shown_.wx + 2.0;
        uy = entry_shown_.uy;
        sp = entry_shown_.sp;
        flip = entry_shown_.flip;
    } else {
        sp = pose_index();
        if ((state_ == State::ShaftFall || state_ == State::FallThrough || state_ == State::TrapFall)
            && state_sec_ + kTimeEpsilon >= kSimStepSec) {
            flip = false;  // the falling poses are drawn unflipped after the first step
        }
        if ((sp == 4 || sp == 5)
            && ((!dip_from_floor0_ && (state_ == State::TrampolineDip || state_ == State::TrampolineRise))
                || state_ == State::CeilingBounce)) {
            flip = false;  // so are they through the bounce that ends a shaft fall
        }
    }
    const double sx = cam.player_to_screen_x(wx);
    if (sx + 16.0 <= 0.0 || sx >= kRefW) {
        return;
    }

    ImageDrawCmd cmd;
    cmd.image = "sprites/mappy";
    cmd.frame_index = sp;
    cmd.frame_w = 16;
    cmd.rel_x = sx / kRefW;
    cmd.rel_y = Camera::to_rel_y(uy);
    cmd.flip_h = (sp >= 12) ? false : flip;
    out.sprites.push_back(std::move(cmd));
}

}  // namespace mappy
