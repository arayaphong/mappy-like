#ifndef MAPPY_REIMPL_SCENES_BONUS_ROUND_SCENE_HPP
#define MAPPY_REIMPL_SCENES_BONUS_ROUND_SCENE_HPP

#include "core/hud.hpp"
#include "core/input.hpp"
#include "core/rumble_events.hpp"
#include "core/scene.hpp"
#include "world/camera.hpp"
#include "world/trampoline.hpp"

#include <cstddef>
#include <string>
#include <vector>

namespace mappy {

// Interactive Bonus Round scene (triggered on Rounds 3, 7, 11, 15, ...):
// intro card -> trampoline-hopping obstacle course with 15 red balloons + 1 Goro balloon
// -> Goro reveal -> staged EARNINGS tally and transition to the next round.
class BonusRoundScene : public Scene {
public:
    void start_bonus(int round_number,
                     int score_1up,
                     int high_score,
                     int reserve_lives,
                     int bonus_lives_given);
    void reset() override;

    void set_player_controls(const PlayerInput& raw_input);
    void note_buttons(bool door, bool start1);
    // Test hook: pop Goro's balloon now, as if Mappy had reached it (only while playing).
    void test_pop_goro_balloon();
    void test_pop_red_balloons(int count, bool count_goro);
    // Sets the popped count (Goro's included when goro is set) and leaves the balloons drawn.
    void test_set_pop_count(int total, bool goro);
    // Test hook: the course (balloons, Goro's run, the round after) is that of round_number while
    // the flags stay as drawn; only before play starts.
    void test_set_course_round(int round_number);
    double goro_wx() const { return goro_wx_; }
    double goro_uy() const { return goro_uy_; }

    int score_1up() const { return hud_.score_1up; }
    int high_score() const { return hud_.high_score; }
    int reserve_lives() const { return hud_.reserve_lives; }
    int bonus_lives_given() const { return hud_.bonus_lives_given; }
    const char* phase_name() const;
    const char* mappy_state_name() const;
    double mappy_wx() const { return mappy_wx_; }
    double mappy_uy() const { return mappy_uy_; }
    bool mappy_facing_right() const { return mappy_facing_right_; }
    std::size_t shaft_idx() const { return shaft_idx_; }
    int round_number() const { return course_round_; }
    double camera_scroll_px() const { return camera_.scroll_px(); }
    int balloons_remaining() const;
    const std::vector<Trampoline>& trampolines() const { return trampolines_; }

    double advance(double dt_sec) override;
    void collect_draw_commands(FrameDrawList& out) const override;
    void drain_sfx(std::vector<std::string>& out) override;
    void drain_rumble(std::vector<RumbleEvent>& out);
    double elapsed_sec() const { return scene_sec_; }
    bool is_finished() const override { return finished_; }
    bool is_awaiting_secret_start() const {
        return phase_ == Phase::Playing && secret_count_ >= 3 && secret_count_ < 6;
    }
    const char* name() const override { return "bonus"; }

private:
    enum class Phase {
        Intro,
        PreStart,
        Playing,
        GoroReveal,
        EndPause,
        Tally,
    };

    enum class GoroMotion {
        Hop,
        Fall,
        Dip,
        Rise,
    };

    enum class MappyState {
        ShaftFall,
        TrampolineDip,
        TrampolineRise,
        CeilingBounce,
        LeapArc,
        WallRebound,
    };

    struct Balloon {
        double wx = 0.0;
        double uy = 0.0;
        bool is_goro = false;
        bool popped = false;
        int first_frame = 0;  // the second set starts on the other picture
    };

    void setup_course();
    void step_mappy(double dt_sec);
    void step_mappy_motion(double dt_sec);
    void begin_rise();
    void advance_pose();
    void start_shaft_fall_from_arc();
    void scroll_camera_for_move(int dir, double dx);
    void sync_shaft_idx();
    void check_balloon_pops();
    void update_camera();
    void advance_phase(double& remaining);
    bool label_1up_visible() const;
    void start_goro_run();
    void step_goro_run();
    void end_goro_run();
    void start_tally();
    int tally_step() const;
    void emit_tally(FrameDrawList& out) const;
    void award_points(int points);
    int select_mappy_sprite() const;

    Phase phase_ = Phase::Intro;
    MappyState mappy_state_ = MappyState::ShaftFall;

    Camera camera_;
    HudState hud_;

    std::vector<Trampoline> trampolines_;
    std::vector<Balloon> balloons_;
    std::vector<std::string> pending_sfx_;
    std::vector<std::string> next_step_sfx_;  // sounded at the start of the next step
    std::vector<RumbleEvent> pending_rumble_;

    int live_move_x_ = 0;
    bool finished_ = false;

    double phase_sec_ = 0.0;
    double play_elapsed_sec_ = 0.0;
    double play_remaining_sec_ = 0.0;

    // Mappy state inside the 9-shaft obstacle course:
    std::size_t shaft_idx_ = 8;
    std::size_t active_tramp_idx_ = 0;
    double mappy_wx_ = 412.0;
    double mappy_uy_ = 96.0;
    bool mappy_facing_right_ = false;
    double state_sec_ = 0.0;
    double ceil_base_uy_ = 36.0;
    int ceiling_step_ = 0;
    TrampolineDipPath dip_path_;
    // Active shaft pose step counter and current sprite pose index.
    int anim_count_ = 0;
    int mappy_pose_ = 4;
    int tear_steps_left_ = -1;  // the sink steps left through a torn trampoline, -1 none
    bool fall_start_pending_ = false;  // the next fall step starts a fall (pose 4, even height)
    double play_step_accum_sec_ = 0.0;
    double arc_origin_wx_ = 412.0;
    double arc_origin_uy_ = 120.0;
    int arc_dir_ = -1;
    int arc_step_ = 0;

    bool prestart_nudged_ = false;
    double scene_sec_ = 0.0;

    // Goro's run when his balloon is popped:
    double goro_wx_ = 28.0;
    double goro_uy_ = 208.0;
    double goro_step_accum_sec_ = 0.0;
    int goro_step_ = 0;
    int goro_calls_ = 1;
    bool goro_hops_ = false;
    int goro_target_balloon_ = -1;
    GoroMotion goro_motion_ = GoroMotion::Rise;

    // Tally summary:
    int red_popped_ = 0;
    bool goro_popped_ = false;
    int course_round_ = 3;  // the round whose course this is (the flags' round unless a test sets it)
    int goro_count_ = 0;
    bool is_perfect_ = false;
    bool tally_awarded_ = false;
    bool show_secret_text_ = false;
    int secret_count_ = 0;
    bool tally_music_started_ = false;
    double end_pause_sec_ = 0.0;
    int total_bonus_pts_ = 0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SCENES_BONUS_ROUND_SCENE_HPP
