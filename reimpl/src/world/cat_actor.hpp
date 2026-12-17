#ifndef MAPPY_REIMPL_WORLD_CAT_ACTOR_HPP
#define MAPPY_REIMPL_WORLD_CAT_ACTOR_HPP

#include "core/draw_commands.hpp"
#include "world/camera.hpp"
#include "world/door.hpp"
#include "world/item_system.hpp"
#include "world/mansion_layout.hpp"
#include "world/trampoline.hpp"

#include <cstddef>
#include <cstdint>
#include <random>
#include <vector>

namespace mappy {

class DemoCatScript;

// Police-chasing cat enemy (Meowky or Boss Goro).
// Supports deterministic scripted playback (HowtoScene) and live domain AI/physics.
class CatActor {
public:
    enum class Kind { Meowky, Goro };
    enum class ControlMode { Scripted, LiveAi };
    enum class AiRole { Chaser, Roamer, Patrol };
    enum class State {
        Inactive,
        Idle,
        Walk,
        HopOffLedge,
        ShaftFall,
        TrampolineDip,
        TrampolineRise,
        AimedRise,
        CeilingBounce,
        WallRebound,
        BounceToFloor,
        DoorKnockback,
        Stunned,
        Blinking,
        SweptByWave,
        ChimneyWait,
        BellStunned,
        TrapFall,     // dropped through an open trap floor
        TrapStunned,  // a Meowky that landed under a trap floor
    };

    struct LiveUpdateContext {
        const MansionLayout& layout;
        std::vector<Door>& doors;
        std::vector<Trampoline>& trampolines;
        const std::vector<ItemSystem::Instance>& items;
        std::mt19937& rng;
        double mappy_wx = 0.0;
        double mappy_uy = 240.0;
        bool mappy_in_air = false;
        // Mappy's height a step on while he rides a shaft: the cats move a step ahead of him.
        double mappy_shaft_lead_uy = 240.0;
        bool& mappy_caught_out;
        // Cats knocked this step by a door Mappy pushed (50 points each).
        int& door_knock_bonus_out;
        // Mappy took an item while Goro hid behind it (1000 points each).
        int& goro_surprise_bonus_out;
        // The way Mappy is being thrown by a door (-1 left, 1 right), 0 when he is not.
        int mappy_thrown_dir = 0;
        // Mappy's x after his next knockback step while he is thrown.
        double mappy_thrown_lead_wx = 0.0;
        // Where the catch meets Mappy walking on the floor: his x after his next step, taken to
        // repeat his last one. The game's cat checks after Mappy's move of the same frame, and
        // he runs a step behind the cats here, so a walk into a cat is met a step sooner. (In
        // the demo, whose Mappy is not behind and has no catch grace, his own x.)
        double mappy_catch_wx = 0.0;
        // Set by the cat that catches Mappy: its x (as Mappy's, whole pixels) and height then,
        // so the catch can be checked again when Mappy's own step of that moment is known.
        // Mappy took a direction in his rise on this step (he holds his height on it). The
        // game's cats saw that hold the step before, as it happened.
        bool mappy_took_rise_aim = false;
        mutable bool caught_by_cat = false;
        mutable double caught_cat_wx = 0.0;
        mutable double caught_cat_uy = 0.0;
        DemoCatScript* demo_cat_script = nullptr;
    };

    void reset();
    void spawn(Kind kind, double wx, double uy, bool facing_right);
    void spawn_live(Kind kind,
                    AiRole role,
                    double wx,
                    double uy,
                    int initial_hdir,
                    int initial_vdir = 1);
    // The Meowky's place in the cat table: the first slot chases Mappy, the others pick a side at random.
    void set_ai_slot(int slot) { ai_slot_ = slot; }
    void configure_tuning(double walk_px_per_sec, double shaft_px_per_sec, double stun_hide_sec);
    void boost_walk_speed(double add_px_per_sec);

    void update_scripted(double dt_sec);
    void update_live(double dt_sec, LiveUpdateContext& ctx);
    // After the last life: no brain, a walking Meowky keeps its way along its floor at the
    // game-over speed, a stunned one comes round first; Goro and the rest stand still.
    void update_game_over(double dt_sec, LiveUpdateContext& ctx);

