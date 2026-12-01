#include "title_scene.hpp"

#include <algorithm>
#include <array>

namespace mappy {

namespace {

constexpr double kTimeEpsilon = 1e-9;
constexpr double kVBlankSec = 0.0165;  // 25,344 / 1,536,000 s

constexpr double kGridCols = 28.0;
constexpr double kGridRows = 36.0;
constexpr double kNeutralStageScrollCells = -0.125;

constexpr RgbColor kCream{0xFF, 0xDE, 0xAE};     // 0xFFFFDEAE
constexpr RgbColor kRed{0xDE, 0x00, 0x00};       // 0xFFDE0000
constexpr RgbColor kYellow{0xDE, 0xDE, 0x00};    // 0xFFDEDE00
constexpr RgbColor kIceWhite{0xDE, 0xDE, 0xFF};  // 0xFFDEDEFF (group 7)

// Total duration = (32 + 60 + 123) * 0.0165s = 215 frames (802..1016):
constexpr std::array<double, 3> kPhaseHoldSec = {
    32 * kVBlankSec,   // 802-833: NAMCO PRESENTS.
    60 * kVBlankSec,   // 834-893: + MAPPY logo
    123 * kVBlankSec,  // 894-1016: + copyright + red NAMCO logo
};

void put_hud_text(FrameDrawList& out, int col, int row, RgbColor color, const char* text) {
    out.bg_texts.push_back(TextDrawCmd{
        text,
        static_cast<double>(col) / kGridCols,
        static_cast<double>(row) / kGridRows,
        color,
    });
}

void put_stage_text(FrameDrawList& out, int col, int row, RgbColor color, const char* text) {
    out.bg_texts.push_back(TextDrawCmd{
        text,
        (static_cast<double>(col) + kNeutralStageScrollCells) / kGridCols,
        static_cast<double>(row) / kGridRows,
        color,
    });
}

}  // namespace

void TitleScene::reset() {
    phase_ = 0;
    phase_elapsed_sec_ = 0.0;
    finished_ = false;
}

double TitleScene::advance(double dt_sec) {
    if (dt_sec <= 0.0 || finished_) {
        return std::max(0.0, dt_sec);
    }

    phase_elapsed_sec_ += dt_sec;
    while (phase_ < kPhaseHoldSec.size()
           && phase_elapsed_sec_ + kTimeEpsilon >= kPhaseHoldSec[phase_]) {
        phase_elapsed_sec_ -= kPhaseHoldSec[phase_];
        ++phase_;
    }

    if (phase_ >= kPhaseHoldSec.size()) {
        finished_ = true;
        phase_ = kPhaseHoldSec.size() - 1;  // hold complete title screen if last scene
        return std::max(0.0, phase_elapsed_sec_);
    }
    return 0.0;
}

void TitleScene::collect_draw_commands(FrameDrawList& out) const {
    // Persistent top/bottom HUD:
    put_hud_text(out, 3, 0, kRed, "1UP   HIGH SCORE");
    put_hud_text(out, 5, 1, kCream, "00     20000");
    put_hud_text(out, 2, 35, kYellow, "CREDIT 0");

    // Step 1 (802+): "NAMCO PRESENTS."
    put_stage_text(out, 7, 5, kIceWhite, "NAMCO PRESENTS.");

    // Step 2 (834+): Full assembled MAPPY logo (176x48 RGBA in sprites/mappy_logo.png)
    if (phase_ >= 1) {
        ImageDrawCmd logo;
        logo.image = "mappy_logo";
        logo.rel_x = (3.0 + 0.125) / kGridCols;
        logo.rel_y = 8.0 / kGridRows;
        out.sprites.push_back(std::move(logo));
    }

    // Step 3 (894+): Copyright lines + full assembled red NAMCO mark (sprites/namco_logo.png)
    if (phase_ >= 2) {
        put_stage_text(out, 8, 24, kIceWhite, "\xC2\xA9 1983 NAMCO");
        put_stage_text(out, 5, 26, kIceWhite, "ALL RIGHTS RESERVED");

        ImageDrawCmd namco;
        namco.image = "namco_logo";
        namco.rel_x = (11.0 + kNeutralStageScrollCells) / kGridCols;
        namco.rel_y = 30.0 / kGridRows;
        out.sprites.push_back(std::move(namco));
    }
}

}  // namespace mappy
