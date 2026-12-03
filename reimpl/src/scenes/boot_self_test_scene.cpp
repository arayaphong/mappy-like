#include "scenes/boot_self_test_scene.hpp"

#include "core/constants.hpp"
#include "core/hud.hpp"

#include <algorithm>
#include <array>

namespace mappy {

namespace {

using colors::kCream;

// Duration of each distinct screen across frames 747..801 (total = 55 * 0.0165s):
constexpr std::array<double, 8> kPhaseHoldSec = {
    22 * kSimStepSec,  // 747-768: RAM OK, ROM
    4 * kSimStepSec,   // 769-772: RAM OK, ROM OK
    2 * kSimStepSec,   // 773-774: RAM OK, ROM OK, I/O
    4 * kSimStepSec,   // 775-778: RAM OK, ROM OK, I/O OK
    1 * kSimStepSec,   // 779:     DIP switch labels
    2 * kSimStepSec,   // 780-781: DIP switch values
    7 * kSimStepSec,   // 782-788: SCROLL 00
    13 * kSimStepSec,  // 789-801: Score header + CREDIT 0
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
        case 0:  // 747-768
            put_stage(out, 2, 2, kCream, "RAM OK");
            put_stage(out, 2, 4, kCream, "ROM");
            break;

        case 1:  // 769-772
            put_stage(out, 2, 2, kCream, "RAM OK");
            put_stage(out, 2, 4, kCream, "ROM OK");
            break;

        case 2:  // 773-774
            put_stage(out, 2, 2, kCream, "RAM OK");
            put_stage(out, 2, 4, kCream, "ROM OK");
            put_stage(out, 2, 6, kCream, "I/O");
            break;

        case 3:  // 775-778
            put_stage(out, 2, 2, kCream, "RAM OK");
            put_stage(out, 2, 4, kCream, "ROM OK");
            put_stage(out, 2, 6, kCream, "I/O OK");
            break;

        case 4:  // 779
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

        case 5:  // 780-781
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
            put_stage(out, 2, 26, kCream, "1ST BONUS FOR  20000 PTS.");
            put_stage(out, 2, 28, kCream, "2ND BONUS FOR  70000 PTS.");
            break;

        case 6:  // 782-788
            put_scroll_header(out, "SCROLL 00");
            break;

        case 7:  // 789-801 (and held afterward if last scene)
        default:
            emit_hud(out);
            break;
    }
}

}  // namespace mappy
