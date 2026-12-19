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

// Puts a finished game's score into the table: at or above the fifth score it goes in, above
// every entry it is not below, with the round and blank initials ("..."). Returns its rank (0-4),
// or -1 when the score is below the table.
int insert_high_score(std::array<HighScoreEntry, 5>& entries, int score, int round);

// The TOP 5 board (blue-roof mansion, headings, the five rows) shifted right by dx pixels.
// row_colors gives each row's colour; skip_name_row's initials are left for the caller to draw.
void emit_top5_board(FrameDrawList& out, const std::array<HighScoreEntry, 5>& entries, double dx,
                     const RgbColor (&row_colors)[5], int skip_name_row = -1);

// High-score table attract scene (`top5`):
//   - Blank pause (with persistent HUD + Round 1 rose flag)
//   - Smooth horizontal scroll-in of compact blue-roof mansion containing the TOP 5 table
//   - Row-by-row green/blue blink reveal turning each row permanently yellow
//   - Brief hold, smooth horizontal scroll-out, and final blank pause before attract loop restart
class Top5Scene final : public Scene {
public:
    explicit Top5Scene(std::array<HighScoreEntry, 5> entries = default_top5_entries());

    const char* name() const override { return "top5"; }
    void set_entries(const std::array<HighScoreEntry, 5>& entries) { entries_ = entries; }
    // The high score at the top is a value of its own, not the table's first row.
    void set_high_score(int high_score) { high_score_ = high_score; }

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
    int high_score_ = 20000;
    Phase phase_ = Phase::PreScrollHold;
    double scroll_offset_px_ = 236.0;
    double hold_rem_sec_ = 0.0;
    int active_row_ = 0;
    double row_elapsed_sec_ = 0.0;
    bool finished_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SCENES_TOP5_SCENE_HPP
