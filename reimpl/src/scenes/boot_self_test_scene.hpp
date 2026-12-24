#ifndef MAPPY_REIMPL_BOOT_SELF_TEST_SCENE_HPP
#define MAPPY_REIMPL_BOOT_SELF_TEST_SCENE_HPP

#include "core/scene.hpp"

namespace mappy {

// Opening pretend self-test & game-settings summary scene rendered via UTF-8
// text commands on the 28x36 character grid (PatrickHand-Regular.ttf + SDL_ttf):
//   - status check text progression (memory & I/O OK lines)
//   - game configuration summary screen
//   - "SCROLL 00" clear screen
//   - persistent score header ("1UP / HIGH SCORE 20000 / CREDIT ∞")
class BootSelfTestScene final : public Scene {
public:
    const char* name() const override { return "boot-self-test"; }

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

#endif  // MAPPY_REIMPL_BOOT_SELF_TEST_SCENE_HPP
