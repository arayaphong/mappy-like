#ifndef MAPPY_REIMPL_HOWTO_TRAMPOLINE_SCENE_HPP
#define MAPPY_REIMPL_HOWTO_TRAMPOLINE_SCENE_HPP

#include "house_map.hpp"
#include "scene.hpp"

#include <filesystem>
#include <string>

namespace mappy {

// Reproduces Step 1 of the attract-mode `howto` sequence (idle frames 1974-2299):
//   - howto-house:      full 3-layer house + MAPPY logo (immediately drawn, no 6809 roof tearing)
//   - howto-trampoline: Mappy walks left, hops off floor 3 into the left shaft, drops onto the
//                       procedural parabola trampoline ("JUMP ON TRAMPOLINE"), stretches & rebounds
//                       onto floor 1 ("10 PTS.") while the trampoline shifts green -> blue -> green
//   - howto-gap-1:      tutorial text clears and holds before the next howto demo
class HowtoTrampolineScene final : public Scene {
public:
    const char* name() const override { return "howto-trampoline"; }

    bool load(const std::filesystem::path& house_map_path, std::string& error);

    void reset() override;
    double advance(double dt_sec) override;
    bool is_finished() const override { return finished_; }
    void collect_draw_commands(FrameDrawList& out) const override;

private:
    enum class Phase {
        IntroHold,
        WalkLeft,
        HopOffLedge,
        ShaftDrop,
        TutorialPause,
        TrampolineDip,
        TrampolineRise,
        BounceToFloor,
        LandedScore,
        PostGap,
    };

    static double phase_duration(Phase p);

    HouseMap house_map_;
    Phase phase_ = Phase::IntroHold;
    double phase_t_ = 0.0;
    bool finished_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_HOWTO_TRAMPOLINE_SCENE_HPP
