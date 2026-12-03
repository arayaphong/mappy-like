#ifndef MAPPY_REIMPL_SCENES_STORY_INTRO_SCENE_HPP
#define MAPPY_REIMPL_SCENES_STORY_INTRO_SCENE_HPP

#include "core/scene.hpp"

#include <string>
#include <vector>

namespace mappy {

// Game-start story parade cutscene: "NOW ON TO THE STORY / PLAYER 1  READY!"
class StoryIntroScene final : public Scene {
public:
    const char* name() const override { return "story-intro"; }

    void reset() override;
    void set_high_score(int high_score) { high_score_ = high_score; }

    double advance(double dt_sec) override;
    bool is_finished() const override { return finished_; }
    void collect_draw_commands(FrameDrawList& out) const override;
    void drain_sfx(std::vector<std::string>& out) override;

private:
    double elapsed_sec_ = 0.0;
    int high_score_ = 20000;
    bool music_triggered_ = false;
    bool finished_ = false;
    std::vector<std::string> pending_sfx_;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SCENES_STORY_INTRO_SCENE_HPP
