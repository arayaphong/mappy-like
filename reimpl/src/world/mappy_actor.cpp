#include "world/mappy_actor.hpp"

#include "core/arcade_constants.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace mappy {

namespace {

struct Vec2 {
    double x;
    double y;
};

// Continuous parabolic arc from floor 2 ledge (27, 176) into the left shaft (12, 175).
constexpr std::array<Vec2, 21> kHopOffLedgeArc = {{
    {27, 176}, {26, 176}, {26, 175}, {26, 174}, {25, 173},
    {25, 172}, {24, 171}, {23, 170}, {22, 170}, {21, 169},
    {20, 169}, {19, 169}, {18, 169}, {17, 169}, {16, 170},
    {15, 170}, {14, 171}, {13, 172}, {13, 173}, {12, 174},
    {12, 175},
}};

// Continuous parabolic rebound arc from left shaft (13, 236) onto floor 0 (29, 239).
constexpr std::array<Vec2, 19> kBounceToFloorArc = {{
    {13, 236}, {14, 235}, {15, 235}, {16, 234}, {17, 234},
    {18, 233}, {19, 233}, {20, 233}, {21, 233}, {22, 233},
    {23, 233}, {24, 234}, {25, 234}, {26, 234}, {27, 235},
    {28, 236}, {28, 237}, {29, 238}, {29, 239},
}};

// Shallow trampoline dip after falling down a shaft (starts with touchdown frame at uy=241).
constexpr std::array<double, 5> kShallowDipY = {241.0, 243.0, 245.0, 247.0, 247.0};
constexpr std::array<double, 5> kShallowDipLevel = {0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0, 2.0 / 3.0};

// Deep trampoline dip when hopping off Floor 0 directly onto the trampoline.
constexpr std::array<double, 6> kDeepDipY = {242.0, 245.0, 247.0, 249.0, 251.0, 251.0};
constexpr std::array<double, 6> kDeepDipLevel = {0.0, 0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0, 2.0 / 3.0};

constexpr std::array<double, 6> kTrampolineRiseDip = {
    1.0 / 3.0, 0.0, -1.0 / 3.0, -2.0 / 3.0, -1.0 / 3.0, 0.0
};

// ROM-verified cumulative (dx, dy) offsets for general multi-shaft arcade physics:
// HopOffLedge ($D0E6): 21 frames, ends at (+15, 0) from ledge onto actor_center_wx.
constexpr std::array<Vec2, 21> kArcadeHopArc = {{
    {1, 0},   {1, -1},  {1, -2},  {2, -3},  {2, -4},  {3, -5},  {4, -6},
    {5, -6},  {6, -7},  {7, -7},  {8, -7},  {9, -7},  {10, -7}, {11, -6},
    {12, -6}, {13, -5}, {14, -4}, {14, -3}, {15, -2}, {15, -1}, {15, 0},
}};

// BounceToFloor ($D111): 19 airborne frames after the 1-frame floor-aim hold,
// followed by touchdown on frame 20 at (+18, +3) relative to (center_wx, floor_uy - 3).
constexpr std::array<Vec2, 19> kArcadeBounceArc = {{
    {1, -1},  {2, -2},  {3, -2},  {4, -3},  {5, -3},  {6, -4},  {7, -4},
    {8, -4},  {9, -4},  {10, -4}, {11, -4}, {12, -3}, {13, -3}, {14, -3},
    {15, -2}, {16, -1}, {16, 0},  {17, 1},  {17, 2},
}};

// CeilingBounce ($EAE0): 11 frames cumulative dy from ceiling trigger uy.
constexpr std::array<double, 11> kCeilingBounceDy = {
    -2.0, -3.0, -4.0, -5.0, -5.0, -5.0, -5.0, -4.0, -3.0, -2.0, 0.0
};

// WallRebound ($D139): 5 frames cumulative (dx toward center, dy) after blocked outer-wall aim.
constexpr std::array<Vec2, 5> kWallReboundArc = {{
    {1, 1}, {2, 1}, {3, 2}, {4, 3}, {5, 4},
}};

template <std::size_t N>
Vec2 sample_curve(const std::array<Vec2, N>& pts, double step) {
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
double sample_scalar(const std::array<double, N>& vals, double step) {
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

}  // namespace

void MappyActor::reset() {
    state_ = State::Hidden;
    wx_ = 0.0;
    uy_ = 240.0;
    facing_right_ = true;
    floor_index_ = 0;
    walk_frames_ = 0.0;
    state_frames_ = 0.0;
    moving_visual_ = false;
    pose_override_ = -1;
    shaft_idx_ = 0;
    hop_right_ = false;
    origin_uy_ = 176.0;
    dip_from_floor0_ = false;
    target_floor_idx_ = 0;
    bounce_base_uy_ = 240.0;
    bounce_base_wx_ = 13.0;
    rise_stall_frames_ = 0.0;
    rise_exit_ready_ = false;
    rise_bounced_ = false;
    landing_reset_done_ = false;
    arc_origin_wx_ = 0.0;
    arc_origin_uy_ = 0.0;
    arc_dir_ = 1;
    fall_start_uy_ = 178.0;
    rise_start_uy_ = 247.0;
    rise_aim_dir_ = 0;
    dip_frames_ = 0.0;
    dip_sfx_done_ = false;
    tramp_bounce_timer_ = -1.0;
    ceiling_base_uy_ = 64.0;
    sprite_sp_ = 1;
}

void MappyActor::spawn(double wx, double uy, bool facing_right, int floor_index) {
    reset();
    state_ = State::OnFloor;
    wx_ = wx;
    uy_ = uy;
    facing_right_ = facing_right;
    floor_index_ = floor_index;
}

void MappyActor::set_pose_override(int sp) {
    pose_override_ = sp;
}

void MappyActor::clear_pose_override() {
    pose_override_ = -1;
}

const TrampolineShaftDef* MappyActor::find_shaft_at_ledge(const MansionLayout& layout,
                                                            double wx,
                                                            int dir) const {
    for (std::size_t i = 0; i < layout.shafts.size(); ++i) {
        const TrampolineShaftDef& s = layout.shafts[i];
        if (s.opens_right_from_floor && dir < 0 && wx - 1e-6 <= s.floor_ledge_wx) {
            return &s;
        }
        if (!s.opens_right_from_floor && dir > 0 && wx + 1e-6 >= s.floor_ledge_wx) {
            return &s;
        }
    }
    return nullptr;
}

int MappyActor::find_floor_for_exit(const MansionLayout& layout,
                                    const TrampolineShaftDef& shaft,
                                    int dir,
                                    double uy) const {
    if ((shaft.opens_right_from_floor && dir <= 0)
        || (!shaft.opens_right_from_floor && dir >= 0)) {
        return -1;
    }
    for (std::size_t i = 0; i < layout.floors.size(); ++i) {
        const FloorSegment& f = layout.floors[i];
        // Catch window near floor height (237..239 for floor 0, 205..207 for floor 1, etc.)
        if (std::abs(uy - (f.uy - 3.0)) <= 2.5) {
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

void MappyActor::update(double dt_frames,
                        const PlayerInput& input,
                        const MansionLayout& layout,
                        const std::vector<Door>& doors,
                        std::vector<Trampoline>& trampolines,
                        std::vector<std::string>& sfx_out) {
    if (state_ == State::Hidden || dt_frames <= 0.0) {
        return;
    }
    if (layout.arcade_physics) {
        update_arcade(dt_frames, input, layout, doors, trampolines, sfx_out);
        return;
    }

    switch (state_) {
        case State::Hidden:
            break;

        case State::OnFloor: {
            if (input.move_x != 0) {
                facing_right_ = (input.move_x > 0);
                moving_visual_ = true;
                walk_frames_ += dt_frames;
                const double next_wx = wx_ + input.move_x * dt_frames;

                const TrampolineShaftDef* shaft = find_shaft_at_ledge(layout, next_wx, input.move_x);
                if (shaft != nullptr) {
                    shaft_idx_ = static_cast<std::size_t>(shaft->id);
                    hop_right_ = !shaft->opens_right_from_floor;
                    origin_uy_ = uy_;
                    wx_ = shaft->floor_ledge_wx;
                    state_ = State::HopOffLedge;
                    state_frames_ = 0.0;
                    break;
                }

                if (floor_index_ >= 0 && static_cast<std::size_t>(floor_index_) < layout.floors.size()) {
                    const FloorSegment& fl = layout.floors[static_cast<std::size_t>(floor_index_)];
                    wx_ = std::clamp(next_wx, fl.x_min, fl.x_max);
                } else {
                    wx_ = next_wx;
                }
            } else {
                moving_visual_ = false;
            }
            break;
        }

        case State::HopOffLedge: {
            state_frames_ += dt_frames;
            const double max_idx = static_cast<double>(kHopOffLedgeArc.size() - 1);
            if (state_frames_ + 1e-6 >= max_idx + 1.0) {
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                wx_ = sh.actor_center_wx;
                if (origin_uy_ >= 239.0) {
                    state_ = State::TrampolineDip;
                    dip_from_floor0_ = true;
                    state_frames_ = 0.0;
                    uy_ = kDeepDipY[0];
                } else {
                    state_ = State::ShaftFall;
                    dip_from_floor0_ = false;
                    state_frames_ = 0.0;
                    uy_ = 178.0;
                }
            } else {
                const Vec2 arc = sample_curve(kHopOffLedgeArc, std::min(state_frames_, max_idx));
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                if (!hop_right_) {
                    wx_ = arc.x + 1.0;
                    uy_ = origin_uy_ + (arc.y - 176.0);
                } else {
                    wx_ = sh.floor_ledge_wx + (27.0 - arc.x);
                    uy_ = origin_uy_ + (arc.y - 176.0);
                }
            }
            break;
        }

        case State::ShaftFall: {
            state_frames_ += dt_frames;
            const double next_uy = 178.0 + 2.0 * state_frames_;
            const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
            const double contact_uy = sh.tramp_uy - 20.0;  // 241.0 when trampoline is at 261.0
            if (next_uy + 1e-6 >= contact_uy - 1.0) {
                state_ = State::TrampolineDip;
                dip_from_floor0_ = false;
                state_frames_ = 0.0;
                uy_ = kShallowDipY[0];
                trampolines[shaft_idx_].set_dip(kShallowDipLevel[0]);
            } else {
                uy_ = next_uy;
            }
            break;
        }

        case State::TrampolineDip: {
            state_frames_ += dt_frames;
            const double dip_len = dip_from_floor0_
                                 ? static_cast<double>(kDeepDipY.size())
                                 : static_cast<double>(kShallowDipY.size());
            if (state_frames_ + 1e-6 >= dip_len) {
                state_ = State::TrampolineRise;
                state_frames_ = 0.0;
                rise_stall_frames_ = 0.0;
                rise_exit_ready_ = false;
                rise_bounced_ = false;
                uy_ = dip_from_floor0_ ? 249.0 : 247.0;
                facing_right_ = layout.shafts[shaft_idx_].opens_right_from_floor;
                trampolines[shaft_idx_].set_dip(kTrampolineRiseDip[0]);
                sfx_out.emplace_back("sfx_trampoline");
                break;
            }
            if (dip_from_floor0_) {
                uy_ = sample_scalar(kDeepDipY, state_frames_);
                trampolines[shaft_idx_].set_dip(sample_scalar(kDeepDipLevel, state_frames_));
            } else {
                uy_ = sample_scalar(kShallowDipY, state_frames_);
                trampolines[shaft_idx_].set_dip(sample_scalar(kShallowDipLevel, state_frames_));
            }
            break;
        }

        case State::TrampolineRise: {
            state_frames_ += dt_frames;

            // Update trampoline rebound parabola for the first 5 frames, then increment bounce color.
            if (state_frames_ + 1e-6 < 5.0) {
                trampolines[shaft_idx_].set_dip(sample_scalar(kTrampolineRiseDip, state_frames_));
            } else {
                trampolines[shaft_idx_].set_dip(0.0);
                if (!rise_bounced_) {
                    rise_bounced_ = true;
                    trampolines[shaft_idx_].increment_bounce();
                }
            }

            const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
            const int exit_dir = sh.opens_right_from_floor ? 1 : -1;
            const bool wants_exit = (input.move_x == exit_dir);

            // Handle vertical motion + optional 1-frame upper-floor aim stall before side jump:
            const double base_uy = dip_from_floor0_ ? 249.0 : 247.0;
            if (!rise_exit_ready_) {
                const double candidate_uy = base_uy - 2.0 * state_frames_;
                const int fl = wants_exit ? find_floor_for_exit(layout, sh, input.move_x, candidate_uy) : -1;
                if (fl >= 0 && fl == 0) {
                    // Floor 0 bounce exit occurs at candidate_uy <= 235 (after 6 frames of rise).
                    if (candidate_uy - 1e-6 <= layout.floors[0].uy - 5.0) {
                        target_floor_idx_ = 0;
                        bounce_base_uy_ = layout.floors[0].uy;
                        bounce_base_wx_ = sh.actor_center_wx;
                        state_ = State::BounceToFloor;
                        state_frames_ = 0.0;
                        landing_reset_done_ = false;
                        wx_ = sh.opens_right_from_floor ? (kBounceToFloorArc[0].x + 1.0)
                                                        : (bounce_base_wx_ - (kBounceToFloorArc[0].x - 13.0));
                        uy_ = bounce_base_uy_ + (kBounceToFloorArc[0].y - 240.0);
                        break;
                    }
                } else if (fl >= 1) {
                    const double fl_uy = layout.floors[static_cast<std::size_t>(fl)].uy;
                    if (candidate_uy - 1e-6 <= fl_uy - 1.0) {
                        // First exit frame stalls vertically at fl_uy - 1 (207), next frame steps to 205, then launches.
                        uy_ = fl_uy - 1.0;
                        rise_stall_frames_ = dt_frames;
                        rise_exit_ready_ = true;
                        target_floor_idx_ = fl;
                        break;
                    }
                }
                uy_ = candidate_uy;
            } else {
                rise_stall_frames_ += dt_frames;
                const double fl_uy = layout.floors[static_cast<std::size_t>(target_floor_idx_)].uy;
                if (rise_stall_frames_ + 1e-6 < 2.5) {
                    uy_ = fl_uy - 3.0;
                } else {
                    bounce_base_uy_ = fl_uy;
                    bounce_base_wx_ = sh.opens_right_from_floor ? sh.actor_center_wx : (sh.actor_center_wx - 1.0);
                    state_ = State::BounceToFloor;
                    state_frames_ = 0.0;
                    landing_reset_done_ = false;
                    wx_ = sh.opens_right_from_floor ? (kBounceToFloorArc[0].x + 1.0)
                                                    : (bounce_base_wx_ - (kBounceToFloorArc[0].x - 13.0));
                    uy_ = bounce_base_uy_ + (kBounceToFloorArc[0].y - 240.0);
                }
            }
            break;
        }

        case State::CeilingBounce:
        case State::WallRebound:
            break;

        case State::BounceToFloor: {
            state_frames_ += dt_frames;
            const double max_idx = static_cast<double>(kBounceToFloorArc.size() - 1);
            if (!landing_reset_done_ && state_frames_ + 1e-6 >= max_idx) {
                landing_reset_done_ = true;
                trampolines[shaft_idx_].reset_bounce();
            }
            if (state_frames_ + 1e-6 >= max_idx + 1.0) {
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                const FloorSegment& fl = layout.floors[static_cast<std::size_t>(target_floor_idx_)];
                state_ = State::OnFloor;
                floor_index_ = target_floor_idx_;
                uy_ = fl.uy;
                wx_ = sh.opens_right_from_floor ? (sh.floor_ledge_wx + 3.0)
                                                : (sh.floor_ledge_wx - 3.0);
                facing_right_ = sh.opens_right_from_floor;
                moving_visual_ = false;
                walk_frames_ = 0.0;
                state_frames_ = 0.0;
            } else {
                const Vec2 arc = sample_curve(kBounceToFloorArc, std::min(state_frames_, max_idx));
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                if (sh.opens_right_from_floor) {
                    wx_ = arc.x + 1.0;
                    uy_ = bounce_base_uy_ + (arc.y - 240.0);
                } else {
                    wx_ = bounce_base_wx_ - (arc.x - 13.0);
                    uy_ = bounce_base_uy_ + (arc.y - 240.0);
                }
            }
            break;
        }
    }
}

void MappyActor::update_arcade(double dt_frames,
                               const PlayerInput& input,
                               const MansionLayout& layout,
                               const std::vector<Door>& doors,
                               std::vector<Trampoline>& trampolines,
                               std::vector<std::string>& sfx_out) {
    // Advance deferred trampoline fatigue color counter (~10 frames after initial dip trigger, $C68C).
    if (tramp_bounce_timer_ >= 0.0) {
        tramp_bounce_timer_ -= dt_frames;
        if (tramp_bounce_timer_ <= 1e-6) {
            tramp_bounce_timer_ = -1.0;
            trampolines[shaft_idx_].increment_bounce();
        }
    }

    auto find_exit_floor_segment = [&](const TrampolineShaftDef& sh, int dir, double target_uy) -> int {
        for (std::size_t i = 0; i < layout.floors.size(); ++i) {
            const FloorSegment& f = layout.floors[i];
            if (std::abs(f.uy - target_uy) > 2.0) {
                continue;
            }
            if (dir < 0 && sh.has_left_floors && std::abs(f.x_max - sh.left_ledge_wx) <= 2.0) {
                return static_cast<int>(i);
            }
            if (dir > 0 && sh.has_right_floors && std::abs(f.x_min - sh.right_ledge_wx) <= 2.0) {
                return static_cast<int>(i);
            }
        }
        return -1;
    };

    switch (state_) {
        case State::Hidden:
            return;

        case State::OnFloor: {
            if (input.move_x == 0) {
                moving_visual_ = false;
                sprite_sp_ = 1;
                return;
            }
            facing_right_ = (input.move_x > 0);
            moving_visual_ = true;
            walk_frames_ += dt_frames;
            sprite_sp_ = (static_cast<int>(std::floor(walk_frames_ + 1e-6)) / 4) & 1;

            double next_wx = wx_ + input.move_x * dt_frames;

            // Closed-door horizontal blocking on current floor ($E585/$E6EB).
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

            // Shaft ledge trigger when stepping off either side of the current floor column.
            const int fl_idx = find_floor_segment_at(layout, wx_, uy_);
            for (const TrampolineShaftDef& s : layout.shafts) {
                if (input.move_x < 0 && s.has_right_floors
                    && wx_ >= s.right_ledge_wx - 1e-6 && next_wx < s.right_ledge_wx - 1e-6) {
                    shaft_idx_ = static_cast<std::size_t>(s.id);
                    arc_origin_wx_ = s.right_ledge_wx;
                    arc_origin_uy_ = uy_;
                    arc_dir_ = -1;
                    facing_right_ = false;
                    state_ = State::HopOffLedge;
                    state_frames_ = 0.0;
                    sprite_sp_ = 7;
                    wx_ = arc_origin_wx_ - kArcadeHopArc[0].x;
                    uy_ = arc_origin_uy_ + kArcadeHopArc[0].y;
                    return;
                }
                if (input.move_x > 0 && s.has_left_floors
                    && wx_ <= s.left_ledge_wx + 1e-6 && next_wx > s.left_ledge_wx + 1e-6) {
                    shaft_idx_ = static_cast<std::size_t>(s.id);
                    arc_origin_wx_ = s.left_ledge_wx;
                    arc_origin_uy_ = uy_;
                    arc_dir_ = 1;
                    facing_right_ = true;
                    state_ = State::HopOffLedge;
                    state_frames_ = 0.0;
                    sprite_sp_ = 7;
                    wx_ = arc_origin_wx_ + kArcadeHopArc[0].x;
                    uy_ = arc_origin_uy_ + kArcadeHopArc[0].y;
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
            return;
        }

        case State::HopOffLedge: {
            state_frames_ += dt_frames;
            if (state_frames_ + 1e-6 >= static_cast<double>(kArcadeHopArc.size())) {
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                state_ = State::ShaftFall;
                state_frames_ = 0.0;
                wx_ = sh.actor_center_wx;
                uy_ = static_cast<double>((static_cast<int>(std::lround(uy_)) & ~1) + 2);
                fall_start_uy_ = uy_;
                facing_right_ = false;
                sprite_sp_ = 4;
                return;
            }
            const Vec2 off = sample_curve(kArcadeHopArc, state_frames_);
            wx_ = arc_origin_wx_ + arc_dir_ * off.x;
            uy_ = arc_origin_uy_ + off.y;
            sprite_sp_ = 7;
            return;
        }

        case State::ShaftFall: {
            state_frames_ += dt_frames;
            const double next_uy = fall_start_uy_ + 2.0 * state_frames_;
            const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
            const double contact_uy = sh.tramp_uy - 21.0;  // 240.0 when trampoline is at 261.0
            if (next_uy + 1e-6 >= contact_uy) {
                // Next step reaches/passes trampoline level: enter TrampolineDip ($E924).
                // Note: Floor 0 hop fell 242 -> 244 (`ram_y = 228 | 1 = 229 -> uy = 245`),
                // upper-floor falls hit 240 (`ram_y = 224 | 1 = 225 -> uy = 241`).
                dip_from_floor0_ = (fall_start_uy_ >= 241.0);
                state_ = State::TrampolineDip;
                state_frames_ = 0.0;
                dip_sfx_done_ = false;
                sprite_sp_ = 4;
                facing_right_ = false;
                uy_ = dip_from_floor0_ ? 245.0 : 241.0;
                trampolines[shaft_idx_].set_dip(0.0);
                return;
            }
            uy_ = next_uy;
            facing_right_ = false;
            const int k = static_cast<int>(std::floor(state_frames_ + 1e-6));
            sprite_sp_ = (((k + 1) / 4) & 1) ? 5 : 4;
            return;
        }

        case State::TrampolineDip: {
            const double prev_frames = state_frames_;
            state_frames_ += dt_frames;
            if (prev_frames < 2.0 - 1e-6 && state_frames_ + 1e-6 >= 2.0) {
                // Step 2 of Mappy's 4-step dip ($E9B8): start shared trampoline dip wave for trailing cats.
                trampolines[shaft_idx_].trigger_cat_dip();
            }
            // Dip runs 4 frames (k=0..3: y = 245,247,249,251 or 241,243,245,247; dip = 0,1/3,2/3,1).
            if (state_frames_ + 1e-6 >= 4.0) {
                state_ = State::TrampolineRise;
                state_frames_ = 0.0;
                rise_start_uy_ = dip_from_floor0_ ? 251.0 : 247.0;
                uy_ = rise_start_uy_;
                rise_aim_dir_ = 0;
                rise_exit_ready_ = false;
                rise_stall_frames_ = 0.0;
                sprite_sp_ = 4;  // $EA25 yields 1 frame without overwriting $A,X
                trampolines[shaft_idx_].set_dip(kTrampolineRiseDip[0]);
                if (!dip_sfx_done_) {
                    dip_sfx_done_ = true;
                    sfx_out.emplace_back("sfx_trampoline");
                }
                tramp_bounce_timer_ = 5.0;  // $C68C: 10 frames after dip trigger
                return;
            }
            const double start_y = dip_from_floor0_ ? 245.0 : 241.0;
            uy_ = start_y + 2.0 * std::min(state_frames_, 3.0);
            constexpr std::array<double, 4> kDipLevels = {0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0};
            trampolines[shaft_idx_].set_dip(sample_scalar(kDipLevels, state_frames_));
            sprite_sp_ = 4;
            return;
        }

        case State::TrampolineRise: {
            state_frames_ += dt_frames;
            if (state_frames_ + 1e-6 < 5.0) {
                trampolines[shaft_idx_].set_dip(sample_scalar(kTrampolineRiseDip, state_frames_));
            } else {
                trampolines[shaft_idx_].set_dip(0.0);
            }

            const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];

            // Handle post-catch 1-frame hold ($EB44) before launching into BounceToFloor or WallRebound.
            if (rise_exit_ready_) {
                rise_stall_frames_ += dt_frames;
                if (rise_stall_frames_ + 1e-6 >= 1.0) {
                    const int fl_idx = find_exit_floor_segment(sh, rise_aim_dir_, bounce_base_uy_);
                    arc_origin_wx_ = sh.actor_center_wx;
                    arc_dir_ = rise_aim_dir_;
                    facing_right_ = (arc_dir_ > 0);
                    sprite_sp_ = 7;
                    state_frames_ = 0.0;
                    if (fl_idx >= 0) {
                        target_floor_idx_ = fl_idx;
                        arc_origin_uy_ = bounce_base_uy_ - 3.0;
                        landing_reset_done_ = false;
                        state_ = State::BounceToFloor;
                        wx_ = arc_origin_wx_ + arc_dir_ * kArcadeBounceArc[0].x;
                        uy_ = arc_origin_uy_ + kArcadeBounceArc[0].y;
                    } else {
                        // Outer wall rebound ($D139) pushes Mappy back toward shaft center.
                        arc_origin_uy_ = bounce_base_uy_ - 3.0;
                        arc_dir_ = -arc_dir_;
                        state_ = State::WallRebound;
                        wx_ = arc_origin_wx_ + arc_dir_ * kWallReboundArc[0].x;
                        uy_ = arc_origin_uy_ + kWallReboundArc[0].y;
                    }
                    return;
                }
                return;
            }

            if (rise_aim_dir_ == 0) {
                // Neutral rise ($EA2F-$EA9F): ceiling at uy <= 76.0 ($EA46).
                if (uy_ <= 76.0 + 1e-6) {
                    state_ = State::CeilingBounce;
                    state_frames_ = 0.0;
                    ceiling_base_uy_ = uy_;
                    uy_ = ceiling_base_uy_ + kCeilingBounceDy[0];
                    return;
                }
                if (input.move_x != 0) {
                    // Latch exit direction ($EAA2-$EAF0) and fall through into aim rise.
                    rise_aim_dir_ = (input.move_x > 0) ? 1 : -1;
                    facing_right_ = (rise_aim_dir_ > 0);
                    sprite_sp_ = 7;
                } else {
                    facing_right_ = false;
                    uy_ -= 2.0 * dt_frames;
                    const int k = static_cast<int>(std::floor(state_frames_ + 1e-6));
                    sprite_sp_ = ((k / 4) & 1) ? 5 : 4;
                    return;
                }
            }

            // Latched exit-aim rise ($EAF3-$EB44): stays latched even if input.move_x becomes 0.
            facing_right_ = (rise_aim_dir_ > 0);
            sprite_sp_ = 7;

            if (uy_ < 77.0 - 1e-6) {
                // Ceiling while aiming ($EB0A: CMPA #$3D -> JMP $EA57).
                state_ = State::CeilingBounce;
                state_frames_ = 0.0;
                ceiling_base_uy_ = uy_;
                uy_ = ceiling_base_uy_ + kCeilingBounceDy[0];
                return;
            }

            // Check floor catch window ($EB13-$EB3C: uy in [floor_uy - 3, floor_uy - 1]).
            for (int f = 0; f < 6; ++f) {
                const double fl_uy = 240.0 - static_cast<double>(f) * 32.0;
                if (uy_ >= fl_uy - 3.0 - 1e-6 && uy_ <= fl_uy - 1.0 + 1e-6) {
                    uy_ = fl_uy - 3.0;
                    bounce_base_uy_ = fl_uy;
                    rise_exit_ready_ = true;
                    rise_stall_frames_ = 0.0;
                    return;
                }
            }
            uy_ -= 2.0 * dt_frames;
            return;
        }

        case State::CeilingBounce: {
            state_frames_ += dt_frames;
            if (state_frames_ + 1e-6 >= static_cast<double>(kCeilingBounceDy.size())) {
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                state_ = State::ShaftFall;
                state_frames_ = 0.0;
                wx_ = sh.actor_center_wx;
                uy_ = static_cast<double>((static_cast<int>(std::lround(uy_)) & ~1) + 2);
                fall_start_uy_ = uy_;
                facing_right_ = false;
                sprite_sp_ = 4;
                return;
            }
            uy_ = ceiling_base_uy_ + sample_scalar(kCeilingBounceDy, state_frames_);
            return;
        }

        case State::WallRebound: {
            state_frames_ += dt_frames;
            if (state_frames_ + 1e-6 >= static_cast<double>(kWallReboundArc.size())) {
                const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
                state_ = State::ShaftFall;
                state_frames_ = 0.0;
                wx_ = sh.actor_center_wx;
                uy_ = static_cast<double>((static_cast<int>(std::lround(uy_)) & ~1) + 2);
                fall_start_uy_ = uy_;
                facing_right_ = false;
                sprite_sp_ = 4;
                return;
            }
            const Vec2 off = sample_curve(kWallReboundArc, state_frames_);
            wx_ = arc_origin_wx_ + arc_dir_ * off.x;
            uy_ = arc_origin_uy_ + off.y;
            sprite_sp_ = 7;
            return;
        }

        case State::BounceToFloor: {
            state_frames_ += dt_frames;
            const double max_idx = static_cast<double>(kArcadeBounceArc.size() - 1);
            if (!landing_reset_done_ && state_frames_ + 1e-6 >= max_idx) {
                landing_reset_done_ = true;
                trampolines[shaft_idx_].reset_bounce();
            }
            if (state_frames_ + 1e-6 >= static_cast<double>(kArcadeBounceArc.size())) {
                const FloorSegment& fl = layout.floors[static_cast<std::size_t>(target_floor_idx_)];
                state_ = State::OnFloor;
                floor_index_ = target_floor_idx_;
                uy_ = fl.uy;
                wx_ = arc_origin_wx_ + arc_dir_ * 18.0;
                facing_right_ = (arc_dir_ > 0);
                moving_visual_ = false;
                walk_frames_ = 6.0;
                state_frames_ = 0.0;
                sprite_sp_ = 0;
                return;
            }
            const Vec2 off = sample_curve(kArcadeBounceArc, state_frames_);
            wx_ = arc_origin_wx_ + arc_dir_ * off.x;
            uy_ = arc_origin_uy_ + off.y;
            sprite_sp_ = 7;
            return;
        }
    }
}

void MappyActor::emit_draw(FrameDrawList& out, const Camera& cam, bool arcade_physics) const {
    if (state_ == State::Hidden) {
        return;
    }
    const double sx = cam.mappy_screen_x(wx_);
    if (sx + 16.0 <= 0.0 || sx >= kRefW) {
        return;
    }

    int sp = 1;
    if (arcade_physics) {
        if (pose_override_ >= 0) {
            sp = pose_override_;
        } else {
            sp = sprite_sp_;
        }
    } else {
        switch (state_) {
            case State::Hidden:
                return;

            case State::OnFloor:
                if (pose_override_ >= 0) {
                    sp = pose_override_;
                } else if (moving_visual_) {
                    sp = (static_cast<int>(std::floor(walk_frames_ + 1e-6)) / 4) & 1;
                } else {
                    sp = 1;
                }
                break;

            case State::HopOffLedge:
            case State::BounceToFloor:
            case State::WallRebound:
                sp = 7;
                break;

            case State::ShaftFall: {
                const int k = static_cast<int>(std::floor(state_frames_ + 1e-6));
                sp = (k == 0) ? 4 : (((k / 4) & 1) ? 4 : 5);
                break;
            }

            case State::TrampolineDip:
            case State::CeilingBounce:
                sp = 4;
                break;

            case State::TrampolineRise:
                if (dip_from_floor0_) {
                    const int k = static_cast<int>(std::floor(state_frames_ + 1e-6));
                    sp = (rise_exit_ready_ || k >= 22) ? 7 : ((((k + 1) / 4) & 1) ? 4 : 5);
                } else {
                    sp = 7;
                }
                break;
        }
    }

    ImageDrawCmd cmd;
    cmd.image = "sprites/mappy";
    cmd.frame_index = sp;
    cmd.frame_w = 16;
    cmd.rel_x = sx / kRefW;
    cmd.rel_y = Camera::to_rel_y(uy_);
    cmd.flip_h = (sp >= 12) ? false : facing_right_;
    out.sprites.push_back(std::move(cmd));
}

}  // namespace mappy
