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
        TrapFall,     // dropped through an open trap floor: landing on the floor below is a miss
        DoorKnockback,  // a moving door swung at him: pushed back, then he stands
    };

    void reset();
    void spawn(double wx, double uy, bool facing_right, int floor_index);
    void test_start_shaft_fall(int shaft, double wx, double uy);
    void test_place_on_floor(double wx, double uy, bool facing_right);
    void set_speeds(double walk_px_per_sec, double shaft_px_per_sec);

    void update(double dt_sec,
                const PlayerInput& input,
                const MansionLayout& layout,
                const std::vector<Door>& doors,
                std::vector<Trampoline>& trampolines,
                std::vector<std::string>& sfx_out);

    // Director helpers for attract-mode precision:
    void set_pose_override(int sp);
    // Standing on the floor, a door he has just asked to move may throw him back at once.
    void knock_after_door_press(const std::vector<Door>& doors);
    void clear_pose_override();
    // Walk animation counter and the pose last written (states.yaml mappy.anim_counter).
    void set_walk_anim(int counter, int pose) {
        walk_counter_ = counter & 0xFF;
        walk_pose_ = pose;
        walk_step_accum_sec_ = 0.0;
    }
    void set_moving_visual(bool moving) { moving_visual_ = moving; }
    void nudge_x(double dx) { wx_ += dx; }
    void set_position(double wx, double uy) {
        wx_ = wx;
        uy_ = uy;
    }
    void set_facing_right(bool right) { facing_right_ = right; }
    void set_entry_ledge_enabled(bool enabled) { entry_ledge_enabled_ = enabled; }
    // What is shown on the way in until his first step there (see entry_shown_).
    void set_entry_shown(double wx, double uy, int pose) {
        entry_shown_ = ShownPose{wx, uy, pose, facing_right_, true};
    }

    State state() const { return state_; }
    const char* state_name() const;
    // A direction was taken in the rise on the last step (the height held on it).
    bool took_rise_aim_now() const { return rise_aim_taken_now_; }
    int rise_aim_dir() const { return rise_aim_dir_; }
    bool is_visible() const { return state_ != State::Hidden; }
    bool is_on_floor() const { return state_ == State::OnFloor; }
    // In a shaft as the cats' obstacle handler sees it: off the floor, but the turn back from
    // leaving rightwards (the last of the game's states) is not counted.
    bool in_shaft_for_cats() const {
        return state_ != State::OnFloor && !(state_ == State::WallRebound && arc_dir_ > 0);
    }
    // Mappy has fallen through a broken trampoline: a miss, like being caught.
    bool fell_through() const { return fell_through_; }
    // Mappy landed on a trampoline this update (fall or hop onto it): 10 points while playing.
    bool landed_on_trampoline() const { return landed_on_trampoline_; }
    // The way Mappy walked along a floor this update (-1, +1), 0 if he did not walk.
    int walk_dir() const { return walk_dir_; }
    // Drop through an open trap floor; he lands on land_uy (a miss).
    void begin_trap_fall(double land_uy);
    double wx() const { return wx_; }
    double uy() const { return uy_; }
    // Height after one more step of a plain shaft fall or rise, or of a dip on a trampoline
    // (otherwise the height now).
    double shaft_lead_uy(double dt_sec, const MansionLayout& layout,
                         const std::vector<Trampoline>& trampolines) const;
    bool facing_right() const { return facing_right_; }
    // The way a door is throwing him (-1 left, 1 right), 0 when it is not.
    int thrown_dir() const { return state_ == State::DoorKnockback ? knock_dir_ : 0; }
    // Where his next knockback step puts him (the cats move a step ahead of him).
    double thrown_lead_wx() const;
    std::size_t shaft_idx() const { return shaft_idx_; }

    void emit_draw(FrameDrawList& out, const Camera& cam) const;

