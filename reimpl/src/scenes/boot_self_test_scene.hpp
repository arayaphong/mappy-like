#ifndef MAPPY_REIMPL_BOOT_SELF_TEST_SCENE_HPP
#define MAPPY_REIMPL_BOOT_SELF_TEST_SCENE_HPP

#include "core/scene.hpp"

namespace mappy {

// Reproduces frames 747-801 of the arcade boot sequence using high-level UTF-8
// text commands on the 28x36 character grid (rendered via mappy.ttf + SDL_ttf):
//   - boot-self-test (747-778): RAM OK -> ROM -> ROM OK -> I/O -> I/O OK
//   - boot-settings  (779-781): DIP switch summary screen
//   - boot-scroll    (782-788): SCROLL 00
//   - boot-header    (789-801): 1UP / HIGH SCORE 20000 / CREDIT 0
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