    // walked_in: the cat met the moving door on its own walk, and is thrown from the next step.
    void hit_by_door(int dir, bool walked_in = false);
    // Mappy shuts a door on the frame a cat walks into it: the cat, a step ahead of him, has
    // walked on since. Knocked from where it stood a step before, as the game does.
    // 0: not knocked; 1: knocked, scoring now; 2: knocked on this step, scoring with the next.
    int knock_by_shut_press(const Door& d);
    void sweep_by_microwave(int dir);
    // Waits above the chimney for 4 beats (the next cat one more). Carried there by the wave the
    // cat clears the chimney clock; a HURRY reinforcement leaves it running.
    void enter_chimney_wait(int slot_index, bool clears_clock = true);
    // A falling bell touched it: it freezes for the score sign and the stun, then drops down
    // the shaft. False when it cannot be hit (not live, not in play, already stunned by a bell).
    bool hit_by_bell();
    // Walking onto an open trap floor: it drops to the floor at land_uy. A Meowky is then
    // stunned (take_trap_landing() turns true once), Goro walks on at once.
    void begin_trap_fall(double land_uy);
    bool take_trap_landing() {
        const bool landed = trap_landed_;
        trap_landed_ = false;
        return landed;
    }
    bool is_walking() const { return state_ == State::Walk && move_dir_ != 0; }
    void nudge_x(double dx);
    // Test hook: walking at (wx, uy) the way dir.
    void test_place_walking(double wx, double uy, int dir);
    void test_start_shaft_fall(int shaft, double wx, double uy);

    bool is_active() const { return state_ != State::Inactive; }
    bool is_live_ai() const { return control_mode_ == ControlMode::LiveAi; }
    // Walking or standing on a floor: a door can knock it over.
    bool is_knockable() const { return state_ == State::Idle || state_ == State::Walk; }
    bool is_swept() const { return state_ == State::SweptByWave || state_ == State::ChimneyWait; }
    bool is_wave_carried() const { return state_ == State::SweptByWave; }
    bool is_chimney_waiting() const { return state_ == State::ChimneyWait; }
    bool is_bell_stunned() const { return state_ == State::BellStunned; }
    bool draws_behind_items() const {
        return (shown_.valid && control_mode_ == ControlMode::LiveAi) ? shown_.behind_items : behind_items_;
    }
    bool is_goro() const { return kind_ == Kind::Goro; }
    int anim_count() const { return anim_count_; }
    const char* kind_name() const { return (kind_ == Kind::Goro) ? "goro" : "meowky"; }
    State state() const { return state_; }
    const char* state_name() const;
    double wx() const { return wx_; }
    double uy() const { return uy_; }
    int move_dir() const { return move_dir_; }
    bool facing_right() const { return facing_right_; }
    bool is_hiding() const {
        return ai_goal_ == AiGoal::HidingBehindItem || ai_goal_ == AiGoal::SurprisedBehindItem;
    }
    bool is_sitting() const { return sitting_pose_; }
    // Mappy took the item Goro hid behind: he stands holding up the 1000 sign.
    bool is_surprised() const { return ai_goal_ == AiGoal::SurprisedBehindItem; }

    void emit_draw(FrameDrawList& out, const Camera& cam) const;
    // Live cats are drawn as they stood at the start of the step (the screen shows the cat one
    // step behind its movement): MansionWorld calls this before anything moves in a step.
    void capture_shown();

private:
    enum class AiGoal {
        ChaseMappy,
        AvoidObstacleFloor,
        RecoverFromCeiling,
        Patrol,
        ApproachItem,
        HidingBehindItem,
        SurprisedBehindItem,
        TrapLanded,
        LeaveItem,
    };

    // One step of the dip on the trampoline (the game's path); the rise follows its end.
    void step_dip(LiveUpdateContext& ctx);
    bool touches_mappy(const LiveUpdateContext& ctx) const;
    bool reaches_mappy_at(double mappy_wx, double mappy_uy) const;
    void check_catch_mappy(const LiveUpdateContext& ctx);
    int mappy_side(const LiveUpdateContext& ctx) const;
    int choose_side(const LiveUpdateContext& ctx) const;
    void update_meowky_ai(const LiveUpdateContext& ctx);
    static double ceiling_floor_uy(const MansionLayout& layout, std::size_t shaft_idx);
    void update_goro_ai(double dt_sec, const LiveUpdateContext& ctx);
    void step_live_physics(double dt_sec, LiveUpdateContext& ctx);
    void begin_hop_off_ledge(const TrampolineShaftDef& sh, int dir);
    void begin_shaft_fall(double center_wx, double start_uy);
    void begin_wall_rebound();
    void update_live_motion_wall_rebound(double dt_sec);
    void begin_aimed_rise(int dir, const LiveUpdateContext& ctx);
    int select_sprite_frame() const;

