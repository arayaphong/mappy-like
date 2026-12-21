#ifndef MAPPY_REIMPL_APP_GAME_SESSION_HPP
#define MAPPY_REIMPL_APP_GAME_SESSION_HPP

#include "core/control_events.hpp"
#include "core/scene.hpp"
#include "scenes/credit_scene.hpp"
#include "scenes/name_entry_scene.hpp"
#include "scenes/play_scene.hpp"
#include "scenes/story_intro_scene.hpp"
#include "scenes/top5_scene.hpp"

#include <array>

#include <filesystem>
#include <string>
#include <vector>

namespace mappy {

// Top-level session state machine switching cleanly between attract sequence,
// PUSH START screen, and interactive gameplay flow.
class GameSession {
public:
    bool init(const std::filesystem::path& assets_dir, std::string& error);
    void set_start_round(int round_number);
    void reset();
    bool seek_scene(const std::string& scene_name);
    void skip_to_next_scene();

    void step(double dt_sec, const ControlStepEvents& ev);
    void collect_draw_commands(FrameDrawList& out) const;
    void drain_sfx(std::vector<std::string>& out);
    void drain_rumble(std::vector<RumbleEvent>& out);

    bool is_attract_cycle_finished() const;
    bool in_attract_mode() const { return mode_ == Mode::Attract; }
    const char* mode_name() const;
    bool in_play_mode() const { return mode_ == Mode::Play; }
    bool in_credit_mode() const { return mode_ == Mode::Credit; }
    bool can_pause() const;
    bool should_start_open_pause() const;
    void end_current_game();
    // Which scene runs (attract, credit, story, play, name entry), to tell a step that changes it.
    int mode_index() const { return static_cast<int>(mode_); }
    const PlayScene& play_scene() const { return play_scene_; }
    // The attract demo's world while the demo plays (for state traces), otherwise null.
    const MansionWorld* demo_world() const;
    int demo_cat_unused_decisions() const;
    PlayScene& test_play_scene() { return play_scene_; }
    NameEntryScene& test_name_entry_scene() { return name_entry_scene_; }
    // Test: sets one row of the TOP 5 table (score, round; the initials stay). The high score
    // shown at the top is a value of its own in the game and is left as it is.
    void test_set_top5_row(int row, int score, int round);
    int high_score() const;
    // The TOP 5 table (during the name entry, with the new row as it is being entered).
    const std::array<HighScoreEntry, 5>& top5() const {
        return (mode_ == Mode::NameEntry) ? name_entry_scene_.entries() : top5_;
    }

private:
    enum class Mode {
        Attract,
        Credit,
        StoryIntro,
        Play,
        NameEntry,
    };

    bool can_interrupt_attract() const;
    // After the game (and the name entry): return to the PUSH START screen.
    void leave_game(double rem_sec);
    void sync_top5();
    void push_top5();
    void push_attract_score();

    SceneSequence attract_;
    CreditScene credit_scene_;
    StoryIntroScene story_intro_scene_;
    PlayScene play_scene_;
    NameEntryScene name_entry_scene_;
    std::array<HighScoreEntry, 5> top5_ = default_top5_entries();
    Mode mode_ = Mode::Attract;
    int start_round_ = 1;
    int high_score_ = 20000;
    int last_game_score_ = 0;
    std::vector<std::string> pending_sfx_;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_APP_GAME_SESSION_HPP
