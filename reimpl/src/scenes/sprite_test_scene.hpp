#ifndef MAPPY_REIMPL_SPRITE_TEST_SCENE_HPP
#define MAPPY_REIMPL_SPRITE_TEST_SCENE_HPP

#include "core/scene.hpp"

#include <filesystem>
#include <string>
#include <vector>

namespace mappy {

struct SlotDelta {
    int slot = 0;
    double d_rel_x = 0.0;
    double d_rel_y = 0.0;
    bool visible = false;
    int sprite = 0;
    int color = 0;
    int cols = 1;
    int rows = 1;
    bool flip_h = false;
    bool flip_v = false;
};

struct TimedStep {
    double hold_sec = 0.0;
    std::vector<SlotDelta> deltas;
};

struct SpriteSlotState {
    double rel_x = 0.0;
    double rel_y = 0.0;
    bool visible = false;
    int sprite = 0;
    int color = 0;
    int cols = 1;
    int rows = 1;
    bool flip_h = false;
    bool flip_v = false;
};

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
    void apply_step(std::size_t index);

    double unit_w_ = 16.0 / 224.0;
    double unit_h_ = 16.0 / 288.0;
    std::size_t num_slots_ = 64;
    std::vector<TimedStep> steps_;

    double elapsed_sec_ = 0.0;
    double step_elapsed_sec_ = 0.0;
    std::size_t step_index_ = 0;
    bool active_ = false;
    bool finished_ = false;
    std::vector<SpriteSlotState> slots_;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SPRITE_TEST_SCENE_HPP
