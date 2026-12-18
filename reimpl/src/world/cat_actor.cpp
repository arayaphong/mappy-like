#include "world/cat_actor.hpp"

#include "core/constants.hpp"
#include "world/cat_side_script.hpp"
#include "world/demo_cat_script.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdlib>

namespace mappy {

namespace {

struct Vec2d {
    double x;
    double y;
};

// Continuous horizontal knockback curve from impact anchor (px).
constexpr std::array<double, 15> kScriptedKnockbackDx = {
    0.0, 1.0, 8.0, 12.0, 16.0, 20.0, 24.0, 28.0,
    30.0, 32.0, 34.0, 35.0, 36.0, 37.0, 38.0,
};

constexpr std::array<double, 15> kLiveKnockbackDx = {
    0.0, 1.0, 8.0, 12.0, 16.0, 20.0, 24.0, 28.0,
    30.0, 32.0, 34.0, 35.0, 36.0, 37.0, 38.0,
};

// HopOffLedge: 21-step arc (px) from floor edge onto shaft center.
constexpr std::array<Vec2d, 22> kHopArc = {{
    {0.0, 0.0},
    {1.0, 0.0},   {1.0, -1.0},  {1.0, -2.0},  {2.0, -3.0},  {2.0, -4.0},
    {3.0, -5.0},  {4.0, -6.0},  {5.0, -6.0},  {6.0, -7.0},  {7.0, -7.0},
    {8.0, -7.0},  {9.0, -7.0},  {10.0, -7.0}, {11.0, -6.0}, {12.0, -6.0},
    {13.0, -5.0}, {14.0, -4.0}, {14.0, -3.0}, {15.0, -2.0}, {15.0, -1.0},
    {15.0, 0.0},
}};

// BounceToFloor: 19-step arc (px) from shaft exit to floor touchdown (+18, +3).
constexpr std::array<Vec2d, 20> kBounceArc = {{
    {0.0, 0.0},
    {1.0, -1.0},  {2.0, -2.0},  {3.0, -2.0},  {4.0, -3.0},  {5.0, -3.0},
    {6.0, -4.0},  {7.0, -4.0},  {8.0, -4.0},  {9.0, -4.0},  {10.0, -4.0},
    {11.0, -4.0}, {12.0, -3.0}, {13.0, -3.0}, {14.0, -3.0}, {15.0, -2.0},
    {16.0, -1.0}, {16.0, 0.0},  {17.0, 1.0},  {17.0, 2.0},
}};

// CeilingBounce: 11-step vertical rebound (px).
constexpr std::array<double, 12> kCeilingBounceDy = {
    0.0, -2.0, -3.0, -4.0, -5.0, -5.0, -5.0, -5.0, -4.0, -3.0, -2.0, 0.0,
};

// WallRebound, one point a step from where the rise was caught, toward the wall (px): the
// start of the floor arc, a step held at the wall, back again, then the fall down the shaft.
constexpr std::array<Vec2d, 11> kWallReboundPath = {{
    {0.0, 0.0},
    {1.0, -1.0}, {2.0, -2.0}, {3.0, -2.0}, {4.0, -3.0}, {5.0, -3.0},
    {5.0, -3.0},
    {4.0, -2.0}, {3.0, -2.0}, {2.0, -1.0}, {1.0, 0.0},
}};

constexpr double kScriptedWalkSpeedPxPerSec = 1.0 / kSimStepSec;
constexpr double kMeowkyWalkSpeedPxPerSec = 0.875 / kSimStepSec;
constexpr double kGameOverWalkSpeedPxPerSec = 1.5 / kSimStepSec;
constexpr double kMeowkyShaftSpeedPxPerSec = 1.875 / kSimStepSec;
constexpr double kGoroWalkSpeedPxPerSec = 1.0 / kSimStepSec;
constexpr double kGoroShaftSpeedPxPerSec = 2.0 / kSimStepSec;
constexpr double kWaveCarrySpeedPxPerSec = 1.25 / kSimStepSec;

constexpr double kScriptedSweepDurationSec = 83.0 * kSimStepSec;
constexpr double kKnockbackDurationSec = 14.0 * kSimStepSec;
constexpr double kStunDurationSec = 180.0 * kSimStepSec;
constexpr double kBlinkDurationSec = 45.0 * kSimStepSec;
// Hit by a falling bell: 1 step until the sign, 30 with the sign, 180 more, then it drops.
constexpr double kBellStunSec = 211.0 * kSimStepSec;
// A Meowky under a trap floor: 30 steps with its score sign, then 180 more.
constexpr double kTrapStunSec = 210.0 * kSimStepSec;
constexpr int kTrapStunnedFrame = 8;
constexpr double kHopDurationSec = 21.0 * kSimStepSec;
constexpr double kBounceDurationSec = 20.0 * kSimStepSec;
constexpr double kCeilingBounceDurationSec = 11.0 * kSimStepSec;
constexpr double kDipSinkPxPerSec = 2.0 / kSimStepSec;
constexpr double kGoroItemHideSec = 120.0 * kSimStepSec;
// Surprised behind an item: he stands this long, the 1000 sign one step less.
constexpr double kGoroSurpriseSec = 90.0 * kSimStepSec;
constexpr double kGoroSignOffset = 8.0;
constexpr int kGoroSurpriseFrame = 10;
constexpr int kGoroSignFrame = 11;
constexpr int kGoroSignWalkFrame = 12;
constexpr double kGoroChimneyRestSec = 256.0 * kSimStepSec;

constexpr double kChimneyDropWx = 221.0;
constexpr double kChimneySpawnUy = 16.0;
constexpr double kFallThroughOutUy = 256.0;
constexpr double kFallThroughRespawnUy = 32.0;
// The falling-pose count a cat drops from the chimney with.
constexpr int kChimneyDropPoseCount = 0x01;
constexpr double kTopFloorUy = 80.0;
constexpr double kBottomFloorUy = 240.0;
constexpr double kFloorSpacing = 32.0;
// A shaft's ceiling bounce height (TrampolineShaftDef::ceiling_bounce_uy) lies this far above its top floor.
constexpr double kCeilingToFloorUy = 4.0;
constexpr double kCeilingTriggerUy = 75.5;
// The height limit of a rise in a shaft when no ceiling tile is above.
constexpr double kNoTileCeilingUy = 40.0;
// MansionLayout floor/shaft coords use Mappy's sprite origin; cat horizontal triggers sit +2 px right.
constexpr double kCatLayoutOffsetX = 2.0;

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
        if (move_dir < 0 && s.has_right_floors &&
            std::abs(wx - (s.right_ledge_wx + kCatLayoutOffsetX)) <= 3.0) {
            return &s;
        }
        if (move_dir > 0 && s.has_left_floors &&
            std::abs(wx - (s.left_ledge_wx + kCatLayoutOffsetX)) <= 3.0) {
            return &s;
        }
    }
    return nullptr;
}

// Scan uncollected mansion items on Goro's current floor.
// Returns 2 if Goro is directly aligned behind an item, 1 if within approach range, 0 otherwise.
int scan_goro_items(double wx,
                    double uy,
                    const std::vector<ItemSystem::Instance>& items,
                    double& item_wx_out) {
    for (const ItemSystem::Instance& inst : items) {
        if (inst.collected) {
            continue;
        }
        if (std::abs(inst.def.uy - uy) > 2.0) {
            continue;
        }
        // The game reads the distance in whole pixels.
        const double dx = std::floor(wx + 1e-6) - inst.def.wx;
        if (std::abs(dx) <= 2.5) {
            item_wx_out = inst.def.wx;
            return 2;
        }
        if (std::abs(dx) <= 16.5) {
            item_wx_out = inst.def.wx;
            return 1;
        }
    }
    item_wx_out = 0.0;
    return 0;
}

// A cat walking away from the hinge with its front column (in the game's x, one less than the
// cat's: under its right edge walking right, its left edge walking left) on the two leaf columns
// of an open door, right of the hinge for a door that opens right, left of it for one that opens
// left.
bool front_on_open_leaf(const Door& d, double wx, int move_dir) {
    const int gx = static_cast<int>(std::floor(wx - 1.0 + 1e-6));
    const int hinge_col = static_cast<int>(std::floor(d.hinge_wx() / 8.0 + 1e-6));
    if (d.opens_right()) {
        const int front_col = (gx + 15) >> 3;
        return move_dir > 0 && (front_col == hinge_col + 1 || front_col == hinge_col + 2);
    }
    const int front_col = gx >> 3;
    return move_dir < 0 && (front_col == hinge_col - 1 || front_col == hinge_col - 2);
}

}  // namespace

void CatActor::reset() {
    kind_ = Kind::Meowky;
    control_mode_ = ControlMode::Scripted;
    ai_role_ = AiRole::Chaser;
    ai_slot_ = 0;
    shown_ = ShownPose{};
    anim_count_ = 0;
    anim_pose_ = 0;
    anim_flip_ = false;
    anim_tick_sec_ = 0.0;
    state_ = State::Inactive;

    wx_ = 0.0;
    uy_ = kBottomFloorUy;
    walk_speed_px_per_sec_ = kScriptedWalkSpeedPxPerSec;
    shaft_speed_px_per_sec_ = kMeowkyShaftSpeedPxPerSec;
    stun_duration_sec_ = kStunDurationSec;
    goro_hide_duration_sec_ = kGoroItemHideSec;
    surprise_sec_ = 0.0;
    sign_wx_ = 0.0;
    sign_uy_ = 0.0;
    facing_right_ = false;
    move_dir_ = -1;
    state_sec_ = 0.0;
    anim_sec_ = 0.0;
    sweep_start_wx_ = 0.0;
    wave_hit_frame_ = -1;

    ai_goal_ = AiGoal::ChaseMappy;
    obstacle_floor_uy_ = kBottomFloorUy;
    target_floor_uy_ = kBottomFloorUy;
    escape_dir_ = 1;
    patrol_hdir_ = -1;
    patrol_vdir_ = 1;
    waiting_for_rise_ = false;
    waiting_for_ceil_dip_ = false;
    behind_items_ = false;
    sitting_pose_ = false;
    bumped_ = false;
    hide_timer_sec_ = 0.0;
    chimney_rest_sec_ = 0.0;
    chimney_beats_ = 0;
    chimney_checked_step_ = -1;
    chimney_drop_ = false;
    ceiling_tiles_gone_ = false;

    waiting_door_idx_ = -1;
    shaft_idx_ = 0;
    arc_origin_wx_ = 0.0;
    arc_origin_uy_ = 0.0;
    arc_dir_ = 1;
    catch_floor_uy_ = kBottomFloorUy;
    ceil_base_uy_ = kTopFloorUy;
    dip_start_uy_ = kBottomFloorUy;
    dip_duration_sec_ = 0.0;
    aim_latch_done_ = false;
    catch_up_rise_picture_ = false;
    rise_tick_sec_ = 0.0;
    knock_origin_wx_ = 0.0;
    knock_dir_ = -1;
}

