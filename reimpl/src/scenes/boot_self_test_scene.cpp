#include "scenes/boot_self_test_scene.hpp"

#include "core/constants.hpp"
#include "core/hud.hpp"

#include <algorithm>
#include <array>

namespace mappy {

namespace {

using colors::kCream;

// Duration of each distinct screen phase (total = 55 * kSimStepSec):
constexpr std::array<double, 8> kPhaseHoldSec = {
    22 * kSimStepSec,  // Phase 0: check line 1 + line 2 label
    4 * kSimStepSec,   // Phase 1: line 2 OK
    2 * kSimStepSec,   // Phase 2: I/O label
    4 * kSimStepSec,   // Phase 3: I/O OK
    1 * kSimStepSec,   // Phase 4: configuration labels
    2 * kSimStepSec,   // Phase 5: configuration values
    7 * kSimStepSec,   // Phase 6: SCROLL 00
    13 * kSimStepSec,  // Phase 7: score header + CREDIT 0
};

void put_stage(FrameDrawList& out, int col, int row, RgbColor color, const char* text) {
    put_stage_text(out.bg_texts, col, row, color, text);
}

void put_scroll_header(FrameDrawList& out, const char* text) {
    put_grid_text(out.bg_texts, 2, 0, kCream, text);
}

}  // namespace

void BootSelfTestScene::reset() {
    phase_ = 0;
    phase_elapsed_sec_ = 0.0;
    finished_ = false;
}

double BootSelfTestScene::advance(double dt_sec) {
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
        phase_ = kPhaseHoldSec.size() - 1;  // hold score header if no successor scene follows
        return std::max(0.0, phase_elapsed_sec_);
    }
    return 0.0;
}

void BootSelfTestScene::collect_draw_commands(FrameDrawList& out) const {
    switch (phase_) {
        case 0:
            put_stage(out, 2, 2, kCream, "RAM OK");
            put_stage(out, 2, 4, kCream, "ROM");
            break;

        case 1:
            put_stage(out, 2, 2, kCream, "RAM OK");
            put_stage(out, 2, 4, kCream, "ROM OK");
            break;

        case 2:
            put_stage(out, 2, 2, kCream, "RAM OK");
            put_stage(out, 2, 4, kCream, "ROM OK");
            put_stage(out, 2, 6, kCream, "I/O");
            break;

        case 3:
            put_stage(out, 2, 2, kCream, "RAM OK");
            put_stage(out, 2, 4, kCream, "ROM OK");
            put_stage(out, 2, 6, kCream, "I/O OK");
            break;

        case 4:
            put_scroll_header(out, "SCROLL");
            put_stage(out, 2, 2, kCream, "RAM OK");
            put_stage(out, 2, 4, kCream, "ROM OK");
            put_stage(out, 2, 6, kCream, "I/O OK");
            put_stage(out, 4, 11, kCream, "COIN    CREDIT");
            put_stage(out, 4, 13, kCream, "COIN    CREDIT");
            put_stage(out, 2, 15, kCream, "RANK");
            put_stage(out, 2, 17, kCream, "MAPPY");
            put_stage(out, 2, 19, kCream, "SOUND  00");
            put_stage(out, 2, 21, kCream, "ATS");
            put_stage(out, 2, 23, kCream, "RND");
            break;

        case 5:
            put_scroll_header(out, "SCROLL 00");
            put_stage(out, 2, 2, kCream, "RAM OK");
            put_stage(out, 2, 4, kCream, "ROM OK");
            put_stage(out, 2, 6, kCream, "I/O OK");
            put_stage(out, 2, 8, kCream, "UPRIGHT");
            put_stage(out, 2, 11, kCream, "1 COIN  1 CREDIT");
            put_stage(out, 2, 13, kCream, "1 COIN  1 CREDIT");
            put_stage(out, 2, 15, kCream, "RANK    A");
            put_stage(out, 2, 17, kCream, "MAPPY   3");
            put_stage(out, 2, 19, kCream, "SOUND  00");
            put_stage(out, 2, 21, kCream, "ATS    ON");
            put_stage(out, 2, 23, kCream, "RND   OFF");
            for (int i = 0; i < bonus_life_line_count(); ++i) {
                put_stage(out, 2, 26 + 2 * i, kCream, bonus_life_line(i).c_str());
            }
            break;

        case 6:
            put_scroll_header(out, "SCROLL 00");
            break;

        case 7:  // Hold score header afterward if last scene.
        default:
            emit_hud(out);
            break;
    }
}

}  // namespace mappy
