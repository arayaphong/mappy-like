#include "core/hud.hpp"

#include <algorithm>

namespace mappy {

void put_grid_text(std::vector<TextDrawCmd>& dst,
                   int col,
                   int row,
                   RgbColor color,
                   const std::string& text) {
    dst.push_back(TextDrawCmd{
        text,
        static_cast<double>(col) / kGridCols,
        static_cast<double>(row) / kGridRows,
        color,
    });
}

void put_stage_text(std::vector<TextDrawCmd>& dst,
                    int col,
                    int row,
                    RgbColor color,
                    const std::string& text) {
    dst.push_back(TextDrawCmd{
        text,
        (static_cast<double>(col) + kNeutralStageScrollCells) / kGridCols,
        static_cast<double>(row) / kGridRows,
        color,
    });
}

void emit_hud(FrameDrawList& out, const HudState& hud) {
    put_grid_text(out.fg_texts, 3, 0, colors::kRed, "1UP   HIGH SCORE");

    if (hud.score_1up == 0 && hud.high_score == 20000) {
        put_grid_text(out.fg_texts, 5, 1, colors::kCream, "00     20000");
    } else {
        const std::string p1 = (hud.score_1up == 0) ? "00" : std::to_string(hud.score_1up);
        const std::string hi = std::to_string(hud.high_score);
        const int p1_col = std::max(0, 7 - static_cast<int>(p1.size()));
        const int hi_col = std::max(8, 17 - static_cast<int>(hi.size()));
        put_grid_text(out.fg_texts, p1_col, 1, colors::kCream, p1);
        put_grid_text(out.fg_texts, hi_col, 1, colors::kCream, hi);
    }

    put_grid_text(out.fg_texts, 2, 35, colors::kYellow, "CREDIT " + std::to_string(hud.credits));

    if (hud.round_number > 0) {
        const int unit_roses = hud.round_number % 5;
        for (int i = 0; i < unit_roses; ++i) {
            ImageDrawCmd rose;
            rose.image = "ui/round_rose";
            rose.rel_x = (216.0 - static_cast<double>(i) * 8.0) / kRefW;
            rose.rel_y = 272.0 / kRefH;
            out.fg_images.push_back(std::move(rose));
        }
    }
}

}  // namespace mappy
