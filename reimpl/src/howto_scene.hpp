#ifndef MAPPY_REIMPL_HOWTO_SCENE_HPP
#define MAPPY_REIMPL_HOWTO_SCENE_HPP

#include "scene.hpp"

namespace mappy {

// Unified attract-mode `howto` mansion scene (currently idle frames 1974-2567):
//   1. howto-house + howto-trampoline + howto-gap-1 (1974-2299):
//      whole-layer house (`house_howto_bg.png` + `house_howto_roof.png`), procedural parabola
//      trampoline, Mappy walks off floor 3, drops, bounces ("JUMP ON TRAMPOLINE" / "10 PTS.")
//   2. howto-door + howto-gap-2 (2300-2567):
//      flashing power door (`door_power.png`), Meowky approaches normal door (`door_normal.png`),
//      door swings open knocking Meowky stunned ("WHEN HIT BY DOOR" / "50 PTS."), then Mappy
//      walks right toward the open door before the camera scrolls in `howto-microwave`.
class HowtoScene final : public Scene {
public:
    const char* name() const override { return "howto"; }

    void reset() override;
    double advance(double dt_sec) override;
    bool is_finished() const override { return finished_; }
    void collect_draw_commands(FrameDrawList& out) const override;
    void drain_sfx(std::vector<std::string>& out) override;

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
        PostTrampolineGap,
        DoorIntro,
        MeowkyApproach,
        DoorSlam,
        DoorScoreHold,
        PostDoorWalk,
    };

    static double phase_duration(Phase p);

    Phase phase_ = Phase::IntroHold;
    double phase_t_ = 0.0;
    double scene_t_ = 0.0;
    bool finished_ = false;
    std::vector<std::string> pending_sfx_;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_HOWTO_SCENE_HPP
