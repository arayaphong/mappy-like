#include "core/hud.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace mappy {

namespace {

// Bonus lives at 20000 and 70000 (the default bonus-life setting); none after that.
constexpr std::array<int, 2> kBonusLifeScores = {20000, 70000};
constexpr int kMaxFlaggedRound = 49;

}  // namespace

bool add_score(HudState& hud, int points) {
    if (!hud.score_enabled || points <= 0) {
        return false;
    }
    hud.score_1up += points;
    hud.stale_score = -1;
    if (hud.score_1up > hud.high_score) {
        hud.high_score = hud.score_1up;
    }
    const auto given = static_cast<std::size_t>(std::max(0, hud.bonus_lives_given));
    if (given < kBonusLifeScores.size() && hud.score_1up >= kBonusLifeScores[given]) {
        ++hud.bonus_lives_given;
        ++hud.reserve_lives;
        hud.stale_badges = -1;
        return true;
    }
    return false;
}

int bonus_life_line_count() {
    return static_cast<int>(kBonusLifeScores.size());
}

std::string bonus_life_line(int index) {
    static constexpr std::array<const char*, 2> kOrdinals = {"1ST", "2ND"};
    if (index < 0 || index >= bonus_life_line_count()) {
        return {};
    }
    const int thousands = kBonusLifeScores[static_cast<std::size_t>(index)] / 1000;
    std::string text = std::string(kOrdinals[static_cast<std::size_t>(index)]) + " BONUS FOR ";
    text += (thousands >= 100) ? '1' : ' ';
    text += static_cast<char>('0' + (thousands / 10) % 10);
    text += static_cast<char>('0' + thousands % 10);
    text += "000 PTS.";
    return text;
}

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
        (static_cast<double>(col) + kStageTextOffsetCells) / kGridCols,
        static_cast<double>(row) / kGridRows,
        color,
    });
}

namespace {
HudState g_attract_hud;
}  // namespace

const HudState& attract_hud() {
    return g_attract_hud;
}

void set_attract_score(int score) {
    g_attract_hud.score_1up = std::max(0, score);
}

void take_same_frame_tiles(FrameDrawList& shown, const FrameDrawList& after, bool score_row) {
    auto take_row = [&shown, &after](double row_y) {
        auto in_row = [row_y](const TextDrawCmd& t) { return std::abs(t.rel_y - row_y) < 1e-9; };
        shown.fg_texts.erase(std::remove_if(shown.fg_texts.begin(), shown.fg_texts.end(), in_row),
                             shown.fg_texts.end());
        for (const TextDrawCmd& t : after.fg_texts) {
            if (in_row(t)) {
                shown.fg_texts.push_back(t);
            }
        }
    };
    std::vector<double> rows;
    if (score_row) {
        rows.push_back(1.0 / kGridRows);
    }
    for (const TextDrawCmd& t : shown.fg_texts) {
        if (t.same_frame && std::find(rows.begin(), rows.end(), t.rel_y) == rows.end()) {
            rows.push_back(t.rel_y);
        }
    }
    for (double row_y : rows) {
        take_row(row_y);
    }
    if (shown.bg_trampolines.size() == after.bg_trampolines.size()) {
        for (std::size_t i = 0; i < shown.bg_trampolines.size(); ++i) {
            shown.bg_trampolines[i].dip = after.bg_trampolines[i].dip;
            shown.bg_trampolines[i].torn = after.bg_trampolines[i].torn;
            shown.bg_trampolines[i].color = after.bg_trampolines[i].color;
        }
    }
    // Same-frame tiles (the trap floors): the picture after the step, where the shown frame puts it.
    {
        std::vector<ImageDrawCmd*> shown_tiles;
        std::vector<const ImageDrawCmd*> after_tiles;
        for (ImageDrawCmd& img : shown.bg_images) {
            if (img.same_frame) {
                shown_tiles.push_back(&img);
            }
        }
        for (const ImageDrawCmd& img : after.bg_images) {
            if (img.same_frame) {
                after_tiles.push_back(&img);
            }
        }
        if (shown_tiles.size() == after_tiles.size()) {
            for (std::size_t i = 0; i < shown_tiles.size(); ++i) {
                if (shown_tiles[i]->image == after_tiles[i]->image) {
                    shown_tiles[i]->frame_index = after_tiles[i]->frame_index;
                }
            }
        } else if (!after.bg_images.empty()) {
            // A same-frame tile disappeared (e.g. a trap floor closed back into plain beam):
            // keep only the ones still present after the step, updating their frame.
            shown.bg_images.erase(
                std::remove_if(shown.bg_images.begin(), shown.bg_images.end(),
                               [&after_tiles](ImageDrawCmd& img) {
                                   if (!img.same_frame) {
                                       return false;
                                   }
                                   for (const ImageDrawCmd* a : after_tiles) {
                                       if (a->image == img.image && std::abs(a->rel_y - img.rel_y) < 1e-6 &&
                                           std::abs(a->rel_x - img.rel_x) < 0.05) {
                                           img.frame_index = a->frame_index;
                                           return false;
                                       }
                                   }
                                   return true;
                               }),
                shown.bg_images.end());
        }
    }
    for (const DoorDrawCmd& d : after.bg_doors) {
        if (!d.same_frame) {
            continue;
        }
        // The same door, found by its place in the house: the scroll may have moved this step,
        // and the picture stays where the shown frame puts it.
        for (DoorDrawCmd& s : shown.bg_doors) {
            if (std::abs(s.wx - d.wx) < 1e-9 && std::abs(s.rel_y - d.rel_y) < 1e-9) {
                const double shown_rel_x = s.rel_x;
                s = d;
                s.rel_x = shown_rel_x;
            }
        }
    }
}

