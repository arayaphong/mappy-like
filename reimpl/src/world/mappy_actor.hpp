#ifndef MAPPY_REIMPL_WORLD_MAPPY_ACTOR_HPP
#define MAPPY_REIMPL_WORLD_MAPPY_ACTOR_HPP

#include "core/draw_commands.hpp"
#include "core/input.hpp"
#include "world/camera.hpp"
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
        BounceToFloor,
    };

    void reset();
    void spawn(double wx, double uy, bool facing_right, int floor_index);

    void update(double dt_frames,
                const PlayerInput& input,
                const MansionLayout& layout,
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

    void emit_draw(FrameDrawList& out, const Camera& cam) const;

private:
    const TrampolineShaftDef* find_shaft_at_ledge(const MansionLayout& layout,
                                                  double wx,
                                                  int dir) const;
    int find_floor_for_exit(const MansionLayout& layout,
                            const TrampolineShaftDef& shaft,
                            int dir,
                            double uy) const;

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
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_MAPPY_ACTOR_HPP