void CatActor::spawn(Kind kind, double wx, double uy, bool facing_right) {
    reset();
    kind_ = kind;
    control_mode_ = ControlMode::Scripted;
    state_ = State::Walk;
    wx_ = wx;
    uy_ = uy;
    walk_speed_px_per_sec_ = kScriptedWalkSpeedPxPerSec;
    facing_right_ = facing_right;
    move_dir_ = facing_right ? 1 : -1;
}

void CatActor::spawn_live(Kind kind,
                          AiRole role,
                          double wx,
                          double uy,
                          int initial_hdir,
                          int initial_vdir) {
    reset();
    kind_ = kind;
    control_mode_ = ControlMode::LiveAi;
    ai_role_ = role;
    wx_ = wx;
    uy_ = uy;
    walk_speed_px_per_sec_ = (kind == Kind::Goro) ? kGoroWalkSpeedPxPerSec : kMeowkyWalkSpeedPxPerSec;
    shaft_speed_px_per_sec_ = (kind == Kind::Goro) ? kGoroShaftSpeedPxPerSec : kMeowkyShaftSpeedPxPerSec;
    move_dir_ = (initial_hdir > 0) ? 1 : ((initial_hdir < 0) ? -1 : 0);
    facing_right_ = false;
    state_ = (move_dir_ != 0) ? State::Walk : State::Idle;
    patrol_hdir_ = (move_dir_ != 0) ? move_dir_ : -1;
    patrol_vdir_ = (initial_vdir >= 0) ? 1 : -1;
    target_floor_uy_ = uy;
    ai_goal_ = (kind == Kind::Goro) ? AiGoal::Patrol : AiGoal::ChaseMappy;
}

void CatActor::configure_tuning(double walk_px_per_sec, double shaft_px_per_sec, double stun_hide_sec) {
    walk_speed_px_per_sec_ = walk_px_per_sec;
    shaft_speed_px_per_sec_ = shaft_px_per_sec;
    stun_duration_sec_ = stun_hide_sec;
    goro_hide_duration_sec_ = kGoroItemHideSec;  // the hide is the same in every round
}

void CatActor::boost_walk_speed(double add_px_per_sec) {
    walk_speed_px_per_sec_ += add_px_per_sec;
}

void CatActor::hit_by_door(int dir, bool walked_in) {
    if (state_ == State::Inactive || is_swept()) {
        return;
    }
    knock_dir_ = (dir >= 0) ? 1 : -1;
    knock_origin_wx_ = wx_;
    state_sec_ = 0.0;
    behind_items_ = false;
    sitting_pose_ = false;

    if (control_mode_ == ControlMode::Scripted) {
        move_dir_ = knock_dir_;
        state_ = State::DoorKnockback;
        wx_ = knock_origin_wx_ + knock_dir_;
        return;
    }

    facing_right_ = (knock_dir_ < 0);
    move_dir_ = knock_dir_;
    state_ = State::DoorKnockback;
    if (walked_in) {
        state_sec_ = 0.0;
    } else {
        wx_ = knock_origin_wx_ + knock_dir_ * 1.0;
        state_sec_ = kSimStepSec;
    }
    obstacle_floor_uy_ = uy_;
    escape_dir_ = -knock_dir_;
    if (kind_ == Kind::Goro) {
        // He leaves a shaft the way he faces after the knock (against it).
        patrol_hdir_ = -knock_dir_;
        // His next floor counts from the floor the door knocked him on.
        target_floor_uy_ = uy_;
        waiting_for_rise_ = true;
        ai_goal_ = AiGoal::Patrol;
    } else {
        ai_goal_ = AiGoal::AvoidObstacleFloor;
        waiting_for_rise_ = true;
    }
}

int CatActor::knock_by_shut_press(const Door& d) {
    if (control_mode_ != ControlMode::LiveAi || state_ != State::Walk || !step_start_walking_
        || !prev_step_start_walking_ || d.is_power() || std::abs(d.floor_uy() - uy_) > 2.0) {
        return 0;
    }
    const int shut_dir = d.opens_right() ? -1 : 1;
    const double hinge = d.hinge_wx();
    if (move_dir_ != shut_dir) {
        // Walking out along the leaf, it is thrown back to the hinge once the door has taken
        // its first shutting step (a door that opens left: one it took before this step; the
        // step it takes it, the cat's next walk check meets it).
        const bool swung = d.has_swung_shut() || (d.takes_shut_step_now() && d.took_press_beat());
        if (!swung || !front_on_open_leaf(d, step_start_wx_, move_dir_)) {
            return 0;
        }
        // The game's cat meets it on this step, before walking on: it stays where the step began.
        wx_ = step_start_wx_;
        hit_by_door(shut_dir, true);
        return 2;
    }
    const double whole_wx = std::floor(prev_step_start_wx_ + 1e-6);
    const bool in_swing = (move_dir_ < 0)
        ? (whole_wx >= hinge + 1.0 && whole_wx < hinge + 25.0)
        : (whole_wx >= hinge - 30.0 && whole_wx < hinge - 6.0);
    if (!in_swing) {
        // Just short of the leaf when it is shut, the cat meets it on its next walk check, from
        // where this step began (the game's cat checks after the press, Mappy one step behind).
        const double next_wx = std::floor(step_start_wx_ + 1e-6);
        const bool next_in_swing = (move_dir_ < 0)
            ? (next_wx >= hinge + 1.0 && next_wx < hinge + 25.0)
            : (next_wx >= hinge - 30.0 && next_wx < hinge - 6.0);
        if (!next_in_swing) {
            return 0;
        }
        wx_ = step_start_wx_;
        hit_by_door(shut_dir, true);
        return 2;
    }
    wx_ = prev_step_start_wx_;
    hit_by_door(shut_dir, false);
    shut_press_patch_ = true;
    return 1;
}

void CatActor::sweep_by_microwave(int dir) {
    // The wave takes no cat a bell or a trap floor stunned (their states are past the wave's).
    if (state_ == State::Inactive || is_swept() || state_ == State::BellStunned
        || state_ == State::TrapStunned) {
        return;
    }
    // The wave carries the cat off in whatever picture and facing it had when it was hit.
    const bool shown_live = shown_.valid && control_mode_ == ControlMode::LiveAi;
    const bool blink_hit = shown_live && state_ == State::Blinking;
    // One that landed this very step is taken in its landed picture. A blinking cat keeps its
    // visible picture after the catch draw; only that draw may use the dark blink picture.
    frozen_frame_ = blink_hit ? (bumped_ ? 8 : 6)
        : ((shown_live && state_ != State::Idle) ? shown_.frame : select_sprite_frame());
    frozen_flip_ = shown_live && shown_.flip;
    wave_hit_frame_ = blink_hit ? select_sprite_frame() : -1;
    move_dir_ = (dir >= 0) ? 1 : -1;
    state_sec_ = 0.0;
    behind_items_ = false;
    sitting_pose_ = false;
    waiting_door_idx_ = -1;

    if (control_mode_ == ControlMode::Scripted) {
        state_ = State::SweptByWave;
        sweep_start_wx_ = wx_ + move_dir_ * 2.0;
        wx_ = sweep_start_wx_;
        return;
    }

    // The wave takes it after its move this step; the next step only marks it carried.
    state_ = State::SweptByWave;
}

void CatActor::enter_chimney_wait(int slot_index, bool clears_clock) {
    if (control_mode_ != ControlMode::LiveAi || state_ == State::Inactive) {
        return;
    }
    if (state_ == State::SweptByWave) {
        // The wave's last step, the one it ends in, carries no cat.
        wx_ -= move_dir_ * kWaveCarrySpeedPxPerSec * kSimStepSec;
    }
    state_ = State::ChimneyWait;
    state_sec_ = 0.0;
    chimney_beats_ = 4 + std::max(0, slot_index);
    chimney_checked_step_ = ChimneyClock::steps();  // its first check is on the next step
    if (clears_clock) {
        // The game counts the carried cat and clears the counter a step after the wave ends;
        // its first check is the step after that.
        ChimneyClock::clear();
        ++chimney_checked_step_;
    }
    // Only the whole pixel moves to the chimney: the fraction of a pixel stays.
    wx_ = kChimneyDropWx + (wx_ - std::floor(wx_ + 1e-9));
    // The same for its height: only the whole pixel is set.
    uy_ = kChimneySpawnUy + (uy_ - std::floor(uy_ + 1e-9));
    move_dir_ = 0;
    behind_items_ = false;
    sitting_pose_ = false;
}

bool CatActor::hit_by_bell() {
    if (control_mode_ != ControlMode::LiveAi || state_ == State::Inactive ||
        state_ == State::ChimneyWait || state_ == State::BellStunned || state_ == State::TrapStunned) {
        return false;
    }
    frozen_frame_ = select_sprite_frame();
    state_ = State::BellStunned;
    state_sec_ = 0.0;
    waiting_door_idx_ = -1;
    return true;
}

void CatActor::begin_trap_fall(double land_uy) {
    if (control_mode_ != ControlMode::LiveAi || state_ != State::Walk) {
        return;
    }
    state_ = State::TrapFall;
    state_sec_ = 0.0;
    trap_land_uy_ = land_uy;
    waiting_door_idx_ = -1;
    behind_items_ = false;
    sitting_pose_ = false;
    uy_ += shaft_speed_px_per_sec_ * kSimStepSec;  // the first drop is in the step it steps on it
    anim_count_ = pre_walk_anim_count_;
    anim_pose_ = 4;
    anim_tick_sec_ = 0.0;
}

void CatActor::test_start_shaft_fall(int shaft, double wx, double uy) {
    shaft_idx_ = static_cast<std::size_t>(shaft);
    wx_ = wx;
    uy_ = uy;
    state_ = State::ShaftFall;
    state_sec_ = 0.0;
}

