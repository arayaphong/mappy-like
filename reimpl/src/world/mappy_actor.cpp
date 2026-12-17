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
// the floor below for a trampoline higher up (measured: round 8, row 22 -> uy 208). An intact
// next lower trampoline beyond that point must still be reached; a torn one does not extend the
// fall to another trampoline farther below.
double fall_out_uy_for(const MansionLayout& layout, std::size_t shaft_idx,
                       const std::vector<Trampoline>& trampolines) {
    const TrampolineShaftDef& origin = layout.shafts[shaft_idx];
    double out_uy = origin.bottom_floor_uy >= kGroundFloorUy - 1.0
        ? kFallThroughOutUy : origin.bottom_floor_uy + 32.0;
    const double origin_contact_uy = origin.tramp_uy - 21.0;
    double next_contact_uy = 0.0;
    const Trampoline* next = nullptr;
    for (std::size_t i = 0; i < layout.shafts.size() && i < trampolines.size(); ++i) {
        if (i == shaft_idx) {
            continue;
        }
        const TrampolineShaftDef& sh = layout.shafts[i];
        const double contact_uy = sh.tramp_uy - 21.0;
        if (std::abs(origin.actor_center_wx - sh.actor_center_wx) > 3.0
            || contact_uy <= origin_contact_uy + 1e-6
            || (next != nullptr && contact_uy >= next_contact_uy - 1e-6)) {
            continue;
        }
        next = &trampolines[i];
        next_contact_uy = contact_uy;
    }
    if (next != nullptr && !next->is_broken() && next_contact_uy >= out_uy - 1e-6) {
        out_uy = kFallThroughOutUy;
    }
    return out_uy;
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

constexpr double kWalkSpeedPxPerSec = 1.0 / kSimStepSec;
constexpr double kShaftSpeedPxPerSec = 2.0 / kSimStepSec;
constexpr double kHopDurationSec = static_cast<double>(kHopArc.size()) * kSimStepSec;
constexpr double kBounceDurationSec = static_cast<double>(kBounceArc.size()) * kSimStepSec;
// The count of the trampoline he left is cleared as he lands on the floor.
constexpr double kBounceResetSec = static_cast<double>(kBounceArc.size()) * kSimStepSec;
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

// Pushed back by a door, one point a step (px, the same path as the cats').
constexpr std::array<double, 15> kDoorKnockDx = {
    0.0, 1.0, 8.0, 12.0, 16.0, 20.0, 24.0, 28.0,
    30.0, 32.0, 34.0, 35.0, 36.0, 37.0, 38.0,
};
constexpr std::array<int, 15> kDoorKnockCounter = {
    0, 0, 4, 3, 2, 1, 3, 2, 1, 4, 3, 2, 1, 0xFD, 0xFD,
};
constexpr int kWalkCounterAfterLanding = 1;
// The knock-back's own count runs down and leaves this, so his first step shows pose 0.
constexpr int kWalkCounterAfterKnock = 0xFD;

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
    knock_hop_ = false;
    opening_knock_dir_ = 0;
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
    dip_landing_pending_ = false;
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

void MappyActor::test_place_on_floor(double wx, double uy, bool facing_right) {
    reset();
    wx_ = wx;
    uy_ = uy;
    facing_right_ = facing_right;
    state_ = State::OnFloor;
}

void MappyActor::test_start_shaft_fall(int shaft, double wx, double uy) {
    reset();
    shaft_idx_ = static_cast<std::size_t>(shaft);
    wx_ = wx;
    uy_ = uy;
    fall_start_uy_ = uy;
    state_ = State::ShaftFall;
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
    const double step_dy = shaft_speed_px_per_sec_ * kSimStepSec;
    return std::min(fall_out_uy_, even + step_dy * static_cast<double>(k - 1));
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

void MappyActor::begin_rise(const MansionLayout& layout) {
    // The dip is over (state 7): he stays at this height this step; the next one latches a
    // held direction or rises.
    const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
    state_ = State::TrampolineRise;
    state_sec_ = 0.0;
    rise_stall_sec_ = 0.0;
    rise_aim_dir_ = 0;
    rise_latch_sec_ = 0.0;
    rise_exit_ready_ = false;
    rise_bounced_ = false;
    rise_base_uy_ = uy_;
    rise_facing_right_ = sh.has_right_floors && !sh.has_left_floors;
    if (!dip_from_floor0_) {
        facing_right_ = rise_facing_right_;
    }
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
    door_held_col_ = -1;
    landed_on_trampoline_ = land_points_next_step_;
    land_points_next_step_ = false;
    if (state_ != State::OnFloor) {
        turn_shows_late_ = false;
    }
    if (state_ != State::ShaftFall && state_ != State::TrampolineDip
        && state_ != State::TrampolineRise && state_ != State::WallRebound
        && state_ != State::FallThrough) {
        rebound_fall_ = false;
        fall_from_ceiling_ = false;
    }
    if (state_ == State::Hidden || dt_sec <= 0.0) {
        return;
    }
    if (entry_ledge_enabled_) {
        entry_shown_ = ShownPose{wx_, uy_, pose_index(), facing_right_, true};
    }

    rise_aim_taken_now_ = false;
    switch (state_) {
        case State::Hidden:
            return;

        case State::OnFloor: {
            pre_walk_counter_ = walk_counter_;
            pre_walk_flip_ = turn_shows_late_ ? !facing_right_ : facing_right_;
            if (opening_knock_dir_ != 0) {
                knock_dir_ = opening_knock_dir_;
                begin_door_knock();
                return;
            }
            knock_dir_ = door_knock_dir(doors, input.move_x == 0);
            if (knock_dir_ != 0) {
                begin_door_knock();
                return;
            }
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

            // Closed-door blocking on the current floor: the game looks at the tile column ahead
            // (his own column walking left, the one under his right edge walking right) and holds
            // him while it is a shut door's hinge column and his x within a column is at 6 or 7
            // walking left, or 2 or more walking right.
            {
                const int gx = static_cast<int>(std::floor(wx_ + 1.0 + 1e-6));
                const int ahead_col = (input.move_x < 0 ? gx : gx + 15) >> 3;
                for (const Door& d : doors) {
                    if (!d.is_closed() || std::abs(d.floor_uy() - uy_) >= 6.0) {
                        continue;
                    }
                    const int hinge_col = static_cast<int>(std::floor(d.hinge_wx() / 8.0 + 1e-6));
                    if (ahead_col == hinge_col && (gx & 7) >= (input.move_x < 0 ? 6 : 2)) {
                        door_held_col_ = hinge_col;
                        door_held_next_wx_ = next_wx;
                        next_wx = wx_;
                    }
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
            const double whole_next_wx = std::floor(next_wx + 1e-6);
            for (const TrampolineShaftDef& s : layout.shafts) {
                // Only the shaft open to this floor (shafts in one column serve different floors).
                if (uy_ < s.top_floor_uy - 2.0 || uy_ > s.bottom_floor_uy + 2.0) {
                    continue;
                }
                if (input.move_x < 0 && s.has_right_floors
                    && wx_ >= s.right_ledge_wx - 1e-6 && whole_next_wx <= s.right_ledge_wx + 1e-6) {
                    shaft_idx_ = static_cast<std::size_t>(s.id);
                    arc_origin_wx_ = next_wx;
                    arc_origin_uy_ = uy_;
                    arc_dir_ = -1;
                    wx_ = arc_origin_wx_;
                    state_ = State::HopOffLedge;
                    state_sec_ = 0.0;
                    return;
                }
                if (input.move_x > 0 && s.has_left_floors
                    && wx_ <= s.left_ledge_wx + 1e-6 && whole_next_wx >= s.left_ledge_wx - 1e-6) {
                    shaft_idx_ = static_cast<std::size_t>(s.id);
                    arc_origin_wx_ = next_wx;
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
                if (entry_jump_) {
                    wx_ = sh.actor_center_wx;
                } else {
                    wx_ = arc_origin_wx_ + arc_dir_ * kHopArc.back().x;
                }
                state_sec_ = 0.0;
                knock_hop_ = false;
                dip_shift_uy_ = sh.bottom_floor_uy - kGroundFloorUy;
                const bool from_own_floor = arc_origin_uy_ >= sh.bottom_floor_uy - 1.0;
                if (from_own_floor && lands_on_broken(trampolines[shaft_idx_])) {
                    state_ = State::FallThrough;
                    land_points_next_step_ = !entry_jump_;
                    fall_pose_count_ = 0;
                    fall_out_uy_ = fall_out_uy_for(layout, shaft_idx_, trampolines);
                    fall_start_uy_ = kDeepDipY[0] + dip_shift_uy_ + kDeepContactDy;
                    fall_contact_step_ = 1;
                    uy_ = fall_through_uy(0);
                } else if (from_own_floor) {
                    state_ = State::TrampolineDip;
                    // Straight off his own floor the hop ends in one step of falling first:
                    // the landing (and its points) comes with the next step.
                    land_points_next_step_ = !entry_jump_;
                    dip_from_floor0_ = true;
                    dip_landing_pending_ = true;
                    uy_ = sh.bottom_floor_uy + shaft_speed_px_per_sec_ * kSimStepSec;
                } else {
                    state_ = State::ShaftFall;
                    dip_from_floor0_ = false;
                    fall_pose_base_ = 0;
                    fall_start_uy_ = arc_origin_uy_ + shaft_speed_px_per_sec_ * kSimStepSec;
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
                fall_pose_count_ =
                    fall_pose_base_ + static_cast<int>(std::floor((state_sec_ - dt_sec) / kSimStepSec + 1e-6));
                state_ = State::FallThrough;
                landed_on_trampoline_ = !entry_jump_;  // the 4th landing still scores
                fall_out_uy_ = fall_out_uy_for(layout, shaft_idx_, trampolines);
                state_sec_ = 0.0;
                // The sink starts from where this step's fall took him (past the contact
                // height when the fall was already there, as after a wall rebound).
                fall_start_uy_ = std::max(contact_uy, std::floor(next_uy + 1e-6));
                fall_contact_step_ = 0;
                uy_ = fall_through_uy(0);
            } else if (next_uy + 1e-6 >= contact_uy) {
                fall_pose_count_ =
                    fall_pose_base_ + static_cast<int>(std::floor((state_sec_ - dt_sec) / kSimStepSec + 1e-6));
                state_ = State::TrampolineDip;
                landed_on_trampoline_ = !entry_jump_;
                dip_from_floor0_ = false;
                dip_landing_pending_ = false;
                state_sec_ = 0.0;
                uy_ = next_uy;
                dip_path_.begin(trampolines[shaft_idx_], false);
                const TrampolineDipPath::Step st = dip_path_.step(trampolines[shaft_idx_], true, uy_);
                uy_ = st.uy;
                if (st.ended) {
                    begin_rise(layout);
                }
            } else {
                uy_ = next_uy;
            }
            return;
        }

        case State::TrampolineDip: {
            state_sec_ += dt_sec;
            Trampoline& tr = trampolines[shaft_idx_];
            if (dip_landing_pending_) {
                // Off his own floor: this step falls one shaft step more and lands.
                dip_landing_pending_ = false;
                uy_ += shaft_speed_px_per_sec_ * kSimStepSec;
                dip_path_.begin(tr, false);
            }
            const TrampolineDipPath::Step st = dip_path_.step(tr, true, uy_);
            uy_ = st.uy;
            if (st.ended) {
                begin_rise(layout);
            }
            return;
        }

        case State::TrampolineRise: {
            if (dip_from_floor0_ && state_sec_ < kTimeEpsilon) {
                facing_right_ = rise_facing_right_;  // after the deep dip's last frame
            }
            state_sec_ += dt_sec;

            const TrampolineShaftDef sh = effective_rise_shaft(layout, shaft_idx_, trampolines);

            if (!rise_exit_ready_) {

                bool latched_now = false;
                if (rise_aim_dir_ == 0 && input.move_x != 0) {
                    // Taking a direction costs the step: he holds his height on it.
                    rise_aim_dir_ = (input.move_x > 0) ? 1 : -1;
                    facing_right_ = (rise_aim_dir_ > 0);
                    rise_latch_sec_ += dt_sec;
                    latched_now = true;
                    rise_aim_taken_now_ = true;
                }

                const double candidate_uy = rise_base_uy_ - shaft_speed_px_per_sec_ * (state_sec_ - rise_latch_sec_);

                // With a direction held and a floor on that side of the trampoline's own floor,
                // Mappy bounces out onto it even when a ceiling is just above (a shaft open to
                // one floor only: he leaves on the first step of the rise).
                const bool own_floor_exit = rise_aim_dir_ != 0
                    && find_exit_floor_segment(layout, sh, rise_aim_dir_, sh.bottom_floor_uy) >= 0
                    && candidate_uy >= sh.bottom_floor_uy - 7.0 - 1e-6;
                // The ceiling is looked for from where he is, before this step's rise: it is met
                // once his head is in the tile row under it, less than a pixel below the bounce height.
                if (!own_floor_exit && uy_ < sh.ceiling_bounce_uy + 1.0 - 1e-6) {
                    ceiling_pose_count_ = rise_pose_count() - (rebound_fall_ ? 1 : 0);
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
                            // Taking a direction right at 3 px above the floor: the game starts
                            // the exit on the next step without moving, and the arc on the one
                            // after (as on the upper floors).
                            if (latched_now && std::abs(uy_ - (fl_uy - 3.0)) < 1e-6) {
                                bounce_base_uy_ = fl_uy;
                                target_floor_idx_ = fl_idx;
                                rise_stall_sec_ = dt_sec;
                                rise_exit_ready_ = true;
                                return;
                            }
                            // A step that would end between 3 and 5 px above the floor line ends
                            // at 3 above (the game pulls him there), and he goes out next step.
                            if (candidate_uy > fl_uy - 5.0 + 1e-6 && candidate_uy < fl_uy - 3.0 - 1e-6) {
                                uy_ = fl_uy - 3.0;
                                return;
                            }
                            if (!latched_now && fl_idx >= 0 && candidate_uy - 1e-6 <= fl_uy - 5.0
                                && candidate_uy >= fl_uy - 7.0 - 1e-6) {
                                target_floor_idx_ = fl_idx;
                                bounce_base_uy_ = fl_uy;
                                arc_origin_wx_ = entry_jump_ ? sh.actor_center_wx : wx_;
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
                            if (!latched_now && fl_idx < 0 && candidate_uy - 1e-6 <= fl_uy - 5.0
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
                        } else if (std::floor(candidate_uy + 1e-6) <= fl_uy - 1.0 + 1e-6
                                   && std::floor(candidate_uy + 1e-6) >= fl_uy - 4.0 - 1e-6) {
                            // The game looks at his height before each step: 1 to 3 px above
                            // the floor line he is pulled to 3 px above it and goes out on the
                            // next step (turning back at once when there is no floor that side).
                            // A rise that only now gets there shows this step's height first.
                            const bool caught_now = std::floor(candidate_uy + 1e-6) < fl_uy - 3.0;
                            uy_ = caught_now ? fl_uy - 3.0 : candidate_uy;
                            bounce_base_uy_ = fl_uy;
                            target_floor_idx_ = fl_idx;
                            rise_stall_sec_ = caught_now ? 2.0 * dt_sec : dt_sec;
                            rise_exit_ready_ = true;
                            return;
                        }
                    }
                }
                uy_ = candidate_uy;
            } else {
                rise_stall_sec_ += dt_sec;
                if (rise_stall_sec_ + kTimeEpsilon < kRiseStallDurationSec) {
                    uy_ = bounce_base_uy_ - 3.0;
                } else if (target_floor_idx_ < 0) {
                    arc_origin_wx_ = sh.actor_center_wx;
                    arc_origin_uy_ = bounce_base_uy_ - 3.0;
                    arc_dir_ = rise_aim_dir_;
                    state_ = State::WallRebound;
                    state_sec_ = 0.0;
                    wx_ = arc_origin_wx_ + arc_dir_ * kWallReboundArc[0].x;
                    uy_ = arc_origin_uy_ + kWallReboundArc[0].y;
                } else {
                    arc_origin_wx_ = entry_jump_ ? sh.actor_center_wx : wx_;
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
                state_ = State::ShaftFall;
                state_sec_ = 0.0;
                fall_start_uy_ = 2.0 * std::floor((uy_ + 1e-6) / 2.0)
                    + shaft_speed_px_per_sec_ * kSimStepSec;
                uy_ = fall_start_uy_;
                facing_right_ = false;
                rebound_fall_ = false;
                // The falling poses go on from the count before the bounce's first step.
                fall_pose_base_ = ceiling_pose_count_ - 1;
                fall_from_ceiling_ = true;
                return;
            }
            uy_ = ceiling_base_uy_ + sample_scalar(kCeilingBounceDy, state_sec_);
            return;
        }

        case State::DoorKnockback: {
            state_sec_ += dt_sec;
            const int step = static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6));
            if (step >= static_cast<int>(kDoorKnockDx.size())) {
                wx_ = knock_origin_wx_ + knock_dir_ * kDoorKnockDx.back();
                state_ = State::OnFloor;
                state_sec_ = 0.0;
                moving_visual_ = false;
                walk_pose_ = kStandPose;
                walk_counter_ = kWalkCounterAfterKnock;
                // He walks on in the same step the knock ends.
                update(dt_sec, input, layout, doors, mansion_trampolines, sfx_out);
                return;
            }
            const double from_wx = wx_;
            wx_ = knock_origin_wx_ + knock_dir_ * kDoorKnockDx[static_cast<std::size_t>(step)];
            // Thrown past the end of his floor over a shaft he hops off the ledge from where the
            // knock left him. The table's last point may rest on the edge instead (bug DB).
            const bool last_knock_step = step == static_cast<int>(kDoorKnockDx.size()) - 1;
            for (const TrampolineShaftDef& s : layout.shafts) {
                if (uy_ < s.top_floor_uy - 2.0 || uy_ > s.bottom_floor_uy + 2.0) {
                    continue;
                }
                const bool off_right_ledge = knock_dir_ < 0 && s.has_right_floors
                    && from_wx > s.right_ledge_wx + 1e-6
                    && (last_knock_step ? wx_ < s.right_ledge_wx - 1e-6
                                        : wx_ <= s.right_ledge_wx + 1e-6);
                const bool off_left_ledge = knock_dir_ > 0 && s.has_left_floors
                    && from_wx < s.left_ledge_wx - 1e-6
                    && (last_knock_step ? wx_ > s.left_ledge_wx + 1e-6
                                        : wx_ >= s.left_ledge_wx - 1e-6);
                if (off_right_ledge || off_left_ledge) {
                    shaft_idx_ = static_cast<std::size_t>(s.id);
                    arc_origin_wx_ = wx_;
                    arc_origin_uy_ = uy_;
                    arc_dir_ = knock_dir_;
                    facing_right_ = false;
                    knock_hop_ = true;
                    state_ = State::HopOffLedge;
                    state_sec_ = 0.0;
                    return;
                }
            }
            return;
        }

        case State::WallRebound: {
            state_sec_ += dt_sec;
            if (state_sec_ + kTimeEpsilon >= kWallReboundDurationSec) {
                state_ = State::ShaftFall;
                state_sec_ = 0.0;
                wx_ = arc_origin_wx_;
                fall_start_uy_ = arc_origin_uy_ + 1.0 + shaft_speed_px_per_sec_ * kSimStepSec;
                uy_ = fall_start_uy_;
                // The fall keeps the rebound's look until the rise draws its first pose.
                rebound_fall_ = true;
                rebound_flip_ = facing_right_;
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
            if (step >= fall_contact_step_ + 1 && trampolines[shaft_idx_].bounce_count() == 3
                && trampolines[shaft_idx_].frame() != 11) {
                // The torn bounce: the trampoline task draws it and counts the 4th bounce.
                trampolines[shaft_idx_].break_under_mappy();
            }
            const double next_uy = fall_through_uy(step);
            for (std::size_t i = 0; i < layout.shafts.size() && i < trampolines.size(); ++i) {
                if (i == shaft_idx_ || trampolines[i].is_broken()) {
                    continue;
                }
                const TrampolineShaftDef& sh = layout.shafts[i];
                const double contact_uy = sh.tramp_uy - 21.0;
                if (std::abs(wx_ - sh.actor_center_wx) > 3.0 || uy_ > contact_uy + 1e-6
                    || next_uy + 1e-6 < contact_uy) {
                    continue;
                }
                // Another intact trampoline in this fall catches him just as it would in a shaft.
                shaft_idx_ = i;
                fall_pose_count_ += std::max(0, step - fall_contact_step_ - 3);
                state_ = State::TrampolineDip;
                landed_on_trampoline_ = !entry_jump_;
                dip_from_floor0_ = false;
                dip_landing_pending_ = false;
                dip_shift_uy_ = sh.bottom_floor_uy - kGroundFloorUy;
                state_sec_ = 0.0;
                uy_ = next_uy;
                dip_path_.begin(trampolines[i], false);
                const TrampolineDipPath::Step st = dip_path_.step(trampolines[i], true, uy_);
                uy_ = st.uy;
                if (st.ended) {
                    begin_rise(layout);
                }
                return;
            }
            uy_ = next_uy;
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
            if (!entry_jump_ && uy_ > 48.0 + 1e-6) {
                const int gx = static_cast<int>(std::floor(wx_ + 1.0 + 1e-6));
                const int front_col = (arc_dir_ < 0 ? gx : gx + 15) >> 3;
                bool blocked = false;
                for (const Door& d : doors) {
                    if (!d.is_power() && d.mappy_swing_frame() == 0
                        && std::abs(d.floor_uy() - bounce_base_uy_) < 6.0
                        && static_cast<int>(std::floor(d.hinge_wx() / 8.0 + 1e-6)) == front_col) {
                        blocked = true;
                        break;
                    }
                }
                if (blocked) {
                    if (state_sec_ > 4.5 * kSimStepSec) {
                        arc_origin_wx_ = wx_ - arc_dir_ * 5.0;
                        arc_origin_uy_ = uy_ + 3.0;
                        state_sec_ = 4.0 * kSimStepSec;
                    }
                    state_ = State::WallRebound;
                    state_sec_ += dt_sec;
                    const Vec2 off = sample_curve(kWallReboundArc, state_sec_);
                    wx_ = arc_origin_wx_ + arc_dir_ * off.x;
                    uy_ = arc_origin_uy_ + off.y;
                    return;
                }
            }
            state_sec_ += dt_sec;
            if (!landing_reset_done_ && state_sec_ + kTimeEpsilon >= kBounceResetSec) {
                landing_reset_done_ = true;
                trampolines[shaft_idx_].reset_bounce();
            }
            if (state_sec_ + kTimeEpsilon >= kBounceDurationSec) {
                const FloorSegment& fl = layout.floors[static_cast<std::size_t>(target_floor_idx_)];
                state_ = State::OnFloor;
                floor_index_ = target_floor_idx_;
                uy_ = fl.uy;
                if (entry_jump_) {
                    // Into the mansion he stays where the arc ended.
                    wx_ = arc_origin_wx_ + arc_dir_ * sample_curve(kBounceArc, kBounceDurationSec).x;
                    entry_jump_ = false;
                } else {
                    wx_ = arc_origin_wx_ + arc_dir_ * 18.0;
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
    if (state_ == State::DoorKnockback) {
        const std::size_t step = std::min(
            static_cast<std::size_t>(std::max(0, static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6)))),
            kDoorKnockCounter.size() - 1);
        trap_anim_start_ = kDoorKnockCounter[step];
        trap_initial_flip_ = facing_right_;
    } else {
        trap_anim_start_ = pre_walk_counter_;
        trap_initial_flip_ = pre_walk_flip_;
    }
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
        case State::DoorKnockback: return "door_knockback";
    }
    return "unknown";
}

namespace {
// Falling pose for a count of steps: 4 and 5 by turns every 4 steps.
int fall_pose(int step) {
    return (step == 0) ? 4 : (((step / 4) & 1) ? 4 : 5);
}

// The rising pose from the game's animation counter: it counts down one a step from `start`;
// on the steps where bit 1 is set the pose becomes 4 or 5 by bit 2, on the others it holds.
// fall_pose(n) is this from 255; the wall rebound leaves the counter at 0 instead.
int counter_pose(int start, int steps, int initial) {
    int sp = initial;
    for (int k = 1; k <= steps; ++k) {
        const int v = (start - k) & 0xFF;
        if (v & 2) {
            sp = 4 + ((v >> 2) & 1);
        }
    }
    return sp;
}
}  // namespace

int MappyActor::fall_through_pose_steps() const {
    // The counter goes on from the shaft fall's, held for the torn bounce's step; the last
    // step before he is out and the step out leave it as it was.
    const int step = static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6));
    int out_step = step;
    while (out_step < step + 2 && fall_through_uy(out_step) + 1e-6 < fall_out_uy_) {
        ++out_step;
    }
    const int last = std::min(step, out_step - 2);
    if (fall_contact_step_ > 0) {
        return std::max(0, last - 3);
    }
    return fall_pose_count_ + std::max(0, last - 1);
}

double MappyActor::shaft_lead_uy(double dt_sec, const MansionLayout& layout,
                                 const std::vector<Trampoline>& trampolines) const {
    if (state_ == State::ShaftFall || state_ == State::FallThrough || state_ == State::TrapFall) {
        return uy_ + shaft_speed_px_per_sec_ * dt_sec;
    }
    if (state_ == State::TrampolineDip && shaft_idx_ < trampolines.size()) {
        // Where this step's dip puts him (worked out on copies: nothing changes here).
        Trampoline tr = trampolines[shaft_idx_];
        TrampolineDipPath path = dip_path_;
        double uy = uy_;
        if (dip_landing_pending_) {
            uy += shaft_speed_px_per_sec_ * kSimStepSec;
            path.begin(tr, false);
        }
        return path.step(tr, true, uy).uy;
    }
    if (state_ == State::TrampolineRise && !rise_exit_ready_ && rise_aim_dir_ == 0) {
        return uy_ - shaft_speed_px_per_sec_ * dt_sec;
    }
    if (state_ == State::TrampolineRise) {
        // With a direction taken his way out is set: where this step's rise or exit puts him
        // (worked out on copies: nothing changes here).
        MappyActor next = *this;
        std::vector<Trampoline> tramps = trampolines;
        std::vector<std::string> sfx;
        next.update(dt_sec, PlayerInput{}, layout, {}, tramps, sfx);
        return next.uy_;
    }
    if (state_ == State::HopOffLedge && shaft_idx_ < layout.shafts.size()) {
        // The next point of the hop, or the top of the fall it ends in off a floor above the
        // shaft's own (off the shaft's own floor it ends in a dip; the height now stands).
        const double next_sec = state_sec_ + dt_sec;
        if (next_sec + kTimeEpsilon < kHopDurationSec) {
            return arc_origin_uy_ + sample_curve(kHopArc, next_sec).y;
        }
        const bool from_own_floor = arc_origin_uy_ >= layout.shafts[shaft_idx_].bottom_floor_uy - 1.0;
        return from_own_floor ? uy_ : arc_origin_uy_ + 2.0;
    }
    if (state_ == State::BounceToFloor && !entry_jump_) {
        // The next point of the arc out, or the floor at its end.
        const double next_sec = state_sec_ + dt_sec;
        return (next_sec + kTimeEpsilon >= kBounceDurationSec)
            ? bounce_base_uy_
            : arc_origin_uy_ + sample_curve(kBounceArc, next_sec).y;
    }
    return uy_;
}

// A door swinging open at him (swing 0-1, opening toward him) knocks him back when his front
// edge reaches the hinge or the shown leaf. The first shown-leaf contact is latched for one step;
// a hinge contact at swing 0 knocks at once. A door at its last shutting step knocks him too.
void MappyActor::knock_after_door_press(const std::vector<Door>& doors) {
    if (state_ == State::OnFloor && moving_visual_ && door_held_col_ >= 0) {
        // Held by the door he has just asked open: the game takes the press before his walk, so
        // a door that swings away from him (its hinge on his near side) lets him take the step.
        const int dir = facing_right_ ? 1 : -1;
        for (const Door& d : doors) {
            if (std::abs(d.floor_uy() - uy_) >= 6.0 || !d.mappy_request_pending()
                || static_cast<int>(std::floor(d.hinge_wx() / 8.0 + 1e-6)) != door_held_col_) {
                continue;
            }
            if (d.opens_right() == (dir > 0)) {
                wx_ = door_held_next_wx_;
            }
            break;
        }
        return;
    }
    if (state_ != State::OnFloor || moving_visual_) {
        return;
    }
    knock_dir_ = door_knock_dir(doors, true);
    if (knock_dir_ != 0) {
        begin_door_knock();
    }
}

double MappyActor::thrown_lead_wx() const {
    if (state_ != State::DoorKnockback) {
        return wx_;
    }
    const int step = static_cast<int>(std::floor((state_sec_ + kSimStepSec) / kSimStepSec + 1e-6));
    const std::size_t i = std::min(static_cast<std::size_t>(step), kDoorKnockDx.size() - 1);
    return knock_origin_wx_ + knock_dir_ * kDoorKnockDx[i];
}

void MappyActor::begin_door_knock() {
    state_ = State::DoorKnockback;
    state_sec_ = 0.0;
    opening_knock_dir_ = 0;
    knock_origin_wx_ = wx_;
    moving_visual_ = false;
    // Thrown one way, he faces the other.
    facing_right_ = knock_dir_ < 0;
}

int MappyActor::door_knock_dir(const std::vector<Door>& doors, bool standing) {
    const int dir = facing_right_ ? 1 : -1;
    const int col = static_cast<int>(std::floor((wx_ + 1.0 + 8.0) / 8.0 + 1e-6));
    for (const Door& d : doors) {
        if (std::abs(d.floor_uy() - uy_) >= 6.0) {
            continue;
        }
        // Walking, its last shutting step: the leaf (the hinge column and the next on its open side)
        // under his front column throws him on if it shuts the way he walks, else back.
        if (!standing && d.mappy_sees_closing() && d.mappy_swing_frame() == 5) {
            const int gx = static_cast<int>(std::floor(wx_ + 1.0 + 1e-6));
            const int front_col = (dir < 0 ? gx : gx + 15) >> 3;
            const int hinge_col = static_cast<int>(std::floor(d.hinge_wx() / 8.0 + 1e-6));
            const int leaf_col = hinge_col + (d.opens_right() ? 1 : -1);
            if (front_col == hinge_col || front_col == leaf_col) {
                const bool shuts_his_way = d.opens_right() ? (dir < 0) : (dir > 0);
                return shuts_his_way ? dir : -dir;
            }
            continue;
        }
        const int ahead = (static_cast<int>(std::floor(d.wx() / 8.0 + 1e-6)) - col) * dir;
        // Standing, a door counts when the column under his front edge is in its block (the
        // hinge column and the two it opens over), wherever the door's left tile is.
        const int front_gx = static_cast<int>(std::floor(wx_ + 1.0 + 1e-6));
        const int front_col_s = (dir < 0 ? front_gx : front_gx + 15) >> 3;
        const int hinge_col_s = static_cast<int>(std::floor(d.hinge_wx() / 8.0 + 1e-6));
        const int block_lo = d.opens_right() ? hinge_col_s : hinge_col_s - 2;
        const bool front_in_block = front_col_s >= block_lo && front_col_s <= block_lo + 2;
        if ((ahead < 0 || ahead > 2) && !front_in_block) {
            continue;
        }
        const int swing = d.mappy_swing_frame();
        if (standing) {
            if (d.shows_power_open_leaf()) {
                continue;
            }
            // Standing: a door asked to move whose leaf shows ahead, hinged on the far side,
            // throws him back while it swings at him (0-2) and forward once past open. Shut,
            // the leaf is only in the hinge column: it counts when that is his front column.
            const bool far_hinge = d.opens_right() ? (dir < 0) : (dir > 0);
            const int gx = static_cast<int>(std::floor(wx_ + 1.0 + 1e-6));
            const int front_col = (dir < 0 ? gx : gx + 15) >> 3;
            const int hinge_col = static_cast<int>(std::floor(d.hinge_wx() / 8.0 + 1e-6));
            if ((d.is_opening() || d.is_closing()) && (swing >= 1 || front_col == hinge_col)
                && far_hinge) {
                return swing <= 2 ? -dir : dir;
            }
            continue;
        }
        if (d.is_opening() && swing <= 1 && (d.opens_right() ? 1 : -1) == -dir) {
            // His front edge must reach a shown door column, not merely the door's block.
            const int gx = static_cast<int>(std::floor(wx_ + 2.0 + 1e-6));
            const int front_col = (dir < 0 ? gx : gx + 15) >> 3;
            const int hinge_col = static_cast<int>(std::floor(d.hinge_wx() / 8.0 + 1e-6));
            const int leaf_col = hinge_col + (d.opens_right() ? 1 : -1);
            if (front_col == hinge_col || (swing >= 1 && front_col == leaf_col)) {
                if (swing == 0) {
                    return -dir;
                }
                opening_knock_dir_ = -dir;
                return 0;
            }
        }
    }
    return 0;
}

int MappyActor::rise_step() const {
    return static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6));
}

int MappyActor::rise_pose_count() const {
    const int step = static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6));
    // From a shaft fall the count goes on from where the dip held it.
    return dip_from_floor0_ ? step : fall_pose_count_ + step;
}

int MappyActor::pose_index() const {
    int sp = 1;
    if (pose_override_ >= 0) {
        sp = pose_override_;
    } else if (entry_jump_ && state_ != State::TrampolineDip && !in_deep_dip_end()) {
        sp = (state_ == State::HopOffLedge) ? 8 : 9;
    } else {
        switch (state_) {
            case State::Hidden:
                return sp;

            case State::OnFloor:
                sp = moving_visual_ ? walk_pose_ : kStandPose;
                break;

            case State::HopOffLedge:
                sp = knock_hop_ ? (arc_dir_ < 0 ? kStandPose : 0) : 7;
                break;
            case State::BounceToFloor:
            case State::WallRebound:
                sp = 7;
                break;

            case State::DoorKnockback:
                sp = 6;
                break;

            case State::ShaftFall: {
                const int step = static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6));
                // A ceiling exit holds pose 4 for the first fall draw. The second draw catches
                // up with the pose selected by that fall's first count; later draws go on as usual.
                sp = rebound_fall_ ? counter_pose(0, step, 4)
                    : (fall_from_ceiling_ && step == 0) ? 4
                    : fall_from_ceiling_ ? counter_pose(-ceiling_pose_count_, step, 4)
                    : fall_pose(fall_pose_base_ + step);
                break;
            }

            case State::FallThrough: {
                // The falling poses go on from the shaft fall's count, held for the torn
                // bounce's step.
                // After a wall rebound the counter stands until the fall goes on below the
                // torn trampoline (its second step).
                const int step = static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6));
                if (rebound_fall_) {
                    sp = counter_pose(0, std::max(0, step - 2), 4);
                } else if (fall_from_ceiling_) {
                    int out_step = step;
                    while (out_step < step + 2 && fall_through_uy(out_step) + 1e-6 < fall_out_uy_) {
                        ++out_step;
                    }
                    const int last = (fall_out_uy_ >= kFallThroughOutUy - 1e-6)
                        ? std::min(step, out_step - 2)
                        : step;
                    sp = (step < 2) ? fall_pose(fall_pose_count_)
                                    : counter_pose(-fall_pose_count_ - 1, std::max(0, last - 2), 4);
                } else {
                    sp = fall_pose(fall_through_pose_steps());
                }
                break;
            }

            case State::TrapFall: {
                const int step = static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6));
                sp = counter_pose(trap_anim_start_, fell_through_ ? std::max(0, step - 1) : step, 4);
                break;
            }

            case State::TrampolineDip:
                sp = dip_from_floor0_ ? 4
                   : rebound_fall_ ? counter_pose(0, fall_pose_count_, 4)
                   : fall_pose(fall_pose_count_);
                break;

            case State::CeilingBounce:
                // The count holds through the bounce, at the one before its first step (as the
                // fall after it goes on).
                sp = fall_pose(ceiling_pose_count_ - 1);
                break;

            case State::TrampolineRise:
                // With a direction taken he is leaving the shaft (7); with none the falling
                // poses go on, 4 and 5 by turns every 4 steps.
                sp = in_deep_dip_end() ? 4
                   : (rise_exit_ready_ || rise_aim_dir_ != 0) ? 7
                   : rebound_fall_ ? counter_pose(-fall_pose_count_, rise_step(), counter_pose(0, fall_pose_count_, 4))
                   : fall_pose(rise_pose_count());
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
        if ((state_ == State::ShaftFall || state_ == State::FallThrough)
            && state_sec_ + kTimeEpsilon >= (state_ == State::FallThrough && fall_contact_step_ > 0 ? 4.0 : 1.0) * kSimStepSec) {
            flip = false;  // the falling poses are drawn unflipped after the first step
        }
        if (state_ == State::TrapFall) {
            flip = trap_initial_flip_;
            const int trap_steps = static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6));
            for (int k = 1; k <= trap_steps; ++k) {
                if (((trap_anim_start_ - k) & 2) != 0) {
                    flip = false;
                    break;
                }
            }
        }
        if ((sp == 4 || sp == 5)
            && ((!dip_from_floor0_ && (state_ == State::TrampolineDip || state_ == State::TrampolineRise))
                || state_ == State::CeilingBounce)) {
            flip = false;  // so are they through the bounce that ends a shaft fall
        }
        // After a wall rebound the counter runs down from 0 and it keeps the rebound's flip until
        // the counter writes its first pose (the fall's second step, or the rise's when the
        // trampoline is met at once); a fall through a torn trampoline keeps it for its
        // first step.
        const int fall_steps = static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6));
        if (rebound_fall_
            && ((state_ == State::ShaftFall && fall_steps == 0)
                || (state_ == State::FallThrough && fall_steps <= 2)
                || (fall_pose_count_ == 0
                    && (state_ == State::TrampolineDip
                        || (state_ == State::TrampolineRise && rise_step() == 0))))) {
            flip = rebound_flip_;
        }
    }
    const double sx = std::floor(cam.player_to_screen_x(wx) + 1e-6);
    if (sx + 16.0 <= 0.0 || sx >= kRefW) {
        return;
    }

    ImageDrawCmd cmd;
    cmd.image = "sprites/mappy";
    cmd.frame_index = sp;
    cmd.frame_w = 16;
    cmd.rel_x = sx / kRefW;
    cmd.rel_y = Camera::to_rel_y(std::floor(uy + 1e-6));
    // The spin of the death (frames 12-19) is flipped by his facing too, like every other pose.
    cmd.flip_h = flip;
    out.sprites.push_back(std::move(cmd));
}

}  // namespace mappy
