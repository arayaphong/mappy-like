#ifndef MAPPY_REIMPL_SCENES_DEMO_PLAY_SCENE_HPP
#define MAPPY_REIMPL_SCENES_DEMO_PLAY_SCENE_HPP

#include "core/scene.hpp"
#include "world/mansion_world.hpp"

#include <string>
#include <vector>

namespace mappy {

// Attract-mode Round 1 `demo-play` scene (master idle frames 3632+):
// currently implements Phase 1 (transition + full Round 1 mansion + 4x30 intro through 3767).
class DemoPlayScene final : public Scene {
public:
    const char* name() const override { return "demo-play"; }

    void reset() override;
    double advance(double dt_sec) override;
    bool is_finished() const override { return finished_; }
    void collect_draw_commands(FrameDrawList& out) const override;
    void drain_sfx(std::vector<std::string>& out) override;

private:
    MansionWorld world_;
    double scene_frames_ = 0.0;
    bool finished_ = false;
    bool flash_started_ = false;
    bool show_game_over_ = false;
    bool cats_spawned_ = false;
    bool mappy_spawned_ = false;
    bool mappy_pose1_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SCENES_DEMO_PLAY_SCENE_HPP
