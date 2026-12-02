#ifndef MAPPY_REIMPL_SCENES_HOWTO_SCENE_HPP
#define MAPPY_REIMPL_SCENES_HOWTO_SCENE_HPP

#include "core/input.hpp"
#include "core/scene.hpp"
#include "world/mansion_world.hpp"

#include <string>
#include <vector>

namespace mappy {

// Attract-mode `howto` tutorial scene (master idle frames 1974-3631).
// Acts as a thin director: feeds scripted PlayerInput + tutorial pauses/overlays
// into the shared Option-B MansionWorld simulation.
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
        IntroHold,          // 1974..2036 (63f)
        WalkToLeftShaft,    // 2037..2101 (65f): walk left + hop + fall
        TrampolineTextHold, // 2102..2148 (47f): freeze on "JUMP ON TRAMPOLINE"
        LeftTrampBounce,    // 2149..2177 (29f): dip + rise + bounce to floor 0
        LandScoreHold,      // 2178..2268 (91f): "10 PTS."
        PostTrampGap,       // 2269..2299 (31f)
        DoorIntro,          // 2300..2331 (32f): "WHEN HIT BY DOOR", flash starts at 2301
        MeowkyApproach,     // 2332..2389 (58f): Meowky walks toward normal door
        DoorSlamHold,       // 2390..2491 (102f): door slam (2390..2400) + "50 PTS." (2401..2491)
        PostDoorWalk,       // 2492..2567 (76f): Mappy walks past open normal door
        WalkToPowerDoor,    // 2568..2605 (38f): camera follows Mappy to power door
        MicrowaveDemo,      // 2606..2872 (267f): open power door, beam sweeps Meowky, "MICROWAVE"
        Floor1Collect,      // 2873..3143 (271f): collect floor 0 items toward right shaft
        RightShaftBounce,   // 3144..3213 (70f): hop + dip + rise + bounce to floor 1
        Floor2Collect,      // 3214..3450 (237f): collect floor 1 items leftward
        CopyrightHold,      // 3451..3631 (181f): NAMCO copyright & logo
    };

    static int stage_duration_frames(Stage s);
    void on_enter_stage(Stage s);
    PlayerInput current_input() const;
    void advance_single_step(double step_frames);

    MansionWorld world_;
    Stage stage_ = Stage::IntroHold;
    double stage_frames_ = 0.0;
    bool finished_ = false;
    bool power_flash_started_ = false;
    bool microwave_stepped_back_ = false;
    bool floor1_pause_applied_ = false;
    bool items_revealed_ = false;
    std::size_t meowky_idx_ = 0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SCENES_HOWTO_SCENE_HPP
