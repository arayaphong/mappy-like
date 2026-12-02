#ifndef MAPPY_REIMPL_SCENES_TOP5_SCENE_HPP
#define MAPPY_REIMPL_SCENES_TOP5_SCENE_HPP

#include "core/scene.hpp"

#include <array>
#include <string>

namespace mappy {

struct HighScoreEntry {
    int score = 0;
    int round = 1;
    std::string name;
};

std::array<HighScoreEntry, 5> default_top5_entries();

// Reproduces the arcade `TOP 5` high-score table attract segment (Master frames 5,535-6,311):
//   - Blank pause (with persistent HUD + Round 1 rose flag)
//   - Smooth horizontal scroll-in of compact blue-roof mansion containing the TOP 5 table
//   - Row-by-row green/blue blink reveal turning each row permanently yellow
//   - Brief hold, smooth horizontal scroll-out, and final blank pause before attract loop restart
class Top5Scene final : public Scene {
public:
    explicit Top5Scene(std::array<HighScoreEntry, 5> entries = default_top5_entries());

    const char* name() const override { return "top5"; }

    void reset() override;
    double advance(double dt_sec) override;
    bool is_finished() const override { return finished_; }
    void collect_draw_commands(FrameDrawList& out) const override;

private:
    enum class Phase {
        PreScrollHold,
        ScrollIn,
        HighlightRows,
        PostHighlightHold,
        ScrollOut,
        PostScrollHold,
    };

    RgbColor entry_color(int idx) const;

    std::array<HighScoreEntry, 5> entries_;
    Phase phase_ = Phase::PreScrollHold;
    double scroll_offset_px_ = 236.0;
    double hold_rem_sec_ = 0.0;
    int active_row_ = 0;
    double row_elapsed_sec_ = 0.0;
    bool finished_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SCENES_TOP5_SCENE_HPP
