#ifndef MAPPY_REIMPL_SCENES_PLAY_SCENE_HPP
#define MAPPY_REIMPL_SCENES_PLAY_SCENE_HPP

#include "core/input.hpp"
#include "core/scene.hpp"
#include "scenes/bonus_round_scene.hpp"
#include "scenes/demo_script.hpp"
#include "world/demo_cat_script.hpp"
#include "world/mansion_world.hpp"
#include "world/round_difficulty.hpp"

#include <cstddef>
#include <string>
#include <vector>

namespace mappy {

// Interactive playable Round 1+ gameplay scene supporting initial right-wall entry,
// live player control, scoring, bonus lives, multi-life respawn, Hurry-Up & Gosenzo,
// round progression, round clear, and game over. The attract demo is the same game on round 1
// with its own entry, the controls from a DemoScript and a shorter end when Mappy is caught.
class PlayScene : public Scene {
public:
    void start_new_game(int credits, int high_score, int start_round = 1);
    // The attract demo, played with this script.
    void start_demo(const DemoScript& script, const DemoCatScript& cat_script);
    bool is_demo() const { return demo_; }
    std::size_t demo_cat_unused_decisions() const { return demo_cat_script_.unused_decision_count(); }
    void set_start_round(int round_number);
    void reset() override;

    void set_player_controls(const PlayerInput& raw_input, bool door_pressed_edge);
    void note_buttons(bool door, bool start1, bool start2);
    void add_coins(int count);

    int credits() const {
        return (phase_ == Phase::BonusRound) ? bonus_scene_.credits() : world_.hud().credits;
    }
    int high_score() const {
        return (phase_ == Phase::BonusRound) ? bonus_scene_.high_score() : world_.hud().high_score;
    }
    // Game over: a score at or above the cutoff (the fifth best) goes to the name entry instead.
    void set_high_score_cutoff(int score) { high_score_cutoff_ = score; }
    bool name_entry_due() const { return world_.hud().score_1up >= high_score_cutoff_; }
    const HudState& final_hud() const { return world_.hud(); }
    // Goro's walk animation counter (0 when the round has no Goro).
    int goro_anim_count() const {
        for (const CatActor& c : world_.cats()) {
            if (c.is_goro()) return c.anim_count();
        }
        return 0;
    }
    const char* phase_name() const;
    bool in_bonus_round() const { return phase_ == Phase::BonusRound; }
    const MansionWorld& world() const { return world_; }
    // Test hook (headless MAPPY_TEST_POKE): the world, to put actors where a test needs them.
    MansionWorld& test_world() { return world_; }
    BonusRoundScene& test_bonus_scene() { return bonus_scene_; }
    // Test hook, as when the game finds its cleared flag set: the house counts as cleared in the
    // step just played, as if its last item had been taken (the round number is shown when the
    // next round counts on).
    void test_force_clear(int round_number);
    // Test hook, as when the game's slow count is set: the Hurry-Up (or, after it, the coin)
    // comes when this many more steps of play have run, this step being the first.
    // A frame count of 0 or more also sets the step count the 1UP blink is read from (it
    // shows while bit 4 of that count is set).
    void test_set_hurry_steps(int steps, int frame_count);
    const BonusRoundScene& bonus_scene() const { return bonus_scene_; }
    int hurry_stage() const { return hurry_stage_; }

    double advance(double dt_sec) override;
    void collect_draw_commands(FrameDrawList& out) const override;
    void drain_sfx(std::vector<std::string>& out) override;
    bool is_finished() const override { return finished_; }
    const char* name() const override { return demo_ ? "demo-play" : "play"; }

private:
    enum class Phase {
        DemoEntry,
        FirstRoundEntry,
        RespawnReady,
        RespawnPrePlay,
        ActivePlay,
        CaughtAndDeath,
        RoundClear,
        BonusRound,
        GameOver,
    };

    enum class EntryStage {
        Black,
        WaitOutside,
        WalkAndBounce,
        PanCamera,
        QuestionDelay,
        DoorFlashDelay,
        TrampolineResetDelay,
        PrePlayPause,
    };

    void setup_round_layout(int round_number, int score_1up, int high_score, int credits, int reserve_lives,
                            int bonus_lives_given = 0);
    void spawn_round_cats();
    void enter_active_play();
    void stop_all_bgm();
    void begin_round_clear();
    bool bonus_round_next() const;
    // The game writes some sound commands a step or more after the step that decides them.
    void queue_sfx_after(int steps, const char* name);
    void release_delayed_sfx(double dt_sec);
    int caught_step() const;
    void update_caught_pose();
    void step_demo_entry(double& remaining);
    void restart_demo();

    MansionWorld world_;
    BonusRoundScene bonus_scene_;
    RoundDifficulty difficulty_ = make_round_difficulty(1);
    Phase phase_ = Phase::FirstRoundEntry;
    EntryStage entry_stage_ = EntryStage::Black;
    int start_round_ = 1;

    double phase_sec_ = 0.0;
    double play_elapsed_sec_ = 0.0;
    // Time since the game began: the power doors restart their flashing on its 3-step grid.
    double scene_clock_sec_ = 0.0;
    double pan_scroll_px_ = 256.0;
    int hurry_stage_ = 0;  // 0=waiting Hurry#1, 1=HURRY banner pause, 2=waiting Gosenzo, 3=Gosenzo active
    double hurry_timer_sec_ = 0.0;
    double hurry_banner_wx_ = 0.0;
    double hurry_banner_uy_ = 120.0;
    double hurry_banner_sec_ = 0.0;
    double hurry_end_sec_ = 0.0;  // banner time at which the house moves on
    bool show_question_mark_ = false;
    bool story_entry_ = false;
    struct DelayedSfx {
        double sec_left = 0.0;
        std::string name;
    };
    std::vector<DelayedSfx> delayed_sfx_;
    double score_redraw_sec_ = 0.0;
    double story_clock_sec_ = 0.0;
    double blink_base_sec_ = 0.0;
    bool is_respawn_ = false;
    // The ROUND card comes straight from a cleared house (not from the bonus round).
    bool round_from_clear_ = false;
    bool round_from_bonus_ = false;
    int test_clear_round_ = 0;  // the next house after the bonus round comes up as after a clear
    bool respawn_actors_spawned_ = false;
    bool respawn_door_flash_pending_ = false;
    bool respawn_door_beat_color_ = false;  // after a miss the power doors show the beat's colour at once
    int respawn_mappy_stage_ = 0;
    bool death_sfx_played_ = false;
    bool death_life_taken_ = false;
    // Steps the end sequence still waits after a wave with no score sign is gone (see CaughtAndDeath).
    int death_wave_wait_steps_ = 0;
    // Steps of the end sequence in which the game's other tasks still run (after such a wave).
    int death_tasks_steps_ = 0;
    bool clear_cats_hidden_ = false;
    bool clear_fanfare_played_ = false;
    bool clear_parked_ = false;  // the round was cleared with a wave in flight: the cats were parked at once
    bool finished_ = false;

    int live_move_x_ = 0;
    bool door_pulse_pending_ = false;
    int high_score_cutoff_ = 0x7FFFFFFF;

    // The attract demo.
    bool demo_ = false;
    DemoScript demo_script_;
    DemoScriptPlayer demo_player_;
    DemoCatScript demo_cat_script_;
    double demo_script_delay_sec_ = 0.0;
    bool demo_game_over_shown_ = false;
    int death_shock_step_ = 0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SCENES_PLAY_SCENE_HPP
