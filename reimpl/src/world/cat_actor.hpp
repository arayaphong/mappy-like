#ifndef MAPPY_REIMPL_WORLD_CAT_ACTOR_HPP
#define MAPPY_REIMPL_WORLD_CAT_ACTOR_HPP

#include "core/draw_commands.hpp"
#include "world/camera.hpp"
#include "world/door.hpp"
#include "world/item_system.hpp"
#include "world/mansion_layout.hpp"
#include "world/trampoline.hpp"

#include <cstdint>
#include <random>
#include <vector>

namespace mappy {

// Police-chasing cat enemy (Meowky or Boss Goro).
// Supports both scripted HowtoScene playback (!arcade_mode_) and live Round 1 AI/physics.
class CatActor {
public:
    enum class Kind { Meowky, Goro };
    enum class State { Inactive, Idle, Walk, Knockback, Stunned, SweptByMicrowave };

    void reset();
    void spawn(Kind kind, double wx, double uy, bool facing_right);
    void spawn_idle(Kind kind, double wx, double uy, bool facing_right);

    // Live arcade mode ($2200 Goro, $2230/$2260/$2290 Meowky #0..#2):
    void spawn_arcade(Kind kind, int meowky_idx, int ram_x, int ram_y, std::uint8_t initial_dir);
    void step_arcade_ai(std::mt19937& rng,
                        int mappy_ram_x,
                        int mappy_ram_y,
                        bool mappy_in_air,
                        const std::vector<ItemSystem::Instance>& items,
                        bool& mappy_caught_out);
    void step_arcade_physics(const MansionLayout& layout,
                             std::vector<Door>& doors,
                             std::vector<Trampoline>& trampolines,
                             std::uint8_t& vblank_timer_13b6,
                             bool& timer_13b6_consumed);
    void start_wave_sweep(int wave_dir);
    void enter_chimney_wait(int slot_ticks);
    void force_floor_knockback(int dir);

    void hit_by_door(int dir);
    void sweep_by_microwave(int dir);
    void nudge_x(double dx);
    void update(double dt_frames);

    bool is_active() const { return state_ != State::Inactive; }
    bool is_arcade() const { return arcade_mode_; }
    bool is_swept() const {
        if (arcade_mode_) {
            return arcade_state_ == 0x10 || arcade_state_ == 0x11 || arcade_state_ == 0x12;
        }
        return state_ == State::SweptByMicrowave;
    }
    bool is_wave_carried() const { return arcade_mode_ && (arcade_state_ == 0x10 || arcade_state_ == 0x11); }
    bool draws_behind_items() const { return arcade_mode_ && behind_items_; }
    bool is_goro() const { return kind_ == Kind::Goro; }
    int ram_x() const { return ram_x_fp_ >> 8; }
    int ram_y() const { return ram_y_fp_ >> 8; }
    std::uint8_t arcade_state() const { return arcade_state_; }
    std::uint8_t dir_byte() const { return dir_byte_; }
    State state() const { return state_; }
    double wx() const { return wx_; }
    double uy() const { return uy_; }

    void emit_draw(FrameDrawList& out, const Camera& cam) const;

private:
    enum class AiMode {
        MeowkyNormal,
        MeowkyWaitRise,
        MeowkyWaitTargetY,
        MeowkyWaitCeilDip,
        MeowkyWaitCeilRise,
        MeowkyWaitCeilTarget,
        GoroWalk,
        GoroApproachItem,
        GoroHiding,
        GoroLeaveItem,
        GoroWaitRise,
        GoroChooseExit,
    };

    void sync_world_pos();
    void start_door_knockback(int dir);

    Kind kind_ = Kind::Meowky;
    State state_ = State::Inactive;
    double wx_ = 0.0;
    double uy_ = 240.0;
    bool facing_right_ = false;
    int dir_ = -1;
    double state_frames_ = 0.0;
    double sweep_start_wx_ = 0.0;

    // Live arcade fixed-point state & AI registers:
    bool arcade_mode_ = false;
    int meowky_idx_ = -1;
    std::uint8_t arcade_state_ = 0;
    int ram_x_fp_ = 0;
    int ram_y_fp_ = 0;
    int vx_fp_ = 224;
    int vy_fp_ = 480;
    std::uint8_t dir_byte_ = 0;
    std::uint8_t saved_dir_23_ = 0;
    std::uint8_t collision_flags_1b_ = 0;
    std::uint8_t prev_1b_20_ = 0;
    int target_ram_y_1f_ = 0;
    int sp_ = 0;
    std::uint8_t anim_counter_17_ = 0;
    bool behind_items_ = false;
    bool cat_blink_pal15_ = false;

    AiMode ai_mode_ = AiMode::MeowkyNormal;
    int hide_timer_ = 0;
    int sit_timer_ = 0;

    int waiting_door_idx_ = -1;
    std::size_t shaft_idx_ = 0;
    int arc_origin_ram_x_ = 0;
    int arc_origin_ram_y_ = 0;
    int arc_dir_ = 1;
    int arc_step_ = 0;
    int dip_step_ = 0;
    int dip_total_steps_ = 4;
    bool dip_triggered_tramp_ = false;
    bool dip_from_floor0_ = false;
    int rise_aim_dir_ = 0;
    bool rise_exit_ready_ = false;
    int catch_floor_ram_y_ = 224;
    int ceil_base_ram_y_ = 0;
    int wall_rebound_dir_ = 1;
    enum class SubPhase { None, AimedRise, CeilingBounce, WallRebound, BounceToFloor };
    SubPhase sub_phase_ = SubPhase::None;

    int knock_dir_ = -1;
    int knock_origin_ram_x_ = 0;
    int knock_step_ = 0;
    int stun_timer_ = 0;
    int blink_timer_ = 0;

    int wave_dir_ = 1;
    int chimney_ticks_ = 0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_CAT_ACTOR_HPP