void emit_hud(FrameDrawList& out, const HudState& hud) {
    if (hud.show_1up_label) {
        put_grid_text(out.fg_texts, 3, 0, colors::kRed, "1UP   HIGH SCORE");
    } else {
        put_grid_text(out.fg_texts, 9, 0, colors::kRed, "HIGH SCORE");
    }

    const int shown_score = (hud.stale_score >= 0) ? hud.stale_score : hud.score_1up;
    if (shown_score == 0 && hud.high_score == 20000) {
        put_grid_text(out.fg_texts, 5, 1, colors::kCream, "00     20000");
    } else {
        const std::string p1 = (shown_score == 0) ? "00" : std::to_string(shown_score);
        const std::string hi = std::to_string(hud.high_score);
        const int p1_col = std::max(0, 7 - static_cast<int>(p1.size()));
        const int hi_col = std::max(8, 17 - static_cast<int>(hi.size()));
        put_grid_text(out.fg_texts, p1_col, 1, colors::kCream, p1);
        put_grid_text(out.fg_texts, hi_col, 1, colors::kCream, hi);
    }

    if (hud.show_lives) {
        const int lives = (hud.stale_badges >= 0) ? hud.stale_badges : hud.reserve_lives;
        const int badge_count = std::clamp(lives, 0, 5);
        for (int i = 0; i < badge_count; ++i) {
            ImageDrawCmd badge;
            badge.image = "ui/life_badge";
            badge.rel_x = (static_cast<double>(i) * 16.0) / kRefW;
            badge.rel_y = 272.0 / kRefH;
            out.hud_images.push_back(std::move(badge));
        }
    } else if (hud.show_credit_line) {
        put_grid_text(out.fg_texts, 2, 35, colors::kYellow, "CREDIT " + std::to_string(hud.credits));
        out.fg_texts.back().same_frame = hud.credit_same_frame;
    }

    if (hud.round_number > 0) {
        // From round 50 on the flags are not redrawn: they stay as for round 49.
        const int shown_round = std::min(hud.round_number, kMaxFlaggedRound);
        double right_x = 224.0;
        const int tens = shown_round / 10;
        for (int i = 0; i < tens; ++i) {
            right_x -= 16.0;
            if (right_x < 0.0) {
                break;
            }
            ImageDrawCmd ten;
            ten.image = "ui/round_ten";
            ten.rel_x = right_x / kRefW;
            ten.rel_y = 272.0 / kRefH;
            out.hud_images.push_back(std::move(ten));
        }
        if ((shown_round % 10) >= 5 && right_x >= 16.0) {
            right_x -= 16.0;
            ImageDrawCmd five;
            five.image = "ui/round_five";
            five.rel_x = right_x / kRefW;
            five.rel_y = 272.0 / kRefH;
            out.hud_images.push_back(std::move(five));
        }
        const int unit_roses = shown_round % 5;
        for (int i = 0; i < unit_roses && right_x >= 8.0; ++i) {
            right_x -= 8.0;
            ImageDrawCmd rose;
            rose.image = "ui/round_rose";
            rose.rel_x = right_x / kRefW;
            rose.rel_y = 272.0 / kRefH;
            out.hud_images.push_back(std::move(rose));
        }
    }
}

}  // namespace mappy
