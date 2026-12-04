#ifndef MAPPY_REIMPL_WORLD_MAPPY_ACTOR_HPP
#define MAPPY_REIMPL_WORLD_MAPPY_ACTOR_HPP

#include "core/draw_commands.hpp"
#include "core/input.hpp"
#include "world/camera.hpp"
#include "world/door.hpp"
#include "world/mansion_layout.hpp"
#include "world/trampoline.hpp"

#include <cstddef>
#include <string>
#include <vector>

namespace mappy {

// Player / hero actor with floor movement, door blocking, multi-shaft hopping,
// trampoline dipping/bouncing, wall/ceiling rebounds, and floor landing.
class MappyActor {
public:
    enum class State {
        Hidden,
        OnFloor,
        HopOffLedge,
        ShaftFall,
        TrampolineDip,
        TrampolineRise,
        CeilingBounce,
        WallRebound,
        BounceToFloor,
        FallThrough,  // landed on a red trampoline: it breaks and Mappy drops out
    };

    void reset();
    void spawn(double wx, double uy, bool facing_right, int floor_index);
    void set_speeds(double walk_px_per_sec, double shaft_px_per_sec);

    void update(double dt_sec,
                const PlayerInput& input,
                const MansionLayout& layout,
                const std::vector<Door>& doors,
                std::vector<Trampoline>& trampolines,
                std::vector<std::string>& sfx_out);

    // Director helpers for attract-mode precision:
    void set_pose_override(int sp);
    void clear_pose_override();
    void set_walk_phase_sec(double phase_sec) { walk_sec_ = phase_sec; }
    void set_moving_visual(bool moving) { moving_visual_ = moving; }
    void nudge_x(double dx) { wx_ += dx; }
    void set_position(double wx, double uy) {
        wx_ = wx;
        uy_ = uy;
    }
    void set_facing_right(bool right) { facing_right_ = right; }
    void set_entry_ledge_enabled(bool enabled) { entry_ledge_enabled_ = enabled; }

    State state() const { return state_; }
    const char* state_name() const;
    bool is_visible() const { return state_ != State::Hidden; }
    bool is_on_floor() const { return state_ == State::OnFloor; }
    // Mappy has fallen through a broken trampoline: a miss, like being caught.
    bool fell_through() const { return fell_through_; }
    double wx() const { return wx_; }
    double uy() const { return uy_; }
    bool facing_right() const { return facing_right_; }
    std::size_t shaft_idx() const { return shaft_idx_; }

    void emit_draw(FrameDrawList& out, const Camera& cam) const;

private:
    int find_exit_floor_segment(const MansionLayout& layout,
                                const TrampolineShaftDef& sh,
                                int dir,
                                double target_uy) const;
    static bool lands_on_broken(Trampoline& trampoline);
    int find_floor_segment_at(const MansionLayout& layout, double wx, double uy) const;

    State state_ = State::Hidden;
    double wx_ = 0.0;
    double uy_ = 240.0;
    bool facing_right_ = true;
    int floor_index_ = 0;

    // Continuous walk & state animation clocks:
    double walk_sec_ = 0.0;
    double state_sec_ = 0.0;
    bool moving_visual_ = false;
    int pose_override_ = -1;

    // Active shaft / bounce tracking:
    std::size_t shaft_idx_ = 0;
    double arc_origin_wx_ = 0.0;
    double arc_origin_uy_ = 176.0;
    int arc_dir_ = 1;
    double fall_start_uy_ = 178.0;
    bool dip_from_floor0_ = false;
    int target_floor_idx_ = 0;
    double bounce_base_uy_ = 240.0;
    int rise_aim_dir_ = 0;
    double rise_stall_sec_ = 0.0;
    bool rise_exit_ready_ = false;
    bool rise_bounced_ = false;
    bool landing_reset_done_ = false;
    bool fell_through_ = false;
    bool entry_ledge_enabled_ = false;
    double ceiling_base_uy_ = 64.0;
    double walk_speed_px_per_sec_ = 0.0;
    double shaft_speed_px_per_sec_ = 0.0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_MAPPY_ACTOR_HPP
