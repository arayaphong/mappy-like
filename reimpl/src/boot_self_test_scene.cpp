#include "boot_self_test_scene.hpp"

#include <algorithm>
#include <array>

namespace mappy {

namespace {

constexpr double kTimeEpsilon = 1e-9;
constexpr double kVBlankSec = 0.0165;  // 25,344 / 1,536,000 s

// Portrait character grid: 28 columns x 36 rows (reference 224x288 px).
constexpr double kGridCols = 28.0;
constexpr double kGridRows = 36.0;

// Neutral arcade scroll register ($1389 = $FF = -1 px = -1/8 cell on center rows 2..33).
constexpr double kNeutralStageScrollCells = -0.125;

// Master palette colors used by the boot and HUD text groups:
constexpr RgbColor kCream{0xFF, 0xDE, 0xAE};   // palette group 9  (0xFFFFDEAE)
constexpr RgbColor kRed{0xDE, 0x00, 0x00};     // palette group 3  (0xFFDE0000)
constexpr RgbColor kYellow{0xDE, 0xDE, 0x00};  // palette group 2  (0xFFDEDE00)

// Duration of each distinct screen across frames 747..801 (total = 55 * 0.0165s):
constexpr std::array<double, 8> kPhaseHoldSec = {
    22 * kVBlankSec,  // 747-768: RAM OK, ROM
    4 * kVBlankSec,   // 769-772: RAM OK, ROM OK
    2 * kVBlankSec,   // 773-774: RAM OK, ROM OK, I/O
    4 * kVBlankSec,   // 775-778: RAM OK, ROM OK, I/O OK
    1 * kVBlankSec,   // 779:     DIP switch labels
    2 * kVBlankSec,   // 780-781: DIP switch values
    7 * kVBlankSec,   // 782-788: SCROLL 00
    13 * kVBlankSec,  // 789-801: Score header + CREDIT 0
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
            put_stage_text(out, 2, 2, kCream, "RAM OK");
            put_stage_text(out, 2, 4, kCream, "ROM");
            break;

        case 1:  // 769-772
            put_stage_text(out, 2, 2, kCream, "RAM OK");
            put_stage_text(out, 2, 4, kCream, "ROM OK");
            break;

        case 2:  // 773-774
            put_stage_text(out, 2, 2, kCream, "RAM OK");
            put_stage_text(out, 2, 4, kCream, "ROM OK");
            put_stage_text(out, 2, 6, kCream, "I/O");
            break;

        case 3:  // 775-778
            put_stage_text(out, 2, 2, kCream, "RAM OK");
            put_stage_text(out, 2, 4, kCream, "ROM OK");
            put_stage_text(out, 2, 6, kCream, "I/O OK");
            break;

        case 4:  // 779
            put_hud_text(out, 2, 0, kCream, "SCROLL");
            put_stage_text(out, 2, 2, kCream, "RAM OK");
            put_stage_text(out, 2, 4, kCream, "ROM OK");
            put_stage_text(out, 2, 6, kCream, "I/O OK");
            put_stage_text(out, 4, 11, kCream, "COIN    CREDIT");
            put_stage_text(out, 4, 13, kCream, "COIN    CREDIT");
            put_stage_text(out, 2, 15, kCream, "RANK");
            put_stage_text(out, 2, 17, kCream, "MAPPY");
            put_stage_text(out, 2, 19, kCream, "SOUND  00");
            put_stage_text(out, 2, 21, kCream, "ATS");
            put_stage_text(out, 2, 23, kCream, "RND");
            break;

        case 5:  // 780-781
            put_hud_text(out, 2, 0, kCream, "SCROLL 00");
            put_stage_text(out, 2, 2, kCream, "RAM OK");
            put_stage_text(out, 2, 4, kCream, "ROM OK");
            put_stage_text(out, 2, 6, kCream, "I/O OK");
            put_stage_text(out, 2, 8, kCream, "UPRIGHT");
            put_stage_text(out, 2, 11, kCream, "1 COIN  1 CREDIT");
            put_stage_text(out, 2, 13, kCream, "1 COIN  1 CREDIT");
            put_stage_text(out, 2, 15, kCream, "RANK    A");
            put_stage_text(out, 2, 17, kCream, "MAPPY   3");
            put_stage_text(out, 2, 19, kCream, "SOUND  00");
            put_stage_text(out, 2, 21, kCream, "ATS    ON");
            put_stage_text(out, 2, 23, kCream, "RND   OFF");
            put_stage_text(out, 2, 26, kCream, "1ST BONUS FOR  20000 PTS.");
            put_stage_text(out, 2, 28, kCream, "2ND BONUS FOR  70000 PTS.");
            break;

        case 6:  // 782-788
            put_hud_text(out, 2, 0, kCream, "SCROLL 00");
            break;

        case 7:  // 789-801 (and held afterward if last scene)
        default:
            put_hud_text(out, 3, 0, kRed, "1UP   HIGH SCORE");
            put_hud_text(out, 5, 1, kCream, "00     20000");
            put_hud_text(out, 2, 35, kYellow, "CREDIT 0");
            break;
    }
}

}  // namespace mappy
