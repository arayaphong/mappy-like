#include "scenes/title_scene.hpp"

#include "core/constants.hpp"
#include "core/hud.hpp"

#include <algorithm>
#include <array>

namespace mappy {

namespace {

using colors::kIceWhite;

// Phase durations (total = 3.5475 s):
constexpr std::array<double, 3> kPhaseHoldSec = {
    32 * kSimStepSec,   // Phase 0: NAMCO PRESENTS.
    60 * kSimStepSec,   // Phase 1: + MAPPY logo
    123 * kSimStepSec,  // Phase 2: + copyright + red NAMCO logo
};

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
    HudState hud;
    hud.score_1up = last_score_;
    emit_hud(out, hud);

    // Step 1: "NAMCO PRESENTS."
    put_stage_text(out.bg_texts, 7, 5, kIceWhite, "NAMCO PRESENTS.");

    // Step 2: Full assembled MAPPY logo (176x48 RGBA in ui/mappy_logo.png)
    if (phase_ >= 1) {
        ImageDrawCmd logo;
        logo.image = "ui/mappy_logo";
        logo.rel_x = (3.0 + 0.125) / kGridCols;
        logo.rel_y = 8.0 / kGridRows;
        out.sprites.push_back(std::move(logo));
    }

    // Step 3: Copyright lines + full assembled red NAMCO mark (ui/namco_logo.png)
    if (phase_ >= 2) {
        put_stage_text(out.bg_texts, 8, 24, kIceWhite, "\xC2\xA9 1983 NAMCO");
        put_stage_text(out.bg_texts, 5, 26, kIceWhite, "ALL RIGHTS RESERVED");

        ImageDrawCmd namco;
        namco.image = "ui/namco_logo";
        namco.rel_x = (11.0 + kStageTextOffsetCells) / kGridCols;
        namco.rel_y = 30.0 / kGridRows;
        out.sprites.push_back(std::move(namco));
    }
}

}  // namespace mappy
