#ifndef MAPPY_REIMPL_TITLE_SCENE_HPP
#define MAPPY_REIMPL_TITLE_SCENE_HPP

#include "core/scene.hpp"

namespace mappy {

// Title attract-mode segment:
//   - Phase 0 (0.528 s): "NAMCO PRESENTS."
//   - Phase 1 (0.990 s): + full `mappy_logo.png`
//   - Phase 2 (2.0295 s): + "© 1983 NAMCO", "ALL RIGHTS RESERVED", and `namco_logo.png`
class TitleScene final : public Scene {
public:
    const char* name() const override { return "title"; }
    void set_last_score(int score) { last_score_ = score; }

    void reset() override;
    double advance(double dt_sec) override;
    bool is_finished() const override { return finished_; }
    void collect_draw_commands(FrameDrawList& out) const override;

private:
    std::size_t phase_ = 0;
    double phase_elapsed_sec_ = 0.0;
    int last_score_ = 0;
    bool finished_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_TITLE_SCENE_HPP
