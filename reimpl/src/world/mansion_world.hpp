#ifndef MAPPY_REIMPL_WORLD_MANSION_WORLD_HPP
#define MAPPY_REIMPL_WORLD_MANSION_WORLD_HPP

#include "core/draw_commands.hpp"
#include "core/hud.hpp"
#include "core/input.hpp"
#include "world/bell.hpp"
#include "world/camera.hpp"
#include "world/cat_actor.hpp"
#include "world/door.hpp"
#include "world/gosenzo_actor.hpp"
#include "world/item_system.hpp"
#include "world/mansion_layout.hpp"
#include "world/mappy_actor.hpp"
#include "world/microwave.hpp"
#include "world/round_difficulty.hpp"
#include "world/trampoline.hpp"
#include "world/trap_floor.hpp"

#include <cstdint>
#include <random>
#include <string>
#include <vector>

namespace mappy {

class DemoCatScript;

// Shared mansion simulation uniting layout, follow-camera, Mappy, cats, doors,
// trampolines, microwave wave, collectible items, HUD state, and Z-order drawing.
// How far the game has got with building the house, for the frames it shows it unfinished:
// it draws the roof, then the floor rows from the top, each from its right end leftwards,
// then the walls, the foundations, the trampolines and the doors.
struct HouseBuild {
    int floor_rows = -1;        // floor rows drawn, from the top (-1: all of them, -2: all but the last)
    double row_from_wx = 0.0;   // the last of them is drawn only from here to its right end
    bool rest = true;           // walls, foundations, trampolines, doors and trap floors drawn
    double scroll_px = -1.0;    // the scroll it is drawn at (-1: the camera's)
};

class MansionWorld {
public:
    void load(const MansionLayout& layout);
    void reset_for_respawn();
    void apply_difficulty(const RoundDifficulty& difficulty);
    void seed_rng(std::uint32_t seed) { rng_.seed(seed); }
    void set_demo_cat_script(DemoCatScript* script) { demo_cat_script_ = script; }
    void set_frozen(bool frozen) { frozen_ = frozen; }
    bool is_frozen() const { return frozen_; }

    void step(double dt_sec, const PlayerInput& input);
    // Game over: only the Meowkies move (CatActor::update_game_over).
    void step_game_over(double dt_sec);
    // Only the cats, for the game-over screen.
    void emit_cats(FrameDrawList& out, const Camera& view) const;

    // Emit the house background, doors, trampolines, actors/items/wave sprites, and roof fg.
    void emit_draw(FrameDrawList& out, bool include_hud = true, const HouseBuild& build = HouseBuild{}) const;
    void drain_sfx(std::vector<std::string>& out);
    void queue_sfx(const std::string& name) { pending_sfx_.push_back(name); }

    // World object accessors for scene directors / spawn setup:
    Camera& camera() { return camera_; }
    const Camera& camera() const { return camera_; }
    MappyActor& mappy() { return mappy_; }
    const MappyActor& mappy() const { return mappy_; }
    std::vector<CatActor>& cats() { return cats_; }
    const std::vector<CatActor>& cats() const { return cats_; }
    GosenzoActor& gosenzo() { return gosenzo_; }
    const GosenzoActor& gosenzo() const { return gosenzo_; }
    const MicrowaveBeam& microwave() const { return microwave_; }
    std::vector<Door>& doors() { return doors_; }
    const std::vector<Door>& doors() const { return doors_; }
    const std::vector<Trampoline>& trampolines() const { return trampolines_; }
    std::vector<Trampoline>& trampolines() { return trampolines_; }
    const std::vector<Bell>& bells() const { return bells_; }
    std::vector<TrapFloor>& trap_floors() { return trap_floors_; }
    const std::vector<TrapFloor>& trap_floors() const { return trap_floors_; }
    ItemSystem& items() { return items_; }
    const ItemSystem& items() const { return items_; }
    const MansionLayout& layout() const { return layout_; }
    HudState& hud() { return hud_; }
    const HudState& hud() const { return hud_; }

    // Spawn a cat enemy (scripted HowtoScene or live domain AI) and return its index.
    std::size_t spawn_cat(CatActor::Kind kind, double wx, double uy, bool facing_right);
    std::size_t spawn_live_cat(CatActor::Kind kind,
                               CatActor::AiRole role,
                               double wx,
                               double uy,
                               int initial_hdir,
                               int initial_vdir = 1);

