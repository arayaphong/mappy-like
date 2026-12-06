#ifndef MAPPY_REIMPL_APP_GAME_SESSION_HPP
#define MAPPY_REIMPL_APP_GAME_SESSION_HPP

#include "core/control_events.hpp"
#include "core/scene.hpp"
#include "scenes/credit_scene.hpp"
#include "scenes/play_scene.hpp"
#include "scenes/story_intro_scene.hpp"

#include <filesystem>
#include <string>
#include <vector>

namespace mappy {

// Top-level session state machine switching cleanly between attract sequence,
// coin-inserted PUSH START screen, and interactive gameplay flow.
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

    bool is_attract_cycle_finished() const;
    bool in_attract_mode() const { return mode_ == Mode::Attract; }
    const char* mode_name() const;
    bool in_play_mode() const { return mode_ == Mode::Play; }
    const PlayScene& play_scene() const { return play_scene_; }
    // The attract demo's world while the demo plays (for state traces), otherwise null.
    const MansionWorld* demo_world() const;
    PlayScene& test_play_scene() { return play_scene_; }
    int credits() const;
    int high_score() const;

private:
    enum class Mode {
        Attract,
        Credit,
        StoryIntro,
        Play,
    };

    bool can_interrupt_attract() const;

    SceneSequence attract_;
    CreditScene credit_scene_;
    StoryIntroScene story_intro_scene_;
    PlayScene play_scene_;
    Mode mode_ = Mode::Attract;
    int start_round_ = 1;
    int credits_ = 0;
    int high_score_ = 20000;
    std::vector<std::string> pending_sfx_;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_APP_GAME_SESSION_HPP
