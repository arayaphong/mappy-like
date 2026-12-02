#ifndef MAPPY_REIMPL_WORLD_MAPPY_ACTOR_HPP
#define MAPPY_REIMPL_WORLD_MAPPY_ACTOR_HPP

#include "core/draw_commands.hpp"
#include "core/input.hpp"
#include "world/camera.hpp"
#include "world/door.hpp"
#include "world/mansion_layout.hpp"
#include "world/trampoline.hpp"

#include <string>
#include <vector>

namespace mappy {

// Player / hero actor with floor movement, shaft hopping, falling, trampoline bounce, and floor landing.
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
    };

    void reset();
    void spawn(double wx, double uy, bool facing_right, int floor_index);

    void update(double dt_frames,
                const PlayerInput& input,
                const MansionLayout& layout,
                const std::vector<Door>& doors,
                std::vector<Trampoline>& trampolines,
                std::vector<std::string>& sfx_out);

    // Director helpers for attract-mode precision:
    void set_pose_override(int sp);
    void clear_pose_override();
    void set_walk_phase(double phase_frames) { walk_frames_ = phase_frames; }
    void set_moving_visual(bool moving) { moving_visual_ = moving; }
    void nudge_x(double dx) { wx_ += dx; }

    State state() const { return state_; }
    bool is_visible() const { return state_ != State::Hidden; }
    bool is_on_floor() const { return state_ == State::OnFloor; }
    double wx() const { return wx_; }
    double uy() const { return uy_; }
    bool facing_right() const { return facing_right_; }

    void emit_draw(FrameDrawList& out, const Camera& cam, bool arcade_physics = false) const;

private:
    const TrampolineShaftDef* find_shaft_at_ledge(const MansionLayout& layout,
                                                  double wx,
                                                  int dir) const;
    int find_floor_for_exit(const MansionLayout& layout,
                            const TrampolineShaftDef& shaft,
                            int dir,
                            double uy) const;
    int find_floor_segment_at(const MansionLayout& layout, double wx, double uy) const;
    void update_arcade(double dt_frames,
                       const PlayerInput& input,
                       const MansionLayout& layout,
                       const std::vector<Door>& doors,
                       std::vector<Trampoline>& trampolines,
                       std::vector<std::string>& sfx_out);

    State state_ = State::Hidden;
    double wx_ = 0.0;
    double uy_ = 240.0;
    bool facing_right_ = true;
    int floor_index_ = 0;

    // Continuous walk / state timers (measured in 60 Hz arcade frames).
    double walk_frames_ = 0.0;
    double state_frames_ = 0.0;
    bool moving_visual_ = false;
    int pose_override_ = -1;

    // Active shaft / bounce tracking:
    std::size_t shaft_idx_ = 0;
    bool hop_right_ = false;
    double origin_uy_ = 176.0;
    bool dip_from_floor0_ = false;
    int target_floor_idx_ = 0;
    double bounce_base_uy_ = 240.0;
    double bounce_base_wx_ = 13.0;
    double rise_stall_frames_ = 0.0;
    bool rise_exit_ready_ = false;
    bool rise_bounced_ = false;
    bool landing_reset_done_ = false;

    // General multi-shaft arcade state:
    double arc_origin_wx_ = 0.0;
    double arc_origin_uy_ = 0.0;
    int arc_dir_ = 1;
    double fall_start_uy_ = 178.0;
    double rise_start_uy_ = 247.0;
    int rise_aim_dir_ = 0;
    double dip_frames_ = 0.0;
    bool dip_sfx_done_ = false;
    double tramp_bounce_timer_ = -1.0;
    double ceiling_base_uy_ = 64.0;
    int sprite_sp_ = 1;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_MAPPY_ACTOR_HPP