void CatActor::test_place_walking(double wx, double uy, int dir) {
    wx_ = wx;
    uy_ = uy;
    move_dir_ = (dir >= 0) ? 1 : -1;
    facing_right_ = (move_dir_ > 0);
    state_ = State::Walk;
    state_sec_ = 0.0;
    ai_goal_ = (kind_ == Kind::Goro) ? AiGoal::Patrol : AiGoal::ChaseMappy;
    waiting_for_rise_ = false;
    waiting_for_ceil_dip_ = false;
    waiting_door_idx_ = -1;
}

void CatActor::nudge_x(double dx) {
    wx_ += dx;
}

void CatActor::update_scripted(double dt_sec) {
    if (control_mode_ != ControlMode::Scripted || dt_sec <= 0.0) {
        return;
    }
    switch (state_) {
        case State::Walk:
            state_sec_ += dt_sec;
            anim_sec_ += dt_sec;
            wx_ += move_dir_ * walk_speed_px_per_sec_ * dt_sec;
            break;

        case State::DoorKnockback: {
            state_sec_ += dt_sec;
            if (state_sec_ + kTimeEpsilon >= kKnockbackDurationSec) {
                wx_ = knock_origin_wx_ + knock_dir_ * kScriptedKnockbackDx.back() + knock_dir_;
                state_ = State::Stunned;
                state_sec_ = 0.0;
            } else {
                const double t = state_sec_ / kKnockbackDurationSec;
                const double dx = interpolate_1d(
                    kScriptedKnockbackDx, t * static_cast<double>(kScriptedKnockbackDx.size() - 1));
                wx_ = knock_origin_wx_ + knock_dir_ * dx + knock_dir_;
            }
            break;
        }

        case State::SweptByWave: {
            state_sec_ += dt_sec;
            if (state_sec_ + kTimeEpsilon >= kScriptedSweepDurationSec) {
                state_ = State::Inactive;
            } else {
                const double step = std::floor(state_sec_ * kWaveCarrySpeedPxPerSec + 1e-6);
                wx_ = sweep_start_wx_ + move_dir_ * step;
            }
            break;
        }

        default:
            break;
    }
}

bool CatActor::touches_mappy(const LiveUpdateContext& ctx) const {
    return std::abs(uy_ - ctx.mappy_uy) <= 2.0 &&
           std::abs((wx_ - kCatLayoutOffsetX) - ctx.mappy_wx) <= 4.5;
}

// A walking cat (not one standing to choose its way) catches Mappy on his floor when, by
// whole pixels before this step's move, he is within 4 px of it either side.
bool CatActor::reaches_mappy_at(double mappy_wx, double mappy_uy) const {
    if (std::floor(uy_ + 1e-6) != std::floor(mappy_uy + 1e-6)) {
        return false;
    }
    const double dx = std::floor(wx_ + 1e-6) - kCatLayoutOffsetX - std::floor(mappy_wx + 1e-6);
    return std::abs(dx) <= 4.0;
}

void CatActor::check_catch_mappy(const LiveUpdateContext& ctx) {
    if (state_ != State::Walk) {
        return;
    }
    if (chimney_rest_sec_ > 0.0) {
        return;
    }
    if (ctx.mappy_thrown_dir != 0) {
        // Thrown, he is met where his next step puts him.
        if (reaches_mappy_at(ctx.mappy_thrown_lead_wx, ctx.mappy_uy)) {
            // A door is throwing him: the cat is knocked the same way instead (no points).
            hit_by_door(ctx.mappy_thrown_dir, true);
            bumped_ = true;
            // The brain throws it after this step's move: it starts from where it stands.
            state_sec_ = -kSimStepSec;
        }
        return;
    }
    if (reaches_mappy_at(ctx.mappy_catch_wx, ctx.mappy_uy)) {
        ctx.mappy_caught_out = true;
        ctx.caught_by_cat = true;
        ctx.caught_cat_wx = std::floor(wx_ + 1e-6) - kCatLayoutOffsetX;
        ctx.caught_cat_uy = std::floor(uy_ + 1e-6);
    }
}

void CatActor::begin_hop_off_ledge(const TrampolineShaftDef& sh, int dir) {
    shaft_idx_ = static_cast<std::size_t>(sh.id);
    arc_origin_wx_ = wx_;
    arc_origin_uy_ = uy_;
    arc_dir_ = dir;
    facing_right_ = (dir > 0);
    anim_flip_ = (dir > 0);
    behind_items_ = false;
    sitting_pose_ = false;
    if (kind_ == Kind::Goro && !waiting_for_rise_) {
        target_floor_uy_ = uy_;
    }
    state_ = State::HopOffLedge;
    state_sec_ = 0.0;
    hop_from_knock_ = false;
}

void CatActor::begin_shaft_fall(double center_wx, double start_uy) {
    chimney_drop_ = false;
    wx_ = center_wx;
    uy_ = start_uy;
    state_ = State::ShaftFall;
    state_sec_ = 0.0;
    anim_sec_ = 0.0;
    aim_latch_done_ = false;
    rise_tick_sec_ = 0.0;
    move_dir_ = 0;
    facing_right_ = false;
    anim_count_ = 0xFF;  // the facing of the hop stays until the first pose step
    anim_pose_ = 4;
    anim_tick_sec_ = 0.0;
}

void CatActor::begin_aimed_rise(int dir, const LiveUpdateContext& ctx) {
    catch_up_rise_picture_ = kind_ == Kind::Goro && control_mode_ == ControlMode::LiveAi
        && state_ == State::TrampolineRise && shown_.valid && anim_count_ == 0;
    int recorded_dir = dir;
    if (ctx.demo_cat_script != nullptr) {
        const bool found = is_goro()
            ? ctx.demo_cat_script->goro_next_side(DemoCatDecision::Rise, recorded_dir)
            : ctx.demo_cat_script->meowky_next_side(ai_slot_, DemoCatDecision::Rise, recorded_dir);
        if (found) {
            dir = recorded_dir;
        }
    }
    arc_dir_ = (dir >= 0) ? 1 : -1;
    facing_right_ = (arc_dir_ > 0);
    state_ = State::AimedRise;
    state_sec_ = 0.0;
    aim_latch_done_ = false;
    rise_tick_sec_ = 0.0;
}

// The floor right under a shaft's ceiling (the row a ceiling bounce records, mappy.event_y):
// the top floor, or the attic floor where the shaft opens into the attic.
double CatActor::ceiling_floor_uy(const MansionLayout& layout, std::size_t shaft_idx) {
    if (shaft_idx >= layout.shafts.size()) {
        return kTopFloorUy;
    }
    return layout.shafts[shaft_idx].ceiling_bounce_uy + kCeilingToFloorUy;
}

// Which side of the cat Mappy is on, in whole pixels: -1 left, 1 right (level counts as right).
int CatActor::mappy_side(const LiveUpdateContext& ctx) const {
    const double dx = std::floor(wx_ + 1e-6) - kCatLayoutOffsetX - std::floor(ctx.mappy_wx + 1e-6);
    return (dx > 0.0) ? -1 : 1;
}

// A standing cat with no direction: the chaser heads for Mappy's side; the others pick a side
// at random.
int CatActor::choose_side(const LiveUpdateContext& ctx) const {
    int side = 0;
    if (ctx.demo_cat_script != nullptr
        && ctx.demo_cat_script->meowky_next_side(ai_slot_, DemoCatDecision::Floor, side)) {
        return side;
    }
    if (ai_role_ == AiRole::Chaser) {
        int held = 0;
        if (cat_side_script::at_step(ai_slot_, held)) {
            return held;
        }
        return mappy_side(ctx);
    }
    if (!cat_side_script::pop(ai_slot_, side)) {
        side = ((ctx.rng() & 1u) != 0u) ? -1 : 1;
    }
    return side;
}

void CatActor::update_meowky_ai(const LiveUpdateContext& ctx) {
    check_catch_mappy(ctx);

    switch (ai_goal_) {
        case AiGoal::ChaseMappy:
            if (state_ == State::Idle) {
                if (ai_role_ == AiRole::Chaser || move_dir_ == 0) {
                    move_dir_ = choose_side(ctx);
                }
                if (move_dir_ != 0) {
                    facing_right_ = (move_dir_ > 0);
                    state_ = State::Walk;
                    state_sec_ = 0.0;
                }
            } else if (state_ == State::TrampolineRise &&
                       std::floor(uy_ + 1e-6) <= std::floor(ctx.mappy_shaft_lead_uy + 1e-6)) {
                // Any cat rising to Mappy's height (whole pixels) steps off toward his side.
                begin_aimed_rise(mappy_side(ctx), ctx);
                // When that height is one Mappy holds as he takes a direction this step, the
                // game's cat, which saw the hold as it came, met it before its last rise and
                // held there: this frame already shows it turned his way, at that height.
                const double before_rise_uy = uy_ + shaft_speed_px_per_sec_ * kSimStepSec;
                if (ctx.mappy_took_rise_aim && shown_.valid
                    && std::floor(before_rise_uy + 1e-6) <= std::floor(ctx.mappy_uy + 1e-6)) {
                    shown_.frame = select_sprite_frame();
                    shown_.flip = facing_right_;
                    shown_.uy = before_rise_uy;
                }
            }
            break;

        case AiGoal::AvoidObstacleFloor:
            if (state_ != State::TrampolineRise) {
                break;
            }
            if (waiting_for_rise_) {
                waiting_for_rise_ = false;
                if (ctx.mappy_in_air) {
                    ai_goal_ = AiGoal::ChaseMappy;
                    break;
                }
                target_floor_uy_ = (obstacle_floor_uy_ <= 160.0)
                    ? (obstacle_floor_uy_ + kFloorSpacing)
                    : (obstacle_floor_uy_ - kFloorSpacing);
                break;  // the height is looked at from the next step
            }
            if (std::floor(uy_ + 1e-6) <= target_floor_uy_) {
                begin_aimed_rise(escape_dir_, ctx);
                ai_goal_ = AiGoal::ChaseMappy;
            }
            break;

        case AiGoal::RecoverFromCeiling:
            if (state_ == State::TrampolineDip) {
                waiting_for_ceil_dip_ = false;
            } else if (!waiting_for_ceil_dip_ && state_ == State::TrampolineRise) {
                const double ceil_fl_uy = (shaft_idx_ < ctx.layout.shafts.size())
                    ? (effective_rise_shaft(ctx.layout, shaft_idx_, ctx.trampolines).ceiling_bounce_uy
                       + kCeilingToFloorUy)
                    : ceiling_floor_uy(ctx.layout, shaft_idx_);
                if (std::floor(uy_ + 1e-6) <= ceil_fl_uy) {
                    begin_aimed_rise(mappy_side(ctx), ctx);
                    ai_goal_ = AiGoal::ChaseMappy;
                }
            }
            break;

        default:
            ai_goal_ = AiGoal::ChaseMappy;
            break;
    }
}

