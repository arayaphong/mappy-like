#ifndef MAPPY_REIMPL_SCENES_DEMO_PLAY_SCENE_HPP
#define MAPPY_REIMPL_SCENES_DEMO_PLAY_SCENE_HPP

#include "core/scene.hpp"
#include "world/mansion_world.hpp"

#include <filesystem>
#include <string>
#include <vector>

namespace mappy {

// Attract-mode Round 1 `demo-play` scene:
// 1. Round 1 transition + 4x30 frozen intro.
// 2. Timed input script (data/demo_play_inputs.tsv) with live 4-shaft MansionWorld and Cat AI.
// 3. Caught freeze, sprite-cleared death spin, and collapse hold.
class DemoPlayScene final : public Scene {
public:
    struct ScriptStep {
        double dur_sec = 0.0;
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
    const MansionWorld& world() const { return world_; }

private:
    PlayerInput current_script_input();
    void apply_intro_milestones();
    void update_caught_pose();

    std::vector<ScriptStep> steps_;
    MansionWorld world_;
    double scene_sec_ = 0.0;
    bool finished_ = false;
    bool flash_started_ = false;
    bool show_game_over_ = false;
    bool cats_spawned_ = false;
    bool mappy_spawned_ = false;
    bool mappy_pose1_ = false;
    bool play_started_ = false;
    std::size_t script_idx_ = 0;
    double script_step_sec_ = 0.0;
    double script_delay_sec_ = 0.0;
    bool script_door_pulsed_ = false;
    bool caught_seq_started_ = false;
    double caught_sec_ = 0.0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SCENES_DEMO_PLAY_SCENE_HPP
