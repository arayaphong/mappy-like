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

void MappyActor::update(double dt_frames,
                        const PlayerInput& input,
                        const MansionLayout& layout,
                        std::vector<Trampoline>& trampolines,
                        std::vector<std::string>& sfx_out) {
    if (state_ == State::Hidden || dt_frames <= 0.0) {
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

void MappyActor::emit_draw(FrameDrawList& out, const Camera& cam) const {
    if (state_ == State::Hidden) {
        return;
    }
    const double sx = cam.world_to_screen_x(wx_);
    if (sx + 16.0 <= 0.0 || sx >= kRefW) {
        return;
    }

    int sp = 1;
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
            sp = 7;
            break;

        case State::ShaftFall: {
            const int k = static_cast<int>(std::floor(state_frames_ + 1e-6));
            sp = (k == 0) ? 4 : (((k / 4) & 1) ? 4 : 5);
            break;
        }

        case State::TrampolineDip:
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

    ImageDrawCmd cmd;
    cmd.image = "sprites/mappy";
    cmd.frame_index = sp;
    cmd.frame_w = 16;
    cmd.rel_x = sx / kRefW;
    cmd.rel_y = Camera::to_rel_y(uy_);
    cmd.flip_h = facing_right_;
    out.sprites.push_back(std::move(cmd));
}

}  // namespace mappy