void CatActor::update_goro_ai(double dt_sec, const LiveUpdateContext& ctx) {
    const double highest_floor_uy = ctx.layout.top_floor_uy;
    // The 1000 sign follows him while he stands, then stays where it was.
    if (surprise_sec_ > 0.0) {
        surprise_sec_ = std::max(0.0, surprise_sec_ - dt_sec);
    }
    if (surprise_sec_ > 0.0 && state_ == State::Idle) {
        sign_wx_ = wx_ - kGoroSignOffset;
        sign_uy_ = uy_ - kGoroSignOffset;
    }
    if (uy_ < highest_floor_uy + 2.0 && state_ == State::Walk) {
        patrol_vdir_ = 1;
    } else if (uy_ > ctx.layout.bottom_floor_uy - 2.0 && state_ == State::Walk) {
        patrol_vdir_ = -1;
    }

    switch (ai_goal_) {
        case AiGoal::Patrol:
            if (state_ == State::Idle || state_ == State::Walk) {
                double item_wx = 0.0;
                if (!waiting_for_rise_ && scan_goro_items(wx_, uy_, ctx.items, item_wx) == 1) {
                    behind_items_ = true;
                    ai_goal_ = AiGoal::ApproachItem;
                    break;
                }
                // After meeting something (a turn, a knock) he does not catch
                // until a rise has taken him to the next floor.
                if (!waiting_for_rise_) {
                    check_catch_mappy(ctx);
                }
                if (state_ == State::Idle) {
                    move_dir_ = patrol_hdir_;
                    facing_right_ = (move_dir_ > 0);
                    state_ = State::Walk;
                    state_sec_ = 0.0;
                }
            } else if (state_ == State::TrampolineRise) {
                if (waiting_for_ceil_dip_) {
                    break;
                }
                double goal_uy = target_floor_uy_;
                if (waiting_for_rise_) {
                    // A floor above the top one is never reached: he rises to the ceiling.
                    goal_uy = std::min(target_floor_uy_ + patrol_vdir_ * kFloorSpacing,
                                       ctx.layout.bottom_floor_uy);
                }
                if (std::floor(uy_ + 1e-6) <= goal_uy) {
                    waiting_for_rise_ = false;
                    begin_aimed_rise(patrol_hdir_, ctx);
                }
            } else if (state_ == State::TrampolineDip) {
                waiting_for_ceil_dip_ = false;
            }
            break;

        case AiGoal::ApproachItem: {
            double item_wx = 0.0;
            const int scan = scan_goro_items(wx_, uy_, ctx.items, item_wx);
            // He waits for the item's spot and catches no one meanwhile; walking
            // past it (scan 0) keeps him waiting until a turn or a shaft.
            if (waiting_for_rise_) {
                ai_goal_ = AiGoal::Patrol;
            } else if (scan == 2) {
                // The game sets the whole pixel to the item's and keeps the fraction.
                wx_ = item_wx + (wx_ - std::floor(wx_ + 1e-6));
                move_dir_ = 0;
                state_ = State::Idle;
                sitting_pose_ = true;
                facing_right_ = false;
                hide_timer_sec_ = goro_hide_duration_sec_;
                ai_goal_ = AiGoal::HidingBehindItem;
            }
            break;
        }

        case AiGoal::HidingBehindItem:
            // Mappy reaching him takes the item: 1000 points, and he stands
            // surprised holding up the sign instead of catching.
            if (touches_mappy(ctx)) {
                ++ctx.goro_surprise_bonus_out;
                surprise_sec_ = kGoroSurpriseSec;
                sign_wx_ = wx_ - kGoroSignOffset;
                sign_uy_ = uy_ - kGoroSignOffset;
                // Mappy is met a step behind the cats' clock: the surprise has already run a step.
                hide_timer_sec_ = kGoroSurpriseSec - kSimStepSec;
                ai_goal_ = AiGoal::SurprisedBehindItem;
                // He shows surprised with the sign at once, not a step later like his other pictures.
                if (shown_.valid) {
                    shown_.frame = select_sprite_frame();
                }
                break;
            }
            [[fallthrough]];

        case AiGoal::SurprisedBehindItem:
            hide_timer_sec_ -= dt_sec;
            if (hide_timer_sec_ <= 1e-9) {
                // He shows sitting until his walk count writes its next pose (the count runs on
                // from before he sat down).
                if (ctx.demo_cat_script != nullptr) {
                    ctx.demo_cat_script->goro_next_side(DemoCatDecision::Resume, patrol_hdir_);
                }
                move_dir_ = patrol_hdir_;
                facing_right_ = (move_dir_ > 0);
                state_ = State::Walk;
                state_sec_ = 0.0;
                ai_goal_ = AiGoal::LeaveItem;
            }
            break;

        case AiGoal::TrapLanded:
            if (trap_land_delay_) {
                trap_land_delay_ = false;
                break;
            }
            ++ctx.goro_surprise_bonus_out;
            surprise_sec_ = kGoroSurpriseSec;
            sign_wx_ = wx_ - kGoroSignOffset;
            sign_uy_ = uy_ - kGoroSignOffset;
            hide_timer_sec_ = kGoroSurpriseSec - kSimStepSec;
            ai_goal_ = AiGoal::SurprisedBehindItem;
            sitting_pose_ = true;
            if (shown_.valid) {
                shown_.frame = select_sprite_frame();
            }
            break;

        case AiGoal::LeaveItem: {
            double item_wx = 0.0;
            if (scan_goro_items(wx_, uy_, ctx.items, item_wx) == 0) {
                behind_items_ = false;
                ai_goal_ = AiGoal::Patrol;
            }
            break;
        }

        default:
            ai_goal_ = AiGoal::Patrol;
            break;
    }
}

