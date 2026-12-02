#ifndef MAPPY_REIMPL_TITLE_SCENE_HPP
#define MAPPY_REIMPL_TITLE_SCENE_HPP

#include "core/scene.hpp"

namespace mappy {

// Reproduces the arcade `title` attract-mode segment (frames 802-1016):
//   - 802-833 (32 frames): "NAMCO PRESENTS."
//   - 834-893 (60 frames): + full `mappy_logo.png`
//   - 894-1016 (123 frames): + "© 1983 NAMCO", "ALL RIGHTS RESERVED", and `namco_logo.png`
class TitleScene final : public Scene {
public:
    const char* name() const override { return "title"; }

    void reset() override;
    double advance(double dt_sec) override;
    bool is_finished() const override { return finished_; }
    void collect_draw_commands(FrameDrawList& out) const override;

private:
    std::size_t phase_ = 0;
    double phase_elapsed_sec_ = 0.0;
    bool finished_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_TITLE_SCENE_HPP
