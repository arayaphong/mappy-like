#include "scenes/starring_scene.hpp"

#include "core/constants.hpp"
#include "core/hud.hpp"

#include <algorithm>

namespace mappy {

namespace {

using colors::kBlue;
using colors::kCream;
using colors::kGreen;
using colors::kIceWhite;
using colors::kOrange;
using colors::kPink;
using colors::kRed;
using colors::kYellow;

// Continuous motion speeds in normalized screen ratios per second:
// 2 reference pixels per simulation step (~121.21 ref px/s).
constexpr double kScrollSpeedRelX = (2.0 / kRefW) / kSimStepSec;
constexpr double kLogoSpeedRelY = (2.0 / kRefH) / kSimStepSec;

constexpr double kScrollStartRelX = 2.0 / kRefW;
constexpr double kScrollEndRelX = 254.0 / kRefW;

constexpr double kLogoRelX = 25.0 / kRefW;
constexpr double kLogoStartRelY = 64.0 / kRefH;
constexpr double kLogoRevealMappyRelY = 82.0 / kRefH;
constexpr double kLogoMicroPoliceRelY = 120.0 / kRefH;
constexpr double kLogoGoroRelY = 138.0 / kRefH;
constexpr double kLogoBossRelY = 184.0 / kRefH;
constexpr double kLogoMeowkyRelY = 202.0 / kRefH;
constexpr double kLogoNaughtyRelY = 250.0 / kRefH;
constexpr double kLogoOffBottomRelY = 282.0 / kRefH;
constexpr double kLogoWrapTopRelY = -36.0 / kRefH;
constexpr double kLogoCastHeaderRelY = 32.0 / kRefH;
constexpr double kLogoHowtoRelY = 80.0 / kRefH;

void put_scrolled_text(std::vector<TextDrawCmd>& dst,
                       double base_rel_x,
                       int row,
                       double scroll_rel_x,
                       RgbColor color,
                       const char* text) {
    dst.push_back(TextDrawCmd{
        text,
        base_rel_x - scroll_rel_x,
        static_cast<double>(row) / kGridRows,
        color,
    });
}

void put_cast_text(FrameDrawList& out, int ux_px, int row, RgbColor color, const char* text) {
    out.bg_texts.push_back(TextDrawCmd{
        text,
        static_cast<double>(ux_px) / kRefW,
        static_cast<double>(row) / kGridRows,
        color,
    });
}

void put_cast_sprite(FrameDrawList& out, const char* image, int frame_idx, int ux_px, int uy_px) {
    ImageDrawCmd cmd;
    cmd.image = image;
    cmd.frame_index = frame_idx;
    cmd.frame_w = 16;
    cmd.rel_x = static_cast<double>(ux_px) / kRefW;
    cmd.rel_y = static_cast<double>(uy_px) / kRefH;
    out.sprites.push_back(std::move(cmd));
}

// Advance a monotonically increasing value toward `target` at `speed`, returning leftover dt >= 0.
bool advance_toward(double& val, double target, double speed, double& dt) {
    const double dist = target - val;
    if (dist <= kTimeEpsilon) {
        val = target;
        return true;
    }
    const double step = speed * dt;
    if (step + 1e-12 >= dist) {
        const double used = dist / speed;
        val = target;
        dt = std::max(0.0, dt - used);
        return true;
    }
    val += step;
    dt = 0.0;
    return false;
}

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

}  // namespace

void StarringScene::reset() {
    phase_ = Phase::ScrollToStarring;
    scroll_rel_x_ = kScrollStartRelX;
    logo_rel_y_ = kLogoStartRelY;
    hold_rem_sec_ = 0.0;
    revealed_ = 0;
    show_starring_text_ = true;
    show_cast_sprites_ = true;
    finished_ = false;
}

double StarringScene::advance(double dt_sec) {
    if (dt_sec <= 0.0 || finished_) {
        return std::max(0.0, dt_sec);
    }

    double dt = dt_sec;
    while (dt > kTimeEpsilon && !finished_) {
        switch (phase_) {
            case Phase::ScrollToStarring:
                if (advance_toward(scroll_rel_x_, kScrollEndRelX, kScrollSpeedRelX, dt)) {
                    phase_ = Phase::HoldStarring;
                    hold_rem_sec_ = 60 * kSimStepSec;
                }
                break;

            case Phase::HoldStarring:
                if (advance_hold(hold_rem_sec_, dt)) {
                    phase_ = Phase::SlideToMicroPolice;
                }
                break;

            case Phase::SlideToMicroPolice: {
                const bool done = advance_toward(logo_rel_y_, kLogoMicroPoliceRelY, kLogoSpeedRelY, dt);
                if (logo_rel_y_ + 1e-9 >= kLogoRevealMappyRelY && revealed_ < 1) {
                    revealed_ = 1;
                }
                if (done) {
                    revealed_ = 2;
                    phase_ = Phase::HoldMicroPolice;
                    hold_rem_sec_ = 60 * kSimStepSec;
                }
                break;
            }

            case Phase::HoldMicroPolice:
                if (advance_hold(hold_rem_sec_, dt)) {
                    phase_ = Phase::SlideToGoro;
                }
                break;

            case Phase::SlideToGoro:
                if (advance_toward(logo_rel_y_, kLogoGoroRelY, kLogoSpeedRelY, dt)) {
                    revealed_ = 3;
                    phase_ = Phase::HoldGoro;
                    hold_rem_sec_ = 60 * kSimStepSec;
                }
                break;

            case Phase::HoldGoro:
                if (advance_hold(hold_rem_sec_, dt)) {
                    phase_ = Phase::SlideToBoss;
                }
                break;

            case Phase::SlideToBoss:
                if (advance_toward(logo_rel_y_, kLogoBossRelY, kLogoSpeedRelY, dt)) {
                    revealed_ = 4;
                    phase_ = Phase::HoldBoss;
                    hold_rem_sec_ = 60 * kSimStepSec;
                }
                break;

            case Phase::HoldBoss:
                if (advance_hold(hold_rem_sec_, dt)) {
                    phase_ = Phase::SlideToMeowky;
                }
                break;

            case Phase::SlideToMeowky:
                if (advance_toward(logo_rel_y_, kLogoMeowkyRelY, kLogoSpeedRelY, dt)) {
                    revealed_ = 5;
                    phase_ = Phase::HoldMeowky;
                    hold_rem_sec_ = 60 * kSimStepSec;
                }
                break;

            case Phase::HoldMeowky:
                if (advance_hold(hold_rem_sec_, dt)) {
                    phase_ = Phase::SlideToNaughty;
                }
                break;

            case Phase::SlideToNaughty:
                if (advance_toward(logo_rel_y_, kLogoNaughtyRelY, kLogoSpeedRelY, dt)) {
                    revealed_ = 6;
                    phase_ = Phase::HoldNaughty;
                    hold_rem_sec_ = 60 * kSimStepSec;
                }
                break;

            case Phase::HoldNaughty:
                if (advance_hold(hold_rem_sec_, dt)) {
                    phase_ = Phase::SlideOffBottom;
                }
                break;

            case Phase::SlideOffBottom:
                if (advance_toward(logo_rel_y_, kLogoOffBottomRelY, kLogoSpeedRelY, dt)) {
                    phase_ = Phase::HoldOffBottom;
                    hold_rem_sec_ = 61 * kSimStepSec;
                }
                break;

            case Phase::HoldOffBottom:
                if (advance_hold(hold_rem_sec_, dt)) {
                    logo_rel_y_ = kLogoWrapTopRelY;
                    phase_ = Phase::SlideFromTop;
                }
                break;

            case Phase::SlideFromTop:
                if (advance_toward(logo_rel_y_, kLogoCastHeaderRelY, kLogoSpeedRelY, dt)) {
                    phase_ = Phase::HoldFullCast;
                    hold_rem_sec_ = 210 * kSimStepSec;
                }
                break;

            case Phase::HoldFullCast:
                if (advance_hold(hold_rem_sec_, dt)) {
                    show_starring_text_ = false;
                    phase_ = Phase::ClearTextFrame;
                    hold_rem_sec_ = 1 * kSimStepSec;
                }
                break;

            case Phase::ClearTextFrame:
                if (advance_hold(hold_rem_sec_, dt)) {
                    show_cast_sprites_ = false;
                    phase_ = Phase::SlideToHowtoPos;
                }
                break;

            case Phase::SlideToHowtoPos:
                if (advance_toward(logo_rel_y_, kLogoHowtoRelY, kLogoSpeedRelY, dt)) {
                    phase_ = Phase::HoldFinal;
                    hold_rem_sec_ = 32 * kSimStepSec;
                }
                break;

            case Phase::HoldFinal:
                if (advance_hold(hold_rem_sec_, dt)) {
                    finished_ = true;
                    return dt;
                }
                break;
        }
    }
    return 0.0;
}

void StarringScene::collect_draw_commands(FrameDrawList& out) const {
    HudState hud;
    hud.score_1up = last_score_;
    emit_hud(out, hud);

    // During horizontal camera scroll, Title screen text & red NAMCO mark slide out left:
    if (phase_ == Phase::ScrollToStarring) {
        put_scrolled_text(out.bg_texts, (7.0 + kStageTextOffsetCells) / kGridCols, 5,
                          scroll_rel_x_, kIceWhite, "NAMCO PRESENTS.");
        put_scrolled_text(out.bg_texts, (8.0 + kStageTextOffsetCells) / kGridCols, 24,
                          scroll_rel_x_, kIceWhite, "\xC2\xA9 1983 NAMCO");
        put_scrolled_text(out.bg_texts, (5.0 + kStageTextOffsetCells) / kGridCols, 26,
                          scroll_rel_x_, kIceWhite, "ALL RIGHTS RESERVED");

        ImageDrawCmd namco;
        namco.image = "ui/namco_logo";
        namco.rel_x = (11.0 + kStageTextOffsetCells) / kGridCols - scroll_rel_x_;
        namco.rel_y = 30.0 / kGridRows;
        out.bg_images.push_back(std::move(namco));
    }

    // "STARRING" is rendered on the foreground text layer so the MAPPY logo slides behind it:
    if (show_starring_text_) {
        put_scrolled_text(out.fg_texts, 335.0 / kRefW, 3, scroll_rel_x_, kGreen, "STARRING");
    }

    // Cast names & nicknames (background text, behind MAPPY logo):
    if (show_starring_text_) {
        if (revealed_ >= 1) {
            put_cast_text(out, 89, 14, kIceWhite, "MAPPY");
        }
        if (revealed_ >= 2) {
            put_cast_text(out, 49, 16, kCream, "AS");
            put_cast_text(out, 73, 16, kBlue, "MICRO POLICE");
        }
        if (revealed_ >= 3) {
            put_cast_text(out, 97, 22, kYellow, "GORO");
        }
        if (revealed_ >= 4) {
            put_cast_text(out, 33, 24, kCream, "AS");
            put_cast_text(out, 57, 24, kRed, "BOSS THE BIG BIT");
        }
        if (revealed_ >= 5) {
            put_cast_text(out, 89, 30, kOrange, "MEOWKY");
        }
        if (revealed_ >= 6) {
            put_cast_text(out, 49, 32, kCream, "AS");
            put_cast_text(out, 73, 32, kPink, "NAUGHTY FOLKS");
        }
    }

    // Cast character sprites (drawn before the MAPPY logo so the curtain covers them):
    if (show_cast_sprites_) {
        if (revealed_ >= 1) {
            put_cast_sprite(out, "sprites/mappy", 7, 104, 92);
        }
        if (revealed_ >= 3) {
            put_cast_sprite(out, "sprites/goro", 7, 105, 154);
        }
        if (revealed_ >= 5) {
            put_cast_sprite(out, "sprites/meowky", 7, 103, 218);
        }
    }

    // Full assembled MAPPY logo (curtain sliding vertically):
    ImageDrawCmd logo;
    logo.image = "ui/mappy_logo";
    logo.rel_x = kLogoRelX;
    logo.rel_y = logo_rel_y_;
    out.sprites.push_back(std::move(logo));
}

}  // namespace mappy