void CatActor::step_live_physics(double dt_sec, LiveUpdateContext& ctx) {
    // Wait until a previously opened normal door finishes swinging open.
    if (waiting_door_idx_ >= 0) {
        const std::size_t idx = static_cast<std::size_t>(waiting_door_idx_);
        if (idx >= ctx.doors.size() || !ctx.doors[idx].is_opening()) {
            waiting_door_idx_ = -1;
        }
    }

    switch (state_) {
        case State::Inactive:
        case State::Idle:
            break;

        case State::ChimneyWait:
            state_sec_ += dt_sec;
            if (ChimneyClock::steps() != chimney_checked_step_) {
                chimney_checked_step_ = ChimneyClock::steps();
                // It drops on its last beat.
                if (ChimneyClock::take_beat() && --chimney_beats_ <= 0) {
                    chimney_beats_ = -1;
                }
            }
            if (chimney_beats_ < 0) {
                // The fall starts from the whole height (the fraction is dropped).
                begin_shaft_fall(wx_, kChimneySpawnUy);
                chimney_drop_ = true;
                anim_count_ = kChimneyDropPoseCount;
                // Its facing stays the one the wave left it with until its first fall pose change.
                anim_flip_ = frozen_flip_;
                ai_goal_ = (kind_ == Kind::Goro) ? AiGoal::Patrol : AiGoal::ChaseMappy;
                waiting_for_rise_ = false;
                waiting_for_ceil_dip_ = false;
                step_live_physics(dt_sec, ctx);  // it drops at once
                return;
            }
            break;

        case State::SweptByWave:
            state_sec_ += dt_sec;
            if (state_sec_ > kSimStepSec + 1e-9) {
                wx_ += move_dir_ * kWaveCarrySpeedPxPerSec * dt_sec;
            }
            break;

        case State::DoorKnockback: {
            state_sec_ += dt_sec;
            const double t = std::min(1.0, state_sec_ / kKnockbackDurationSec);
            const double dx = interpolate_1d(kLiveKnockbackDx, t * (kLiveKnockbackDx.size() - 1));
            wx_ = knock_origin_wx_ + knock_dir_ * dx;
            // Thrown along the floor it still asks a shut door under its front edge to open.
            {
                const double whole_wx = std::floor(wx_ + 1e-6);
                const double probe_wx = (knock_dir_ < 0) ? (whole_wx - 1.0) : (whole_wx + 14.0);
                for (Door& d : ctx.doors) {
                    if (d.is_power() || !d.is_closed() || std::abs(d.floor_uy() - uy_) > 2.0) {
                        continue;
                    }
                    const double hinge = d.hinge_wx();
                    if (probe_wx >= hinge - 0.5 && probe_wx < hinge + 7.5) {
                        d.open();
                    }
                }
            }
            // The knock reads the floor under the cat's feet each step: past the end of
            // its floor over a shaft it hops off the ledge the way it is knocked; at an end
            // with no shaft the knock stops there and the stun starts.
            for (const FloorSegment& fl : ctx.layout.floors) {
                if (std::abs(fl.uy - uy_) > 2.0) {
                    continue;
                }
                const double min_wx = fl.x_min + kCatLayoutOffsetX;
                const double max_wx = fl.x_max + kCatLayoutOffsetX;
                const double from_wx = knock_origin_wx_;
                if (from_wx < min_wx - 2.0 || from_wx > max_wx + 2.0) {
                    continue;
                }
                // Knocked left, the whole-pixel part decides (the fraction lies behind it).
                if ((knock_dir_ < 0 && std::floor(wx_ + 1e-6) <= min_wx) || (knock_dir_ > 0 && wx_ >= max_wx)) {
                    const double edge_wx = (knock_dir_ < 0) ? min_wx : max_wx;
                    const TrampolineShaftDef* sh = find_ledge_shaft(ctx.layout, edge_wx, uy_, knock_dir_);
                    if (sh != nullptr && knock_dir_ > 0 && std::abs(sh->bottom_floor_uy - uy_) <= 2.0) {
                        // Knocked right onto the shaft's own floor (by its trampoline) the edge ends
                        // the throw where it got to; knocked left there it hops in as anywhere else.
                        state_sec_ = kKnockbackDurationSec;
                        break;
                    }
                    // Off the ledge over a shaft the hop starts where the knock left it.
                    if (sh == nullptr) {
                        wx_ = edge_wx;
                    }
                    if (sh != nullptr) {
                        move_dir_ = knock_dir_;
                        begin_hop_off_ledge(*sh, knock_dir_);
                        // Its picture is not turned the way it hops: it shows unflipped.
                        anim_flip_ = false;
                        hop_from_knock_ = true;
                        bumped_ = false;
                        return;
                    }
                    state_sec_ = kKnockbackDurationSec;
                }
                break;
            }
            if (state_sec_ + 1e-9 >= kKnockbackDurationSec) {
                state_ = State::Stunned;
                state_sec_ = 0.0;
            }
            break;
        }

        case State::Stunned:
            state_sec_ += dt_sec;
            if (state_sec_ + 1e-9 >= stun_duration_sec_) {
                state_ = State::Blinking;
                state_sec_ = 0.0;
            }
            break;

        case State::Blinking:
            state_sec_ += dt_sec;
            if (state_sec_ + 1e-9 >= kBlinkDurationSec) {
                // The stunned pose and facing stay until the walk's first pose step.
                state_ = State::Walk;
                state_sec_ = 0.0;
                anim_count_ = 0;
                anim_pose_ = bumped_ ? 8 : 6;
                bumped_ = false;
                anim_flip_ = facing_right_;
                anim_tick_sec_ = 0.0;
                move_dir_ = knock_dir_;
                facing_right_ = (move_dir_ > 0);
            }
            break;

        case State::TrapFall:
            uy_ += shaft_speed_px_per_sec_ * dt_sec;
            anim_sec_ += dt_sec;
            if (uy_ + 1e-9 >= trap_land_uy_) {
                // Landed on the floor under it (the drawn y is not snapped until it walks on).
                state_sec_ = 0.0;
                if (kind_ == Kind::Goro) {
                    uy_ = trap_land_uy_;
                    state_ = State::Idle;
                    patrol_hdir_ = facing_right_ ? 1 : -1;
                    ai_goal_ = AiGoal::TrapLanded;
                    trap_land_delay_ = true;
                    waiting_for_rise_ = false;
                    waiting_for_ceil_dip_ = false;
                } else {
                    state_ = State::TrapStunned;
                    trap_landed_ = true;
                }
            } else {
                advance_fall_anim(dt_sec);
            }
            break;

        case State::TrapStunned:
            state_sec_ += dt_sec;
            if (state_sec_ + 1e-9 >= kTrapStunSec) {
                uy_ = trap_land_uy_;
                state_ = State::Idle;
                state_sec_ = 0.0;
                ai_goal_ = AiGoal::ChaseMappy;
                waiting_for_rise_ = false;
                waiting_for_ceil_dip_ = false;
            }
            break;

        case State::BellStunned: {
            state_sec_ += dt_sec;
            if (state_sec_ + 1e-9 < kBellStunSec) {
                break;
            }
            // It drops straight down: back onto its floor, or into the shaft under it.
            for (const FloorSegment& fl : ctx.layout.floors) {
                const double fx = wx_ - kCatLayoutOffsetX;
                if (std::abs(uy_ - fl.uy) <= 0.5 && fx >= fl.x_min - 1e-6 && fx <= fl.x_max + 1e-6) {
                    uy_ = fl.uy;
                    state_ = State::Walk;
                    state_sec_ = 0.0;
                    move_dir_ = facing_right_ ? 1 : -1;
                    return;
                }
            }
            for (const TrampolineShaftDef& sh : ctx.layout.shafts) {
                const double center_wx = sh.actor_center_wx + kCatLayoutOffsetX;
                if (std::abs(wx_ - center_wx) <= sh.tramp_w * 0.5 && shaft_serves_floor(sh, uy_)) {
                    shaft_idx_ = static_cast<std::size_t>(sh.id);
                    begin_shaft_fall(center_wx, uy_);
                    return;
                }
            }
            state_ = State::Walk;
            state_sec_ = 0.0;
            move_dir_ = facing_right_ ? 1 : -1;
            break;
        }

        case State::HopOffLedge: {
            state_sec_ += dt_sec;
            const double t = std::min(1.0, state_sec_ / kHopDurationSec);
            const Vec2d off = interpolate_2d(kHopArc, t * (kHopArc.size() - 1));
            wx_ = arc_origin_wx_ + arc_dir_ * off.x;
            uy_ = arc_origin_uy_ + off.y;
            if (state_sec_ + 1e-9 >= kHopDurationSec) {
                // The hop ends over the shaft; the fall starts where it ended (x as it is).
                begin_shaft_fall(wx_, arc_origin_uy_ + shaft_speed_px_per_sec_ * kSimStepSec);
            }
            break;
        }

        case State::ShaftFall: {
            if (chimney_rest_sec_ > 0.0) {
                chimney_rest_sec_ -= dt_sec;
                if (chimney_rest_sec_ <= 0.0) {
                    chimney_rest_sec_ = 0.0;
                    sitting_pose_ = false;
                    move_dir_ = -1;
                    patrol_hdir_ = -1;
                    patrol_vdir_ = 1;
                    facing_right_ = false;
                    state_ = State::Walk;
                    state_sec_ = 0.0;
                    ai_goal_ = AiGoal::Patrol;
                }
                break;
            }

            const double prev_uy = uy_;
            uy_ += shaft_speed_px_per_sec_ * dt_sec;
            anim_sec_ += dt_sec;
            const int count_before = anim_count_;
            const int pose_before = anim_pose_;
            const bool flip_before = anim_flip_;
            const double tick_before = anim_tick_sec_;
            advance_fall_anim(dt_sec);

            if (uy_ + 1e-6 >= kFallThroughOutUy) {
                // Falling past the bottom edge through a torn trampoline returns the cat to the
                // top drop above the chimney.
                begin_shaft_fall(kChimneyDropWx,
                                 kFallThroughRespawnUy + shaft_speed_px_per_sec_ * kSimStepSec);
                chimney_drop_ = true;
                anim_count_ = count_before;
                anim_flip_ = flip_before;
                break;
            }

            // Dropped down the chimney: it stops on the first floor under it, or falls on
            // into the shaft under it. A cat that fell into a shaft under the chimney from a
            // floor keeps that shaft.
            double chimney_floor_uy = -1.0;
            if (chimney_drop_ && std::abs(wx_ - kChimneyDropWx) <= 2.0) {
                chimney_floor_uy = drop_landing_uy(ctx.layout, wx_ - kCatLayoutOffsetX, kChimneySpawnUy, shaft_idx_);
            }
            if (chimney_floor_uy > 0.0 && uy_ + 1e-6 >= chimney_floor_uy) {
                uy_ = chimney_floor_uy;
                // The landing step leaves the pose counter alone.
                anim_count_ = count_before;
                anim_pose_ = pose_before;
                anim_flip_ = flip_before;
                anim_tick_sec_ = tick_before;
                if (kind_ == Kind::Goro) {
                    sitting_pose_ = true;
                    facing_right_ = false;
                    chimney_rest_sec_ = kGoroChimneyRestSec;
                } else {
                    state_ = State::Idle;
                    move_dir_ = 0;
                    ai_goal_ = AiGoal::ChaseMappy;
                }
                break;
            }

            const double shaft_bottom_uy = (shaft_idx_ < ctx.layout.shafts.size())
                ? ctx.layout.shafts[shaft_idx_].bottom_floor_uy : ctx.layout.bottom_floor_uy;
            const bool own_trampoline_torn =
                shaft_idx_ < ctx.trampolines.size() && ctx.trampolines[shaft_idx_].is_broken();
            if (!own_trampoline_torn && uy_ + 1e-6 >= shaft_bottom_uy) {
                // The step that lands on the trampoline leaves the pose counter alone.
                anim_count_ = count_before;
                anim_pose_ = pose_before;
                anim_flip_ = flip_before;
                anim_tick_sec_ = tick_before;
                if (shaft_idx_ < ctx.trampolines.size()) {
                    // The game's dip: its path by the trampoline's frame at the landing.
                    dip_path_.begin(ctx.trampolines[shaft_idx_], true);
                    state_ = State::TrampolineDip;
                    state_sec_ = 0.0;
                    step_dip(ctx);
                } else {
                    state_ = State::TrampolineRise;
                    state_sec_ = 0.0;
                }
            } else if (own_trampoline_torn) {
                // Falling past a torn trampoline, an intact lower trampoline in the same column
                // catches the cat, or a solid floor below stops the fall.
                bool caught_below = false;
                for (std::size_t i = 0; i < ctx.layout.shafts.size() && i < ctx.trampolines.size(); ++i) {
                    if (i == shaft_idx_ || ctx.trampolines[i].is_broken()) {
                        continue;
                    }
                    const TrampolineShaftDef& sh = ctx.layout.shafts[i];
                    if (std::abs((wx_ - kCatLayoutOffsetX) - sh.actor_center_wx) <= sh.tramp_w * 0.5
                        && sh.bottom_floor_uy > shaft_bottom_uy + 1.0
                        && uy_ + 1e-6 >= sh.bottom_floor_uy) {
                        shaft_idx_ = i;
                        anim_count_ = count_before;
                        anim_pose_ = pose_before;
                        anim_flip_ = flip_before;
                        anim_tick_sec_ = tick_before;
                        dip_path_.begin(ctx.trampolines[shaft_idx_], true);
                        state_ = State::TrampolineDip;
                        state_sec_ = 0.0;
                        step_dip(ctx);
                        caught_below = true;
                        break;
                    }
                }
                if (!caught_below) {
                    const double fx = wx_ - kCatLayoutOffsetX;
                    for (const FloorSegment& fl : ctx.layout.floors) {
                        if (fl.uy > shaft_bottom_uy + 2.0 && fx >= fl.x_min - 1e-6 && fx <= fl.x_max + 1e-6
                            && prev_uy < fl.uy + 1e-6 && uy_ + 1e-6 >= fl.uy) {
                            uy_ = fl.uy;
                            anim_count_ = count_before;
                            anim_pose_ = pose_before;
                            anim_flip_ = flip_before;
                            anim_tick_sec_ = tick_before;
                            if (kind_ == Kind::Goro) {
                                sitting_pose_ = true;
                                facing_right_ = false;
                                chimney_rest_sec_ = kGoroChimneyRestSec;
                            } else {
                                state_ = State::Idle;
                                move_dir_ = 0;
                                ai_goal_ = AiGoal::ChaseMappy;
                            }
                            break;
                        }
                    }
                }
            }
            break;
        }

        case State::TrampolineDip: {
            state_sec_ += dt_sec;
            step_dip(ctx);
            break;
        }

        case State::TrampolineRise: {
            // The game looks for the ceiling from where the cat is, before the step's rise: it is
            // met while less than a pixel below the bounce height, and the bounce path's first
            // point is this step (the rise's pose counter stops).
            // With the house tiles cleared only the game's height limit turns the rise.
            const bool known_shaft = shaft_idx_ < ctx.layout.shafts.size();
            const TrampolineShaftDef merged_shaft = known_shaft
                ? effective_rise_shaft(ctx.layout, shaft_idx_, ctx.trampolines)
                : TrampolineShaftDef{};
            const double ceiling_uy = ceiling_tiles_gone_ ? kNoTileCeilingUy
                : (known_shaft ? merged_shaft.ceiling_bounce_uy : -1.0e9);
            const bool ceiling_now = (known_shaft || ceiling_tiles_gone_)
                && uy_ < ceiling_uy + 1.0 - 1e-6;
            if (!ceiling_now) {
                uy_ -= shaft_speed_px_per_sec_ * dt_sec;
                anim_sec_ += dt_sec;
                advance_fall_anim(dt_sec);
            }
            if (ceiling_now || (!known_shaft && uy_ <= kCeilingTriggerUy)) {
                ceil_base_uy_ = uy_;
                ceil_from_plain_rise_ = true;
                state_ = State::CeilingBounce;
                state_sec_ = ceiling_now ? dt_sec : 0.0;
                if (ceiling_now) {
                    uy_ = ceil_base_uy_ + interpolate_1d(kCeilingBounceDy,
                        std::min(1.0, state_sec_ / kCeilingBounceDurationSec) * (kCeilingBounceDy.size() - 1));
                }
                waiting_for_ceil_dip_ = true;
                if (kind_ == Kind::Goro) {
                    // Turned back by the ceiling he takes the shaft's highest floor on a later
                    // rise; his way up or down through the house stays as it was.
                    const double top_uy = known_shaft ? merged_shaft.top_floor_uy
                                                      : ctx.layout.top_floor_uy;
                    target_floor_uy_ = top_uy - patrol_vdir_ * kFloorSpacing;
                    waiting_for_rise_ = true;
                    ai_goal_ = AiGoal::Patrol;
                    behind_items_ = false;
                    sitting_pose_ = false;
                } else {
                    ai_goal_ = AiGoal::RecoverFromCeiling;
                }
            }
            break;
        }

        case State::AimedRise: {
            const TrampolineShaftDef sh = effective_rise_shaft(ctx.layout, shaft_idx_, ctx.trampolines);
            facing_right_ = (arc_dir_ > 0);
            double move_dt = dt_sec;
            if (!aim_latch_done_) {
                state_sec_ += dt_sec;
                if (state_sec_ + 1e-9 < kSimStepSec) {
                    break;
                }
                aim_latch_done_ = true;
                move_dt = std::max(0.0, state_sec_ - kSimStepSec);
                state_sec_ = 0.0;
                if (move_dt <= kTimeEpsilon) {
                    break;
                }
            }
            // A step at a time: the rise is caught on a step that finds the cat 1 to 3 px above a
            // floor line of the shaft (pulled up to 3 px above it, the fraction kept) and does not
            // move then; otherwise it rises a step. The arc out starts from the caught position.
            rise_tick_sec_ += move_dt;
            bool caught = false;
            while (rise_tick_sec_ + 1e-9 >= kSimStepSec) {
                rise_tick_sec_ -= kSimStepSec;
                for (int f = 0; sh.bottom_floor_uy - kFloorSpacing * f >= sh.top_floor_uy - 1e-6; ++f) {
                    const double fl_uy = sh.bottom_floor_uy - static_cast<double>(f) * kFloorSpacing;
                    const double above = fl_uy - std::floor(uy_ + 1e-9);
                    if (above >= 1.0 - 1e-9 && above <= 3.0 + 1e-9) {
                        uy_ -= 3.0 - above;
                        catch_floor_uy_ = fl_uy;
                        caught = true;
                        break;
                    }
                }
                if (caught) {
                    break;
                }
                uy_ -= shaft_speed_px_per_sec_ * kSimStepSec;
                if (uy_ <= sh.ceiling_bounce_uy - 0.5) {
                    break;
                }
            }
            if (caught) {
                arc_origin_wx_ = wx_;
                arc_origin_uy_ = uy_;
                state_sec_ = std::max(0.0, rise_tick_sec_);
                if (shaft_has_floor_on_side(sh, arc_dir_)) {
                    state_ = State::BounceToFloor;
                } else {
                    begin_wall_rebound();
                    // The game turns back once the tile column ahead is the shaft's wall: five
                    // steps from the shaft's centre, fewer when the rise was caught off it.
                    const double center_wx = sh.actor_center_wx + kCatLayoutOffsetX;
                    const int off_center = static_cast<int>(std::floor(arc_origin_wx_ + 1e-6) - std::floor(center_wx + 1e-6));
                    rebound_out_steps_ = std::clamp(5 - arc_dir_ * off_center, 1, 6);
                }
                break;
            }

            const double aim_ceil_trig = sh.ceiling_bounce_uy - 0.5;
            if (uy_ <= aim_ceil_trig) {
                ceil_base_uy_ = uy_;
                ceil_from_plain_rise_ = false;
                state_ = State::CeilingBounce;
                state_sec_ = 0.0;
                waiting_for_ceil_dip_ = true;
                if (kind_ == Kind::Goro) {
                    target_floor_uy_ = sh.top_floor_uy - patrol_vdir_ * kFloorSpacing;
                    waiting_for_rise_ = true;
                    ai_goal_ = AiGoal::Patrol;
                    behind_items_ = false;
                    sitting_pose_ = false;
                } else {
                    ai_goal_ = AiGoal::RecoverFromCeiling;
                }
            }
            break;
        }

        case State::CeilingBounce: {
            state_sec_ += dt_sec;
            const double t = std::min(1.0, state_sec_ / kCeilingBounceDurationSec);
            uy_ = ceil_base_uy_ + interpolate_1d(kCeilingBounceDy, t * (kCeilingBounceDy.size() - 1));
            // The end of the path is held a step; the fall then starts from the whole pixel
            // with its low bit cleared, where the cat is across.
            if (state_sec_ + 1e-9 >= kCeilingBounceDurationSec + kSimStepSec) {
                const int count = anim_count_;
                begin_shaft_fall(wx_, 2.0 * std::floor((uy_ + 1e-6) / 2.0)
                                          + shaft_speed_px_per_sec_ * kSimStepSec);
                if (ceil_from_plain_rise_) {
                    // The fall pose starts over, still on the rise's pose counter.
                    anim_count_ = count;
                }
            }
            break;
        }

        case State::WallRebound: {
            update_live_motion_wall_rebound(dt_sec);
            break;
        }

        case State::BounceToFloor: {
            // The game looks at the tile column ahead each step (its own column going left, the
            // one under its right edge going right): a shut door's hinge there turns the hop into
            // the rebound, which shares the start of the arc.
            {
                const int gx = static_cast<int>(std::floor(wx_ - 1.0 + 1e-6));
                const int ahead_col = (arc_dir_ < 0 ? gx : gx + 15) >> 3;
                bool blocked = false;
                for (const Door& d : ctx.doors) {
                    if (!d.is_power() && d.is_closed() && std::abs(d.floor_uy() - catch_floor_uy_) < 6.0
                        && static_cast<int>(std::floor(d.hinge_wx() / 8.0 + 1e-6)) == ahead_col) {
                        blocked = true;
                    }
                }
                if (blocked) {
                    begin_wall_rebound();
                    update_live_motion_wall_rebound(dt_sec);
                    break;
                }
            }
            // One arc point a step, the last one held a step before landing.
            state_sec_ += dt_sec;
            const double idx = std::min(state_sec_ / kSimStepSec, static_cast<double>(kBounceArc.size() - 1));
            const Vec2d off = interpolate_2d(kBounceArc, idx);
            wx_ = arc_origin_wx_ + arc_dir_ * off.x;
            uy_ = arc_origin_uy_ + off.y;
            if (state_sec_ + 1e-9 >= kBounceDurationSec) {
                wx_ = arc_origin_wx_ + arc_dir_ * 18.0;
                uy_ = catch_floor_uy_;
                move_dir_ = arc_dir_;
                facing_right_ = (arc_dir_ > 0);
                state_ = State::Idle;
                state_sec_ = 0.0;
                anim_sec_ = 0.0;
                // The arc leaves the pose counter at 1 and the standing pose shown.
                anim_count_ = 1;
                anim_pose_ = 0;
                anim_tick_sec_ = 0.0;
                waiting_for_rise_ = false;
                waiting_for_ceil_dip_ = false;
                if (kind_ == Kind::Goro) {
                    patrol_hdir_ = arc_dir_;
                    ai_goal_ = AiGoal::Patrol;
                    if (uy_ <= ctx.layout.top_floor_uy + 2.0) {
                        patrol_vdir_ = 1;
                    } else if (uy_ >= ctx.layout.bottom_floor_uy - 2.0) {
                        patrol_vdir_ = -1;
                    }
                } else {
                    ai_goal_ = AiGoal::ChaseMappy;
                }
            }
            break;
        }

        case State::Walk: {
            if (move_dir_ == 0) {
                state_ = State::Idle;
                break;
            }
            facing_right_ = (move_dir_ > 0);

            // 1. Door contact along the current floor.
            // The door tests go by whole pixels (the fraction does not count).
            const double whole_wx = std::floor(wx_ + 1e-6);
            const double probe_wx = (move_dir_ < 0) ? (whole_wx - 1.0) : (whole_wx + 14.0);
            for (std::size_t i = 0; i < ctx.doors.size(); ++i) {
                Door& d = ctx.doors[i];
                if (std::abs(d.floor_uy() - uy_) > 2.0) {
                    continue;
                }
                const double hinge = d.hinge_wx();
                bool opened_now = false;
                if (d.is_closed()) {
                    const bool touching = (probe_wx >= hinge - 0.5 && probe_wx < hinge + 7.5);
                    if (touching) {
                        if (!d.is_power()) {
                            if (waiting_door_idx_ < 0) {
                                opened_now = d.open();
                                waiting_door_idx_ = static_cast<int>(i);
                            }
                        } else {
                            // Closed power door acts as a barrier: reverse toward a shaft and flank around it.
                            // The walk animation still steps this step, with the old facing.
                            advance_walk_anim(dt_sec);
                            const int blocked_dir = move_dir_;
                            move_dir_ = -blocked_dir;
                            facing_right_ = (move_dir_ > 0);
                            obstacle_floor_uy_ = uy_;
                            escape_dir_ = blocked_dir;
                            if (kind_ == Kind::Goro) {
                                // Turning back keeps him under the items (he comes out from under
                                // them only after a hide or at a hop).
                                patrol_hdir_ = move_dir_;
                                // His next floor counts from the floor he turned on.
                                target_floor_uy_ = uy_;
                                waiting_for_rise_ = true;
                                ai_goal_ = AiGoal::Patrol;
                                sitting_pose_ = false;
                            } else {
                                ai_goal_ = AiGoal::AvoidObstacleFloor;
                                waiting_for_rise_ = true;
                            }
                            anim_sec_ += dt_sec;
                            return;
                        }
                    }
                }
                // A power door's leaf throws a cat walking into it as a wooden one does.
                if (d.is_opening()) {
                    const bool swings_against =
                        (move_dir_ < 0 && d.opens_right()) || (move_dir_ > 0 && !d.opens_right());
                    // Walking right, once the leaf shows its front column reaches the door's own
                    // column; a door opening left that has swung out two columns meets it a
                    // column sooner.
                    const double right_from = (d.swing_frame() >= 2 && !d.opens_right()) ? (d.wx() - 14.0)
                        : (d.swing_frame() >= 1) ? (d.wx() - 7.0) : (hinge - 14.0);
                    // Walking left, once the leaf has swung out two columns it meets the front
                    // column there.
                    const double left_to = (d.swing_frame() >= 2) ? (hinge + 24.0) : (hinge + 13.0);
                    const bool in_swing = (move_dir_ < 0)
                        ? (whole_wx >= hinge - 11.0 && whole_wx <= left_to)
                        : (whole_wx >= right_from && whole_wx <= hinge + 6.0);
                    if (swings_against && in_swing) {
                        // It scores when Mappy pushed it, or it is the last door he pressed and
                        // another cat opened it (not the cat it meets as it opens it).
                        if (d.mappy_request_pending() || (d.last_mappy_press() && !opened_now)) {
                            ++ctx.door_knock_bonus_out;
                        }
                        hit_by_door(d.opens_right() ? 1 : -1, true);
                        return;
                    }
                }
                // A closing door knocks a cat that has its hinge column ahead, from the
                // column under its front edge to two columns on, whichever way the cat
                // walks, back the way the door shuts.
                // The door is found by its own column (its left tile, whichever way it opens).
                // Until it has swung a step it knocks only a cat walking the way it shuts.
                const int shut_dir = d.opens_right() ? -1 : 1;
                if (d.has_swung_shut() && front_on_open_leaf(d, wx_, move_dir_)) {
                    if (d.mappy_request_pending()) {
                        ++ctx.door_knock_bonus_out;
                    }
                    hit_by_door(shut_dir, true);
                    return;
                }
                // A cat walking the way it shuts is met only on the door's first shutting
                // step as the cat sees it (the door works after the cats: frame 4 here).
                if (d.is_closing() && (d.has_swung_shut() || move_dir_ == shut_dir)
                    && (move_dir_ != shut_dir || d.swing_frame() <= 4)) {
                    // Walking right, the reach is counted from the column past the door's own.
                    const double col_wx = (move_dir_ < 0 && !d.opens_right()) ? d.wx()
                        : (move_dir_ > 0) ? d.wx() + 16.0 : hinge;
                    const bool in_swing = (move_dir_ < 0)
                        ? (whole_wx >= col_wx + 1.0 && whole_wx < col_wx + 25.0)
                        : (whole_wx >= col_wx - 30.0 && whole_wx < col_wx - 6.0);
                    if (in_swing) {
                        if (d.mappy_request_pending()) {
                            ++ctx.door_knock_bonus_out;
                        }
                        hit_by_door(d.opens_right() ? -1 : 1, true);
                        return;
                    }
                }
            }

            // 2. Horizontal movement along floor.
            wx_ += move_dir_ * walk_speed_px_per_sec_ * dt_sec;
            anim_sec_ += dt_sec;
            advance_walk_anim(dt_sec);

            // 3. Ledge exit into trampoline shaft.
            for (const FloorSegment& fl : ctx.layout.floors) {
                if (std::abs(fl.uy - uy_) > 2.0) {
                    continue;
                }
                const double min_wx = fl.x_min + kCatLayoutOffsetX;
                const double max_wx = fl.x_max + kCatLayoutOffsetX;
                if (wx_ < min_wx - 2.0 || wx_ > max_wx + 2.0) {
                    continue;
                }
                // Walking left the whole-pixel part decides (the fraction lies behind him).
                if ((move_dir_ < 0 && std::floor(wx_ + 1e-6) <= min_wx) || (move_dir_ > 0 && wx_ + 1e-6 >= max_wx)) {
                    const TrampolineShaftDef* sh = find_ledge_shaft(ctx.layout, wx_, uy_, move_dir_);
                    if (sh != nullptr) {
                        begin_hop_off_ledge(*sh, move_dir_);
                        return;
                    }
                    wx_ = std::clamp(wx_, min_wx, max_wx);
                }
                break;
            }
            break;
        }
    }
}

