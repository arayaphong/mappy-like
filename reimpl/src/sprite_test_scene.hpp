#ifndef MAPPY_REIMPL_SPRITE_TEST_SCENE_HPP
#define MAPPY_REIMPL_SPRITE_TEST_SCENE_HPP

#include <filesystem>
#include <string>
#include <vector>

namespace mappy {

// Engine-agnostic draw command in normalized [0..1] portrait screen space.
struct SpriteDrawCmd {
    int sprite = 0;      // 0..63 cell index in the sprite sheet
    int palette = 0;     // 0..15 palette row in the sprite sheet
    double rel_x = 0.0;  // left edge as fraction of screen width (1.0 = 224 ref px)
    double rel_y = 0.0;  // top edge as fraction of screen height (1.0 = 288 ref px)
    double rel_w = 0.0;  // width as fraction of screen width
    double rel_h = 0.0;  // height as fraction of screen height
    bool flip_h = false; // horizontal mirror on upright portrait screen
    bool flip_v = false; // vertical mirror on upright portrait screen
};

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

class SpriteTestScene {
public:
    bool load(const std::filesystem::path& tsv_path, std::string& error);

    void reset();

    // Advance scene clock by real elapsed seconds (independent of FPS).
    void advance(double dt_sec);

    // Emit normalized draw commands for the current instant.
    void collect_draw_commands(std::vector<SpriteDrawCmd>& out) const;

    bool is_active() const { return active_; }
    bool is_finished() const { return finished_; }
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
