#ifndef MAPPY_REIMPL_WORLD_GOSENZO_ACTOR_HPP
#define MAPPY_REIMPL_WORLD_GOSENZO_ACTOR_HPP

#include "core/draw_commands.hpp"
#include "world/camera.hpp"
#include "world/door.hpp"
#include "world/mansion_layout.hpp"
#include "world/trampoline.hpp"

#include <cstddef>
#include <vector>

namespace mappy {

// Hurry-Up phase 2 invincible pursuer coin ("Gosenzo"):
// drops from the attic chimney, chases Mappy horizontally and vertically, catches
// Mappy both on floors and mid-air, opens closed doors without triggering beams,
// ignores microwave waves, and never fatigues trampolines.
class GosenzoActor {
public:
    enum class State {
        Inactive,
        Walk,
        HopOffLedge,
        ShaftFall,
        TrampolineDip,
        TrampolineRise,
        CeilingBounce,
        BounceToFloor,
        Stand,
        TrapFall,  // dropped through an open trap floor
    };

    void reset();
    void spawn(double wx, double uy, double walk_speed_px_per_sec, double shaft_speed_px_per_sec);

    void update(double dt_sec,
                const MansionLayout& layout,
                std::vector<Door>& doors,
                std::vector<Trampoline>& trampolines,
                double mappy_wx,
                double mappy_uy,
                bool mappy_in_air,
                bool& mappy_caught_out);

    // Walking onto an open trap floor: it drops to land_uy, then stands 60 steps.
    void begin_trap_fall(double land_uy);
    void test_place_walking(double wx, double uy, int dir);
    bool is_walking() const { return state_ == State::Walk; }
    int move_dir() const { return move_dir_; }

    bool is_active() const { return state_ != State::Inactive; }
    State state() const { return state_; }
    const char* state_name() const;
    double wx() const { return wx_; }
    double uy() const { return uy_; }

    void emit_draw(FrameDrawList& out, const Camera& cam) const;

private:
    void step_dip(std::vector<Trampoline>& trampolines);
    const FloorSegment* find_floor_at(const MansionLayout& layout, double wx, double uy) const;
    void count_wait_step();
    void advance_fall_anim();
    void advance_walk_anim();
    void step_walk(double dt_sec,
                   const MansionLayout& layout,
                   std::vector<Door>& doors,
                   double mappy_wx,
                   double mappy_uy);
    void enter_chimney_drop();

    State state_ = State::Inactive;
    double wx_ = 220.0;
    double uy_ = 16.0;
    double walk_speed_px_per_sec_ = 0.0;
    double shaft_speed_px_per_sec_ = 0.0;
    int move_dir_ = -1;
    bool facing_right_ = false;
    bool chimney_drop_ = false;
    double state_sec_ = 0.0;
    double anim_sec_ = 0.0;

    std::size_t shaft_idx_ = 2;
    double arc_origin_wx_ = 0.0;
    double arc_origin_uy_ = 80.0;
    int arc_dir_ = 1;
    double target_floor_uy_ = 80.0;
    double dip_start_uy_ = 240.0;
    TrampolineDipPath dip_path_;
    double dip_duration_sec_ = 0.0;
    double ceil_base_uy_ = 76.0;

    // One counter for the stand after the chimney and after a door: it also
    // runs down every step of a fall, and he walks when it reaches zero.
    int wait_steps_ = 0;
    int anim_pose_ = 4;
    bool anim_flip_ = false;
    int rise_aim_dir_ = 0;
    bool skip_wait_step_ = false;
    double trap_land_uy_ = 240.0;
    // After a ceiling bounce he leaves the shaft only at its top floor.
    bool ceiling_exit_ = false;
    double ceiling_exit_uy_ = 80.0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_GOSENZO_ACTOR_HPP