// Hop blocked on the floor side: the rebound back into the shaft, then the fall.
void CatActor::begin_wall_rebound() {
    rebound_out_steps_ = 5;
    obstacle_floor_uy_ = catch_floor_uy_;
    escape_dir_ = -arc_dir_;
    if (kind_ == Kind::Goro) {
        patrol_hdir_ = -arc_dir_;
        waiting_for_rise_ = true;
        target_floor_uy_ = catch_floor_uy_;
        ai_goal_ = AiGoal::Patrol;
        behind_items_ = false;
        sitting_pose_ = false;
    } else {
        ai_goal_ = AiGoal::AvoidObstacleFloor;
        waiting_for_rise_ = true;
    }
    state_ = State::WallRebound;
}

// The rebound path with its turn after `out` steps toward the wall: the floor arc out, a step
// held, four steps back (one pixel each), and the fall a pixel further on.
std::array<Vec2d, 12> wall_rebound_path(int out) {
    std::array<Vec2d, 12> path{};
    for (int k = 0; k <= out; ++k) {
        path[static_cast<std::size_t>(k)] = kWallReboundPath[static_cast<std::size_t>(std::min(k, 5))];
        path[static_cast<std::size_t>(k)].x = static_cast<double>(k);
    }
    path[static_cast<std::size_t>(out + 1)] = path[static_cast<std::size_t>(out)];
    static constexpr std::array<double, 4> kBackDy = {1.0, 0.0, 1.0, 1.0};
    for (int k = 0; k < 4; ++k) {
        const Vec2d& prev = path[static_cast<std::size_t>(out + 1 + k)];
        path[static_cast<std::size_t>(out + 2 + k)] = {prev.x - 1.0, prev.y + kBackDy[static_cast<std::size_t>(k)]};
    }
    for (std::size_t k = static_cast<std::size_t>(out + 6); k < path.size(); ++k) {
        path[k] = path[static_cast<std::size_t>(out + 5)];
    }
    return path;
}

