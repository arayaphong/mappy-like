#ifndef MAPPY_REIMPL_SCENES_DEMO_PLAY_SCENE_HPP
#define MAPPY_REIMPL_SCENES_DEMO_PLAY_SCENE_HPP

#include "core/scene.hpp"
#include "world/mansion_world.hpp"

#include <filesystem>
#include <string>
#include <vector>

namespace mappy {

// Attract-mode Round 1 `demo-play` scene (master idle frames 3632..5532):
// Phase 1: transition + Round 1 layout + 4x30 intro (3632..3767).
// Phase 2-3: ROM input script $A890..$A8F5 + 4-shaft Mappy + live Cat AI (3768..5265).
// Phase 4: demo-caught (5266..5366), demo-death spin (5367..5471), demo-end hold (5472..5532).
class DemoPlayScene final : public Scene {
public:
    struct ScriptStep {
        double dur_frames = 1.0;
        int move_x = 0;
        bool action_door = false;
    };

    const char* name() const override { return "demo-play"; }

    bool load(const std::filesystem::path& inputs_tsv, std::string& error);
    void reset() override;
    double advance(double dt_sec) override;
    bool is_finished() const override { return finished_; }
    void collect_draw_commands(FrameDrawList& out) const override;
    void drain_sfx(std::vector<std::string>& out) override;

private:
    PlayerInput current_script_input();

    std::vector<ScriptStep> steps_;
    MansionWorld world_;
    double tick_accum_sec_ = 0.0;
    double scene_frames_ = 0.0;
    bool finished_ = false;
    bool flash_started_ = false;
    bool show_game_over_ = false;
    bool cats_spawned_ = false;
    bool mappy_spawned_ = false;
    bool mappy_pose1_ = false;
    bool play_started_ = false;
    std::size_t script_idx_ = 0;
    double script_step_frames_ = 0.0;
    bool script_door_pulsed_ = false;
    bool caught_seq_started_ = false;
    double caught_frames_ = 0.0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SCENES_DEMO_PLAY_SCENE_HPP
