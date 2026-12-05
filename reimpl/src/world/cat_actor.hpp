#ifndef MAPPY_REIMPL_WORLD_CAT_ACTOR_HPP
#define MAPPY_REIMPL_WORLD_CAT_ACTOR_HPP

#include "core/draw_commands.hpp"
#include "world/camera.hpp"
#include "world/door.hpp"
#include "world/item_system.hpp"
#include "world/mansion_layout.hpp"
#include "world/trampoline.hpp"

#include <cstddef>
#include <random>
#include <vector>

namespace mappy {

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
        bool& mappy_caught_out;
        // Cats knocked this step by a door Mappy pushed (50 points each).
        int& door_knock_bonus_out;
        // Mappy took an item while Goro hid behind it (1000 points each).
        int& goro_surprise_bonus_out;
    };

    void reset();
    void spawn(Kind kind, double wx, double uy, bool facing_right);
    void spawn_live(Kind kind,
                    AiRole role,
                    double wx,
                    double uy,
                    int initial_hdir,
                    int initial_vdir = 1);
    void configure_tuning(double walk_px_per_sec, double shaft_px_per_sec, double stun_hide_sec);
    void boost_walk_speed(double add_px_per_sec);

    void update_scripted(double dt_sec);
    void update_live(double dt_sec, LiveUpdateContext& ctx);

    void hit_by_door(int dir);
    void sweep_by_microwave(int dir);
    void enter_chimney_wait(int slot_index);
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

    bool is_active() const { return state_ != State::Inactive; }
    bool is_live_ai() const { return control_mode_ == ControlMode::LiveAi; }
    // Walking or standing on a floor: a door can knock it over.
    bool is_knockable() const { return state_ == State::Idle || state_ == State::Walk; }
    bool is_swept() const { return state_ == State::SweptByWave || state_ == State::ChimneyWait; }
    bool is_wave_carried() const { return state_ == State::SweptByWave; }
    bool is_bell_stunned() const { return state_ == State::BellStunned; }
    bool draws_behind_items() const { return behind_items_; }
    bool is_goro() const { return kind_ == Kind::Goro; }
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

private:
    enum class AiGoal {
        ChaseMappy,
        AvoidObstacleFloor,
        RecoverFromCeiling,
        Patrol,
        ApproachItem,
        HidingBehindItem,
        SurprisedBehindItem,
        LeaveItem,
    };

    bool touches_mappy(const LiveUpdateContext& ctx) const;
    void check_catch_mappy(const LiveUpdateContext& ctx) const;
    void update_meowky_ai(const LiveUpdateContext& ctx);
    static double ceiling_floor_uy(const MansionLayout& layout, std::size_t shaft_idx);
    void update_goro_ai(double dt_sec, const LiveUpdateContext& ctx);
    void step_live_physics(double dt_sec, LiveUpdateContext& ctx);
    void begin_hop_off_ledge(const TrampolineShaftDef& sh, int dir);
    void begin_shaft_fall(double center_wx, double start_uy);
    void begin_aimed_rise(int dir);
    int select_sprite_frame() const;

    Kind kind_ = Kind::Meowky;
    ControlMode control_mode_ = ControlMode::Scripted;
    AiRole ai_role_ = AiRole::Chaser;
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
    // The picture it keeps while a bell has it stunned.
    int frozen_frame_ = 0;
    double trap_land_uy_ = 240.0;
    bool trap_landed_ = false;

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
    bool sitting_pose_ = false;
    double hide_timer_sec_ = 0.0;
    double chimney_rest_sec_ = 0.0;
    double chimney_wait_sec_ = 0.0;

    // Shaft / arc / knockback motion state:
    int waiting_door_idx_ = -1;
    std::size_t shaft_idx_ = 0;
    double arc_origin_wx_ = 0.0;
    double arc_origin_uy_ = 0.0;
    int arc_dir_ = 1;
    double catch_floor_uy_ = 240.0;
    double ceil_base_uy_ = 80.0;
    int wall_rebound_dir_ = 1;
    double dip_start_uy_ = 240.0;
    double dip_duration_sec_ = 0.0;
    bool aim_latch_done_ = false;
    bool rise_exit_ready_ = false;
    double knock_origin_wx_ = 0.0;
    int knock_dir_ = -1;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_CAT_ACTOR_HPP