void CatActor::update_live_motion_wall_rebound(double dt_sec) {
    state_sec_ += dt_sec;
    const std::array<Vec2d, 12> path = wall_rebound_path(rebound_out_steps_);
    const double last = static_cast<double>(rebound_out_steps_ + 5);
    const double idx = std::min(state_sec_ / kSimStepSec, last);
    const Vec2d off = interpolate_2d(path, idx);
    wx_ = arc_origin_wx_ + arc_dir_ * off.x;
    uy_ = arc_origin_uy_ + off.y;
    if (state_sec_ + 1e-9 >= (last + 1.0) * kSimStepSec) {
        const bool rebound_flip = facing_right_;
        // The fall starts a pixel under where the rise was caught, without its fraction, a
        // pixel short of where the rebound turned back from five steps out.
        begin_shaft_fall(arc_origin_wx_ + arc_dir_ * (rebound_out_steps_ - 5),
                         std::floor(arc_origin_uy_ + 1e-6) + 1.0 + shaft_speed_px_per_sec_ * kSimStepSec);
        // The rebound path's end leaves the pose counter at 0, and its facing shows
        // until the first pose step.
        anim_count_ = 0;
        anim_flip_ = rebound_flip;
    }
}

void CatActor::update_live(double dt_sec, LiveUpdateContext& ctx) {
    if (control_mode_ != ControlMode::LiveAi || state_ == State::Inactive || dt_sec <= 0.0) {
        return;
    }
    shut_press_patch_ = false;
    prev_step_start_wx_ = step_start_wx_;
    prev_step_start_walking_ = step_start_walking_;
    step_start_wx_ = wx_;
    step_start_walking_ = state_ == State::Walk;

    if (!is_swept() && state_ != State::BellStunned && state_ != State::TrapFall
        && state_ != State::TrapStunned) {
        if (kind_ == Kind::Goro) {
            update_goro_ai(dt_sec, ctx);
        } else {
            update_meowky_ai(ctx);
        }
    }
    step_live_physics(dt_sec, ctx);
}

void CatActor::update_game_over(double dt_sec, LiveUpdateContext& ctx) {
    if (control_mode_ != ControlMode::LiveAi || kind_ == Kind::Goro || dt_sec <= 0.0) {
        return;
    }
    switch (state_) {
        case State::Walk:
            wx_ += move_dir_ * kGameOverWalkSpeedPxPerSec * dt_sec;
            anim_sec_ += dt_sec;
            advance_walk_anim(dt_sec);
            break;
        case State::Stunned:
            state_sec_ += dt_sec;
            if (state_sec_ + 1e-9 >= stun_duration_sec_) {
                state_ = State::Blinking;
                state_sec_ = 0.0;
            }
            break;
        case State::Blinking:
            // The cat walks off when the blink ends; the stunned pose and facing stay until the
            // walk's first pose step.
            state_sec_ += dt_sec;
            if (state_sec_ + 1e-9 >= kBlinkDurationSec) {
                state_ = State::Walk;
                state_sec_ = 0.0;
                anim_count_ = 0;
                anim_pose_ = 6;
                anim_flip_ = facing_right_;
                anim_tick_sec_ = 0.0;
                move_dir_ = knock_dir_;
                facing_right_ = (move_dir_ > 0);
            }
            break;
        case State::ShaftFall:
        case State::TrampolineDip:
        case State::TrampolineRise:
        case State::CeilingBounce:
            // A cat in a shaft keeps bouncing up and down it (no floor is taken).
            ceiling_tiles_gone_ = true;
            step_live_physics(dt_sec, ctx);
            break;
        default:
            break;
    }
}