    bool is_mappy_caught() const { return mappy_caught_; }
    // Freeze the house from this step but let Mappy take this one step (he runs a step behind
    // the game's).
    void freeze_after_mappy_step() { frozen_ = true; mappy_moves_while_frozen_ = true; }
    // Let the house move again from this step, Mappy from the next.
    void unfreeze_before_mappy_step() { frozen_ = false; mappy_holds_one_step_ = true; }
    // In play a cat's catch lets the world run one more step before everything stops (the other
    // cats move on, and may catch him too); is_catch_settled() is true once it has.
    void set_catch_grace(bool on) { catch_grace_enabled_ = on; }
    bool is_catch_settled() const { return mappy_caught_ && catch_grace_steps_ == 0; }
    // The cats and trampolines are drawn a step behind; once the world has stopped,
    // this brings what is shown up to where they stand.
    void catch_up_shown();
    // Advance item score popups and multiplier badge colour one step without allowing pickups.
    void step_item_popups_only(double dt_sec);
    // Items are drawn a step after the house when it is redrawn for a new life.
    void set_items_shown(bool shown) { items_shown_ = shown; }
    void set_mappy_only_sprites(bool only) { mappy_only_sprites_ = only; }
    void set_entry_doorway_open(bool open) {
        entry_doorway_open_ = open;
        mappy_.set_entry_ledge_enabled(open);
    }
    // The trampoline task (off through a round's intro until the doors start to flash).
    void set_trampoline_task(bool on) { trampoline_task_on_ = on; }
    bool trampoline_task_on() const { return trampoline_task_on_; }
    void reset_trampolines();
    void spawn_hurry_reinforcements();
    void spawn_gosenzo();

    // Trigger opening a specific closed door (both from PlayerInput::action_door or director).
    void open_door(std::size_t door_index);
    // After a catch or a round clear the wave and its score popup keep running (cats it
    // touches are still carried and scored) before the end sequence starts.
    bool microwave_busy() const { return microwave_.is_active() || microwave_.is_score_active(); }
    void step_microwave_only(double dt_sec);

    // Mappy's button on a door: open it if closed, close it if open, nothing while it swings.
    void press_door(std::size_t door_index);
    // The door Mappy's press acts on (doors_.size() for none).
    std::size_t door_for_press(bool pressed_facing_right) const;
    // The catch found last step is checked again in the grace step (see step()).
    bool catch_recheck_ = false;
    double catch_cat_wx_ = 0.0;
    double catch_cat_uy_ = 0.0;

private:
    int pending_cat_knock_bonus_ = 0;
    void resolve_microwave(const MicrowaveBeam::StepResult& mw_res);
    void follow_mappy();
    double scroll_after_mappy_px() const;
    // A door Mappy opened knocks the cats in its swing area (swing_dir: the side it opens to).
    void knock_cats_at_door(const Door& door, int swing_dir);
    void add_door_knock_bonus(int cats);
    // Points through add_score; a bonus life plays its jingle.
    void award_points(int points);
    // Bells of rounds 8-10: swing, fall when Mappy bounces under one, stun the cats they pass.
    void step_bells(double dt_sec, bool swing_only);
    // Trap floors of rounds 12-14: Mappy's marks, the holes the walkers drop through.
    void check_mappy_on_trap_floors();
    void check_walkers_on_trap_floors();
    void step_trap_floor_timers(double dt_sec);
    // The open hole under a foot column on a floor, or nullptr.
    const TrapFloor* trap_hole_at(int foot_col, double floor_uy) const;
    // A cat a falling bell stunned: its score sign shows for a while next to it.
    struct StunSign {
        double wx = 0.0;
        double uy = 0.0;
        bool goro = false;
        int age_steps = 0;
    };
    MansionLayout layout_;
    RoundDifficulty difficulty_ = make_round_difficulty(1);
    Camera camera_;
    MappyActor mappy_;
    std::vector<CatActor> cats_;
    GosenzoActor gosenzo_;
    std::vector<Door> doors_;
    std::vector<Trampoline> trampolines_;
    std::vector<Bell> bells_;
    std::vector<StunSign> stun_signs_;
    double bell_step_sec_ = 0.0;
    std::vector<TrapFloor> trap_floors_;
    double trap_step_sec_ = 0.0;
    MicrowaveBeam microwave_;
    ItemSystem items_;
    HudState hud_;
    std::mt19937 rng_{0x4D415050u};
    DemoCatScript* demo_cat_script_ = nullptr;
    bool mappy_caught_ = false;
    bool items_shown_ = true;
    bool catch_grace_enabled_ = false;
    int catch_grace_steps_ = 0;
    bool mappy_only_sprites_ = false;
    bool entry_doorway_open_ = false;
    bool frozen_ = false;
    bool catch_trap_tail_pending_ = false;  // the trap floors count once more after the catch
    bool mappy_moves_while_frozen_ = false;
    bool mappy_holds_one_step_ = false;
    bool trampoline_task_on_ = true;
    std::vector<std::string> pending_sfx_;
    // The wave's points, counted with the cats a step ahead, reach the score a step later.
    int deferred_wave_points_ = 0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_MANSION_WORLD_HPP