    Kind kind_ = Kind::Meowky;
    ControlMode control_mode_ = ControlMode::Scripted;
    AiRole ai_role_ = AiRole::Chaser;
    int ai_slot_ = 0;  // the Meowky's place in the cat table (0 = the chaser)
    struct ShownPose {
        double wx = 0.0;
        double uy = 0.0;
        int frame = 0;
        bool flip = false;
        bool visible = false;
        bool behind_items = false;
        bool valid = false;
    };
    ShownPose shown_;
    // Live pose counter: walking it goes up each step, and on a step where it has bit 1 set it jumps
    // 4 more and the pose ((count & 12) / 4) and the facing are written, so both change on two steps
    // out of four. Falling down a shaft it starts at 255 and goes down each step, writing pose 4 or 5
    // (bit 2) and facing left on the steps with bit 1 set.
    int anim_count_ = 0;
    int anim_pose_ = 0;
    bool anim_flip_ = false;
    double anim_tick_sec_ = 0.0;
    void advance_walk_anim(double dt_sec);
    void advance_fall_anim(double dt_sec);
    State state_ = State::Inactive;

    double wx_ = 0.0;
    double uy_ = 240.0;
    double walk_speed_px_per_sec_ = 0.0;
    double shaft_speed_px_per_sec_ = 0.0;
    double stun_duration_sec_ = 0.0;
    double goro_hide_duration_sec_ = 0.0;
    // Goro surprised behind an item: time left on the 1000 sign, and where it stands.
    double surprise_sec_ = 0.0;
    double sign_wx_ = 0.0;
    double sign_uy_ = 0.0;
    bool facing_right_ = false;
    int move_dir_ = -1;
    double state_sec_ = 0.0;
    double anim_sec_ = 0.0;
    // The picture it keeps while a bell has it stunned or the wave carries it.
    int frozen_frame_ = 0;
    // The facing the wave found it with: the swept picture keeps it.
    bool frozen_flip_ = false;
    // A blink's visibility on the wave-hit step applies only to the following swept draw.
    int wave_hit_frame_ = -1;
    double trap_land_uy_ = 240.0;
    bool trap_landed_ = false;
    bool trap_land_delay_ = false;
    int pre_walk_anim_count_ = 0;

    // Scripted microwave sweep origin:
    double sweep_start_wx_ = 0.0;

    // Live AI state:
    AiGoal ai_goal_ = AiGoal::ChaseMappy;
    double obstacle_floor_uy_ = 240.0;
    double target_floor_uy_ = 240.0;
    int escape_dir_ = 1;
    int patrol_hdir_ = -1;
    int patrol_vdir_ = 1;
    bool waiting_for_rise_ = false;
    bool waiting_for_ceil_dip_ = false;
    bool behind_items_ = false;
    bool hop_from_knock_ = false;
    // Knocked through a thrown Mappy: drawn in the flattened picture until the blink ends.
    bool bumped_ = false;
    // Where the cat stood at the start of this step and the step before (walking).
    double step_start_wx_ = 0.0;
    double prev_step_start_wx_ = 0.0;
    bool step_start_walking_ = false;
    bool prev_step_start_walking_ = false;
    bool shut_press_patch_ = false;
    bool sitting_pose_ = false;
    double hide_timer_sec_ = 0.0;
    double chimney_rest_sec_ = 0.0;
    int chimney_beats_ = 0;          // beats of the chimney clock still to wait
    long chimney_checked_step_ = -1; // the clock step this cat last checked
    bool chimney_drop_ = false;      // this fall started at the chimney
    bool ceiling_tiles_gone_ = false;  // the house tiles are cleared (game over): no ceiling tile

    // Shaft / arc / knockback motion state:
    int waiting_door_idx_ = -1;
    std::size_t shaft_idx_ = 0;
    double arc_origin_wx_ = 0.0;
    double arc_origin_uy_ = 0.0;
    int arc_dir_ = 1;
    int rebound_out_steps_ = 5;  // steps out toward the wall before a wall rebound turns back
    double catch_floor_uy_ = 240.0;
    double ceil_base_uy_ = 80.0;
    bool ceil_from_plain_rise_ = false;
    double dip_start_uy_ = 240.0;
    double dip_duration_sec_ = 0.0;
    TrampolineDipPath dip_path_;
    bool aim_latch_done_ = false;
    bool catch_up_rise_picture_ = false;
    double rise_tick_sec_ = 0.0;  // time toward the next whole rise step after the aim latch
    double knock_origin_wx_ = 0.0;
    int knock_dir_ = -1;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_CAT_ACTOR_HPP