int CatActor::select_sprite_frame() const {
    if (control_mode_ == ControlMode::Scripted) {
        if (state_ == State::DoorKnockback || state_ == State::Stunned || state_ == State::SweptByWave) {
            return 6;
        }
        const int k = static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6));
        return (k == 2) ? 1 : (k < 3 ? 0 : (((k - 3) / 4) & 1));
    }

    if (state_ == State::BellStunned) {
        return frozen_frame_;
    }
    if (state_ == State::TrapStunned) {
        return kTrapStunnedFrame;
    }
    if (surprise_sec_ > 1e-9 && state_ == State::Idle) {
        return kGoroSurpriseFrame;
    }
    if (sitting_pose_) {
        return 8;
    }
    switch (state_) {
        case State::SweptByWave:
        case State::ChimneyWait:
            return frozen_frame_;

        case State::DoorKnockback:
        case State::Stunned:
            return bumped_ ? 8 : 6;

        case State::Blinking: {
            const int blink_ticks = static_cast<int>(std::floor(state_sec_ / kSimStepSec + 1e-6));
            // The blink count runs down from 45; the cat is hidden while bit 2 of the count is clear.
            const int count = 45 - blink_ticks;
            const bool dark = blink_ticks > 0 && count > 0 && (count & 4) == 0;
            if (bumped_) {
                return (dark && kind_ == Kind::Meowky) ? 10 : 8;
            }
            return dark ? 9 : 6;
        }

        case State::HopOffLedge:
            // Knocked off the ledge it keeps a walking pose through the hop: the second when
            // thrown left, the first when thrown right.
            return hop_from_knock_ ? (knock_dir_ < 0 ? 1 : 0) : 7;
        case State::CeilingBounce:
            // Off a plain rise the game stays in the rise and holds its pose.
            if (ceil_from_plain_rise_ && control_mode_ == ControlMode::LiveAi) {
                return anim_pose_;
            }
            return 7;
        case State::AimedRise:
        case State::WallRebound:
        case State::BounceToFloor:
            return 7;

        case State::ShaftFall:
        case State::TrapFall:
        case State::TrampolineDip:
        case State::TrampolineRise: {
            if (control_mode_ == ControlMode::LiveAi && chimney_rest_sec_ <= 0.0) {
                return anim_pose_;
            }
            const int step = static_cast<int>(std::floor(anim_sec_ / (4.0 * kSimStepSec) + 1e-6));
            return 4 + (step & 1);
        }

        case State::Idle:
            // A live cat that has just landed still shows the pose it fell in.
            return (control_mode_ == ControlMode::LiveAi) ? anim_pose_ : 0;

        case State::Walk: {
            if (control_mode_ == ControlMode::LiveAi) {
                return anim_pose_;
            }
            const int step = static_cast<int>(std::floor(anim_sec_ / (3.0 * kSimStepSec) + 1e-6));
            return step & 3;
        }

        default:
            return 0;
    }
}

const char* CatActor::state_name() const {
    switch (state_) {
        case State::Inactive: return "inactive";
        case State::Idle: return "idle";
        case State::Walk: return "walk";
        case State::HopOffLedge: return "hop_off_ledge";
        case State::ShaftFall: return "shaft_fall";
        case State::TrampolineDip: return "trampoline_dip";
        case State::TrampolineRise: return "trampoline_rise";
        case State::AimedRise: return "aimed_rise";
        case State::CeilingBounce: return "ceiling_bounce";
        case State::WallRebound: return "wall_rebound";
        case State::BounceToFloor: return "bounce_to_floor";
        case State::DoorKnockback: return "door_knockback";
        case State::Stunned: return "stunned";
        case State::Blinking: return "blinking";
        case State::SweptByWave: return "swept_by_wave";
        case State::ChimneyWait: return "chimney_wait";
        case State::BellStunned: return "bell_stunned";
        case State::TrapFall: return "trap_fall";
        case State::TrapStunned: return "trap_stunned";
    }
    return "unknown";
}

void CatActor::emit_draw(FrameDrawList& out, const Camera& cam) const {
    if (state_ == State::Inactive) {
        return;
    }
    // The 1000 sign: gone one step before Goro stops looking surprised.
    if (surprise_sec_ > kSimStepSec + 1e-9 && surprise_sec_ <= kGoroSurpriseSec + 1e-9) {
        const double sign_sx = cam.sprite_to_screen_x(sign_wx_);
        if (sign_sx + 16.0 > 0.0 && sign_sx < kRefW) {
            ImageDrawCmd sign;
            sign.image = "sprites/goro";
            sign.frame_index = (state_ == State::Idle) ? kGoroSignFrame : kGoroSignWalkFrame;
            sign.frame_w = 16;
            sign.rel_x = sign_sx / kRefW;
            sign.rel_y = Camera::to_rel_y(sign_uy_);
            out.sprites.push_back(std::move(sign));
        }
    }
    const bool lagged = shown_.valid && control_mode_ == ControlMode::LiveAi;
    if (lagged && !shown_.visible) {
        return;
    }
    // A live cat's position has a fraction (8.8 fixed point in the original): its sprite sits at the
    // whole pixel part.
    const double draw_wx = lagged ? std::floor(shown_.wx + 1e-6) : wx_;
    const double draw_uy = lagged ? std::floor(shown_.uy + 1e-6) : uy_;
    const double sx = cam.sprite_to_screen_x(draw_wx);
    if (sx + 16.0 <= 0.0 || sx >= kRefW) {
        return;
    }

    ImageDrawCmd cmd;
    cmd.image = (kind_ == Kind::Goro) ? "sprites/goro" : "sprites/meowky";
    cmd.frame_index = lagged ? shown_.frame : select_sprite_frame();
    cmd.frame_w = 16;
    cmd.rel_x = sx / kRefW;
    cmd.rel_y = Camera::to_rel_y(draw_uy);
    cmd.flip_h = lagged ? shown_.flip : facing_right_;
    if (lagged && state_ == State::SweptByWave
        && std::abs(state_sec_ - kSimStepSec) < kTimeEpsilon && wave_hit_frame_ >= 0) {
        cmd.frame_index = wave_hit_frame_;
    }
    if (shut_press_patch_) {
        // Knocked late by Mappy's press: it shows thrown where it stood, not the step it walked on.
        cmd.frame_index = 6;
        cmd.flip_h = facing_right_;
        cmd.rel_x = cam.sprite_to_screen_x(std::floor(knock_origin_wx_ + 1e-6)) / kRefW;
    }
    out.sprites.push_back(std::move(cmd));
}

void CatActor::advance_walk_anim(double dt_sec) {
    pre_walk_anim_count_ = anim_count_;
    anim_tick_sec_ += dt_sec;
    while (anim_tick_sec_ + 1e-9 >= kSimStepSec) {
        anim_tick_sec_ -= kSimStepSec;
        anim_count_ = (anim_count_ + 1) & 0xFF;
        if ((anim_count_ & 2) != 0) {
            anim_count_ = (anim_count_ + 4) & 0xFF;
            anim_pose_ = (anim_count_ & 0x0C) >> 2;
            anim_flip_ = (move_dir_ > 0);
            sitting_pose_ = false;
        }
    }
}

void CatActor::advance_fall_anim(double dt_sec) {
    anim_tick_sec_ += dt_sec;
    while (anim_tick_sec_ + 1e-9 >= kSimStepSec) {
        anim_tick_sec_ -= kSimStepSec;
        anim_count_ = (anim_count_ - 1) & 0xFF;
        if ((anim_count_ & 2) != 0) {
            anim_pose_ = 4 + ((anim_count_ & 4) >> 2);
            anim_flip_ = false;
        }
    }
}

void CatActor::step_dip(LiveUpdateContext& ctx) {
    const TrampolineDipPath::Step st = dip_path_.step(ctx.trampolines[shaft_idx_], false, uy_, true);
    uy_ = st.uy;
    if (st.fell_through) {
        const int count = anim_count_;
        const bool flip = anim_flip_;
        begin_shaft_fall(wx_, 2.0 * std::floor((uy_ + 1e-6) / 2.0)
                                  + shaft_speed_px_per_sec_ * kSimStepSec);
        anim_count_ = count;
        anim_flip_ = flip;
        return;
    }
    if (st.ended) {
        state_ = State::TrampolineRise;
        state_sec_ = 0.0;
    }
}

void CatActor::capture_shown() {
    shown_.wx = wx_;
    shown_.uy = uy_;
    // A fresh rising count still has its first draw due when Goro takes his aim. Catch up
    // that rising draw before the aimed picture; the actor's counter and movement are unchanged.
    const bool catch_up_rise = catch_up_rise_picture_ && shown_.valid;
    catch_up_rise_picture_ = false;
    const int rise_count = (anim_count_ - 1) & 0xFF;
    shown_.frame = catch_up_rise ? 4 + ((rise_count & 4) >> 2) : select_sprite_frame();
    if (catch_up_rise) {
        shown_.uy = uy_ - shaft_speed_px_per_sec_ * kSimStepSec;
    }
    const bool counted = control_mode_ == ControlMode::LiveAi
        && (state_ == State::Walk || state_ == State::HopOffLedge || state_ == State::ShaftFall
            || state_ == State::TrapFall || state_ == State::TrampolineDip || state_ == State::TrampolineRise);
    shown_.flip = catch_up_rise ? false
        : ((state_ == State::SweptByWave || state_ == State::ChimneyWait)
           && control_mode_ == ControlMode::LiveAi)
        ? frozen_flip_
        : (counted ? anim_flip_ : facing_right_);
    // A cat the wave carried off waits on top of the chimney, still in its swept picture,
    // from the step after it is put there.
    shown_.visible = state_ != State::Inactive
        && !(state_ == State::ChimneyWait && state_sec_ < kTimeEpsilon);
    shown_.behind_items = behind_items_;
    shown_.valid = true;
}

}  // namespace mappy
