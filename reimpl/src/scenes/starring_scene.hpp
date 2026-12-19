#ifndef MAPPY_REIMPL_STARRING_SCENE_HPP
#define MAPPY_REIMPL_STARRING_SCENE_HPP

#include "core/scene.hpp"

namespace mappy {

// Cast-introduction `starring` attract-mode sequence:
//   1. Smooth horizontal camera scroll from Title screen leftwards to "STARRING"
//   2. MAPPY logo continuously slides down as a curtain revealing Mappy, Goro, and Meowky
//   3. Logo wraps to top, slides into place above the cast, holds ~3.465 s, then
//      clears cast and slides to the howto-house intro position (uy = 80).
class StarringScene final : public Scene {
public:
    const char* name() const override { return "starring"; }
    void set_last_score(int score) { last_score_ = score; }

    void reset() override;
    double advance(double dt_sec) override;
    bool is_finished() const override { return finished_; }
    void collect_draw_commands(FrameDrawList& out) const override;

private:
    enum class Phase {
        ScrollToStarring,
        HoldStarring,
        SlideToMicroPolice,
        HoldMicroPolice,
        SlideToGoro,
        HoldGoro,
        SlideToBoss,
        HoldBoss,
        SlideToMeowky,
        HoldMeowky,
        SlideToNaughty,
        HoldNaughty,
        SlideOffBottom,
        HoldOffBottom,
        SlideFromTop,
        HoldFullCast,
        ClearTextFrame,
        SlideToHowtoPos,
        HoldFinal,
    };

    Phase phase_ = Phase::ScrollToStarring;
    double scroll_rel_x_ = 0.0;
    double logo_rel_y_ = 0.0;
    double hold_rem_sec_ = 0.0;
    int revealed_ = 0;
    bool show_starring_text_ = true;
    bool show_cast_sprites_ = true;
    int last_score_ = 0;
    bool finished_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_STARRING_SCENE_HPP