private:
    // The deep dip's last frame (state 7 already): still drawn as the dip.
    bool in_deep_dip_end() const {
        return state_ == State::TrampolineRise && dip_from_floor0_ && state_sec_ < 1e-9;
    }
    void begin_rise(const MansionLayout& layout);
    int find_exit_floor_segment(const MansionLayout& layout,
                                const TrampolineShaftDef& sh,
                                int dir,
                                double target_uy) const;
    static bool lands_on_broken(const Trampoline& trampoline);
    double fall_through_uy(int step) const;
    int fall_through_pose_steps() const;
    int find_floor_segment_at(const MansionLayout& layout, double wx, double uy) const;
    void walk_anim_step();

    State state_ = State::Hidden;
    double wx_ = 0.0;
    double uy_ = 240.0;
    bool facing_right_ = true;
    int floor_index_ = 0;

    // Walk animation (states.yaml mappy.anim_counter, draw rule mappy.walk_pose):
    // one count per sim step walked, the pose follows the counter.
    int walk_counter_ = 0;
    int walk_pose_ = 0;
    // He turned on the floor and is still drawn facing the old way.
    bool turn_shows_late_ = false;
    double walk_step_accum_sec_ = 0.0;
    // State animation clock:
    double state_sec_ = 0.0;
    bool moving_visual_ = false;
    int pose_override_ = -1;

    // Active shaft / bounce tracking:
    std::size_t shaft_idx_ = 0;
    double arc_origin_wx_ = 0.0;
    double arc_origin_uy_ = 176.0;
    int arc_dir_ = 1;
    double fall_start_uy_ = 178.0;
    double fall_out_uy_ = 256.0;     // falling through a torn trampoline ends (a miss) here
    double dip_shift_uy_ = 0.0;      // the current shaft's bottom floor minus the ground floor
    int fall_contact_step_ = 0;
    bool dip_from_floor0_ = false;
    // The falling-pose count shown last before a shaft fall met the trampoline: it holds through the dip.
    int fall_pose_count_ = 0;
    // Where the falling-pose count starts in a shaft fall, and where a ceiling bounce holds it.
    int fall_pose_base_ = 0;
    // Falling from a wall rebound: the counter and the flip it leaves (see counter_pose).
    bool rebound_fall_ = false;
    // Hopping off a ledge the knock-back threw him over: he keeps the standing look.
    bool knock_hop_ = false;
    double knock_origin_wx_ = 0.0;
    int knock_dir_ = 0;
    // A walking contact with the shown opening leaf is latched for one step before the knock.
    int opening_knock_dir_ = 0;
    // Held this step by a shut door's hinge column: the column and the step he did not take.
    int door_held_col_ = -1;
    double door_held_next_wx_ = 0.0;
    bool rebound_flip_ = false;
    int ceiling_pose_count_ = 0;
    // A ceiling exit has two held/catch-up draws before the regular falling sequence.
    bool fall_from_ceiling_ = false;
    int target_floor_idx_ = 0;
    double bounce_base_uy_ = 240.0;
    int rise_aim_dir_ = 0;
    bool rise_aim_taken_now_ = false;
    double rise_stall_sec_ = 0.0;
    bool rise_exit_ready_ = false;
    bool rise_bounced_ = false;
    bool landing_reset_done_ = false;
    bool fell_through_ = false;
    bool landed_on_trampoline_ = false;
    bool land_points_next_step_ = false;
    bool dip_landing_pending_ = false;  // off his own floor the landing comes the step after the hop
    TrampolineDipPath dip_path_;
    double rise_base_uy_ = 249.0;
    bool rise_facing_right_ = false;
    int walk_dir_ = 0;
    double trap_land_uy_ = 240.0;
    int pre_walk_counter_ = 0;
    bool pre_walk_flip_ = true;
    int trap_anim_start_ = 0xFF;
    bool trap_initial_flip_ = false;
    bool entry_ledge_enabled_ = false;
    bool entry_jump_ = false;  // in the jump into the mansion: its own sprites until he lands
    // On the way in he is shown as he was one frame before.
    struct ShownPose {
        double wx = 0.0;
        double uy = 0.0;
        int sp = 0;
        bool flip = false;
        bool valid = false;
    };
    ShownPose entry_shown_;
    std::vector<Trampoline> entry_trampolines_;
    int pose_index() const;
    int rise_step() const;
    int door_knock_dir(const std::vector<Door>& doors, bool standing);
    void begin_door_knock();
    int rise_pose_count() const;
    double rise_latch_sec_ = 0.0;
    double ceiling_base_uy_ = 64.0;
    double walk_speed_px_per_sec_ = 0.0;
    double shaft_speed_px_per_sec_ = 0.0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_MAPPY_ACTOR_HPP
