#ifndef MAPPY_REIMPL_SPRITE_TEST_SCENE_HPP
#define MAPPY_REIMPL_SPRITE_TEST_SCENE_HPP

#include "core/scene.hpp"

#include <cstddef>
#include <filesystem>
#include <string>
#include <vector>

namespace mappy {

struct SpriteKeyframeItem {
    double rel_x = 0.0;
    double rel_y = 0.0;
    int frame_index = 0;
    bool flip_h = false;
    bool flip_v = false;
};

struct SpriteKeyframeStep {
    double hold_sec = 0.0;
    std::vector<SpriteKeyframeItem> sprites;
};

/// Opening pretend boot sprite-parade scene driven by timed keyframe sprite lists.
class SpriteTestScene final : public Scene {
public:
    bool load(const std::filesystem::path& tsv_path, std::string& error);

    const char* name() const override { return "boot-sprite-test"; }
    void reset() override;
    double advance(double dt_sec) override;
    bool is_finished() const override { return finished_; }
    void collect_draw_commands(FrameDrawList& out) const override;

    bool is_active() const { return active_; }
    double elapsed_seconds() const { return elapsed_sec_; }

private:
    std::vector<SpriteKeyframeStep> steps_;

    double elapsed_sec_ = 0.0;
    double step_elapsed_sec_ = 0.0;
    std::size_t step_index_ = 0;
    bool active_ = false;
    bool finished_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SPRITE_TEST_SCENE_HPP
