#include "scenes/top5_scene.hpp"

#include "core/constants.hpp"
#include "core/hud.hpp"

#include <algorithm>
#include <cmath>
#include <utility>

namespace mappy {

namespace {

constexpr double kScrollStartPx = 236.0;
constexpr double kScrollSpeedPxPerSec = 2.0 / kSimStepSec;
constexpr double kPreScrollHoldSec = 32.0 * kSimStepSec;
constexpr double kRowHighlightSec = 75.0 * kSimStepSec;
// Row 0 displays 1 step earlier as it settles from scroll, giving 8 white + 66 blink steps
// (vs 9 white + 66 blink steps on rows 1..4).
constexpr double kRow0InitialElapsedSec = 1.0 * kSimStepSec;
constexpr double kPostHighlightHoldSec = 62.0 * kSimStepSec;
constexpr double kPostScrollHoldSec = 73.0 * kSimStepSec;
// The glimpse after the demo: the board where the demo's view puts it, first three rows written.
constexpr double kAfterDemoGlimpseSec = 1.0 * kSimStepSec;
constexpr double kAfterDemoBoardDx = 116.0;
constexpr int kAfterDemoRowsDrawn = 3;

bool advance_hold(double& hold_rem, double& dt) {
    if (dt + kTimeEpsilon >= hold_rem) {
        dt = std::max(0.0, dt - hold_rem);
        hold_rem = 0.0;
        return true;
    }
    hold_rem -= dt;
    dt = 0.0;
    return false;
}

bool advance_toward(double& val, double target, double speed, double& dt) {
    const double dist = target - val;
    const double abs_dist = std::abs(dist);
    if (abs_dist <= kTimeEpsilon) {
        val = target;
        return true;
    }
    const double step = speed * dt;
    if (step + 1e-12 >= abs_dist) {
        const double used = abs_dist / speed;
        val = target;
        dt = std::max(0.0, dt - used);
        return true;
    }
    val += (dist > 0.0 ? step : -step);
    dt = 0.0;
    return false;
}

}  // namespace

std::array<HighScoreEntry, 5> default_top5_entries() {
    return {{
        {20000, 3, "BEH"},
        {19870, 3, "UHO"},
        {17560, 2, "HOY"},
        {12130, 2, "DAP"},
        {10320, 1, "PYA"},
    }};
}

Top5Scene::Top5Scene(std::array<HighScoreEntry, 5> entries)
    : entries_(std::move(entries)) {
    reset();
}

void Top5Scene::reset() {
    phase_ = after_demo_ ? Phase::AfterDemoGlimpse : Phase::PreScrollHold;
    scroll_offset_px_ = kScrollStartPx;
    hold_rem_sec_ = after_demo_ ? kAfterDemoGlimpseSec : kPreScrollHoldSec;
    active_row_ = 0;
    row_elapsed_sec_ = kRow0InitialElapsedSec;
    finished_ = false;
}

double Top5Scene::advance(double dt_sec) {
    if (dt_sec <= 0.0 || finished_) {
        return std::max(0.0, dt_sec);
    }

    double dt = dt_sec;
    while (dt > kTimeEpsilon && !finished_) {
        switch (phase_) {
            case Phase::AfterDemoGlimpse:
                if (advance_hold(hold_rem_sec_, dt)) {
                    phase_ = Phase::PreScrollHold;
                    hold_rem_sec_ = kPreScrollHoldSec;
                }
                break;

            case Phase::PreScrollHold:
                if (advance_hold(hold_rem_sec_, dt)) {
                    scroll_offset_px_ = kScrollStartPx;
                    phase_ = Phase::ScrollIn;
                }
                break;

            case Phase::ScrollIn:
                if (advance_toward(scroll_offset_px_, 0.0, kScrollSpeedPxPerSec, dt)) {
                    phase_ = Phase::HighlightRows;
                    active_row_ = 0;
                    row_elapsed_sec_ = kRow0InitialElapsedSec;
                }
                break;

            case Phase::HighlightRows:
                if (advance_toward(row_elapsed_sec_, kRowHighlightSec, 1.0, dt)) {
                    ++active_row_;
                    if (active_row_ >= static_cast<int>(entries_.size())) {
                        phase_ = Phase::PostHighlightHold;
                        hold_rem_sec_ = kPostHighlightHoldSec;
                    } else {
                        row_elapsed_sec_ = 0.0;
                    }
                }
                break;

            case Phase::PostHighlightHold:
                if (advance_hold(hold_rem_sec_, dt)) {
                    scroll_offset_px_ = 0.0;
                    phase_ = Phase::ScrollOut;
                }
                break;

            case Phase::ScrollOut:
                if (advance_toward(scroll_offset_px_, kScrollStartPx, kScrollSpeedPxPerSec, dt)) {
                    phase_ = Phase::PostScrollHold;
                    hold_rem_sec_ = kPostScrollHoldSec;
                }
                break;

            case Phase::PostScrollHold:
                if (advance_hold(hold_rem_sec_, dt)) {
                    finished_ = true;
                    return dt;
                }
                break;
        }
    }
    return 0.0;
}

RgbColor Top5Scene::entry_color(int idx) const {
    if (phase_ == Phase::AfterDemoGlimpse || phase_ == Phase::PreScrollHold || phase_ == Phase::ScrollIn) {
        return colors::kIceWhite;
    }
    if (phase_ != Phase::HighlightRows) {
        return colors::kYellow;
    }
    if (idx < active_row_) {
        return colors::kYellow;
    }
    if (idx > active_row_) {
        return colors::kIceWhite;
    }
    const int k = static_cast<int>(std::floor(row_elapsed_sec_ / kSimStepSec + 1e-6));
    if (k < 9) {
        return colors::kIceWhite;
    }
    const int m = (k - 9) % 16;
    if (m < 7 && (m % 2 == 0)) {
        return colors::kGreen;
    }
    return colors::kBlue;
}

void Top5Scene::collect_draw_commands(FrameDrawList& out) const {
    out.clear();

    HudState hud;
    hud.high_score = std::max(20000, entries_[0].score);
    hud.round_number = 1;
    emit_hud(out, hud);

    if (phase_ == Phase::PreScrollHold || phase_ == Phase::PostScrollHold) {
        return;
    }

    RgbColor colors_by_row[5];
    if (phase_ == Phase::AfterDemoGlimpse) {
        for (RgbColor& c : colors_by_row) {
            c = colors::kIceWhite;
        }
        emit_top5_board(out, entries_, kAfterDemoBoardDx, colors_by_row, -1, kAfterDemoRowsDrawn);
        return;
    }
    for (int i = 0; i < 5; ++i) {
        colors_by_row[i] = entry_color(i);
    }
    emit_top5_board(out, entries_, scroll_offset_px_, colors_by_row);
}

int insert_high_score(std::array<HighScoreEntry, 5>& entries, int score, int round) {
    if (score < entries[4].score) {
        return -1;
    }
    int rank = 4;
    while (rank > 0 && score >= entries[rank - 1].score) {
        entries[rank] = entries[rank - 1];
        --rank;
    }
    entries[rank] = HighScoreEntry{score, round, "..."};
    return rank;
}

void emit_top5_board(FrameDrawList& out, const std::array<HighScoreEntry, 5>& entries, double dx,
                     const RgbColor (&row_colors)[5], int skip_name_row, int rows_drawn) {
    // Compact blue mansion roof (foreground layer, 216x40).
    {
        ImageDrawCmd roof;
        roof.image = "house/top5_roof";
        roof.rel_x = (3.0 + dx) / kRefW;
        roof.rel_y = 24.0 / kRefH;
        out.fg_images.push_back(std::move(roof));
    }

    // Outer left and right walls cropped to uy = 64..255 so the bottom doesn't bleed into foundation bricks.
    {
        ImageDrawCmd left_wall;
        left_wall.image = "house/walls";
        left_wall.frame_index = 0;
        left_wall.frame_w = 8;
        left_wall.src_h = 192;
        left_wall.rel_x = (3.0 + dx) / kRefW;
        left_wall.rel_y = 64.0 / kRefH;
        out.bg_images.push_back(std::move(left_wall));

        ImageDrawCmd right_wall;
        right_wall.image = "house/walls";
        right_wall.frame_index = 1;
        right_wall.frame_w = 8;
        right_wall.src_h = 192;
        right_wall.rel_x = (211.0 + dx) / kRefW;
        right_wall.rel_y = 64.0 / kRefH;
        out.bg_images.push_back(std::move(right_wall));
    }

    // Top horizontal ceiling beam (25 mid segments spanning uy = 64..71, ux = 11..210).
    for (int i = 0; i < 25; ++i) {
        ImageDrawCmd seg;
        seg.image = "house/beam";
        seg.frame_index = 1;
        seg.frame_w = 8;
        seg.rel_x = (11.0 + static_cast<double>(i) * 8.0 + dx) / kRefW;
        seg.rel_y = 64.0 / kRefH;
        out.bg_images.push_back(std::move(seg));
    }

    // Brick foundation (left cap, 216-px lattice body, right cap at uy = 256..271).
    {
        ImageDrawCmd left_cap;
        left_cap.image = "house/foundation_caps";
        left_cap.frame_index = 0;
        left_cap.frame_w = 8;
        left_cap.rel_x = (-5.0 + dx) / kRefW;
        left_cap.rel_y = 256.0 / kRefH;
        out.bg_images.push_back(std::move(left_cap));

        ImageDrawCmd body;
        body.image = "house/foundation";
        body.frame_index = 0;
        body.frame_w = 216;
        body.rel_x = (3.0 + dx) / kRefW;
        body.rel_y = 256.0 / kRefH;
        out.bg_images.push_back(std::move(body));

        ImageDrawCmd right_cap;
        right_cap.image = "house/foundation_caps";
        right_cap.frame_index = 1;
        right_cap.frame_w = 8;
        right_cap.rel_x = (219.0 + dx) / kRefW;
        right_cap.rel_y = 256.0 / kRefH;
        out.bg_images.push_back(std::move(right_cap));
    }

    auto put_top5_text = [&](int col, int row, RgbColor color, const std::string& text) {
        out.bg_texts.push_back(TextDrawCmd{
            text,
            (3.0 + static_cast<double>(col) * 8.0 + dx) / kRefW,
            (static_cast<double>(row) * 8.0) / kRefH,
            color,
        });
    };

    put_top5_text(8, 12, colors::kRed, "\xE2\x94\x80\xE2\x94\x80 TOP 5 \xE2\x94\x80\xE2\x94\x80");
    put_top5_text(7, 15, colors::kCream, "SCORE  RND  NAME");

    const int rows = std::min(rows_drawn, static_cast<int>(entries.size()));
    for (int i = 0; i < rows; ++i) {
        const int row = 17 + i * 3;
        const RgbColor col = row_colors[i];
        const std::string score_str = std::to_string(entries[i].score);
        const std::string rnd_str = std::to_string(entries[i].round);

        put_top5_text(3, row, col, std::to_string(i + 1));
        put_top5_text(std::max(4, 12 - static_cast<int>(score_str.size())), row, col, score_str);
        put_top5_text(std::max(13, 17 - static_cast<int>(rnd_str.size())), row, col, rnd_str);
        if (i != skip_name_row) {
            put_top5_text(20, row, col, entries[i].name);
        }
    }
}

}  // namespace mappy
