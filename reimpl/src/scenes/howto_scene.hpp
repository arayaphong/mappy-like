#ifndef MAPPY_REIMPL_SCENES_HOWTO_SCENE_HPP
#define MAPPY_REIMPL_SCENES_HOWTO_SCENE_HPP

#include "core/input.hpp"
#include "core/scene.hpp"
#include "world/mansion_world.hpp"

#include <string>
#include <vector>

namespace mappy {

// Attract-mode `howto` tutorial scene.
// Acts as a thin director: feeds scripted PlayerInput + tutorial pauses/overlays
// into the shared MansionWorld simulation.
class HowtoScene final : public Scene {
public:
    const char* name() const override { return "howto"; }

    void reset() override;
    double advance(double dt_sec) override;
    bool is_finished() const override { return finished_; }
    void collect_draw_commands(FrameDrawList& out) const override;
    void drain_sfx(std::vector<std::string>& out) override;

private:
    enum class Stage {
        IntroHold,          // Initial pause showing the house and "HOW TO PLAY"
        WalkToLeftShaft,    // Walk left, hop off ledge, and fall down shaft
        TrampolineTextHold, // Freeze and show "JUMP ON TRAMPOLINE"
        LeftTrampBounce,    // Dip, rebound, and bounce onto Floor 0
        LandScoreHold,      // Pause showing "10 PTS."
        PostTrampGap,       // Brief neutral pause before door demonstration
        DoorIntro,          // Show "WHEN HIT BY DOOR" while power door begins flashing
        MeowkyApproach,     // Meowky walks toward normal door
        DoorSlamHold,       // Slam normal door onto Meowky and show "50 PTS."
        PostDoorWalk,       // Mappy walks past the open normal door
        WalkToPowerDoor,    // Camera follows Mappy to the power door
        MicrowaveDemo,      // Open power door, beam sweeps Meowky, show "MICROWAVE"
        Floor1Collect,      // Collect Floor 0 items heading toward the right shaft
        RightShaftBounce,   // Hop, dip, rise, and bounce up onto Floor 1
        Floor2Collect,      // Collect Floor 1 items heading left
        CopyrightHold,      // Final NAMCO copyright & logo hold
    };

    static double stage_duration_sec(Stage s);
    void on_enter_stage(Stage s);
    PlayerInput current_input() const;
    void advance_step(double step_sec);

    MansionWorld world_;
    Stage stage_ = Stage::IntroHold;
    double stage_sec_ = 0.0;
    bool finished_ = false;
    bool power_flash_started_ = false;
    bool microwave_stepped_back_ = false;
    bool floor1_pause_applied_ = false;
    bool items_revealed_ = false;
    std::size_t meowky_idx_ = 0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SCENES_HOWTO_SCENE_HPP
