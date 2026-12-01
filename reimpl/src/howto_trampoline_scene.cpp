#include "howto_trampoline_scene.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace mappy {

namespace {

constexpr double kRefW = 224.0;
constexpr double kRefH = 288.0;
constexpr double kCols = 28.0;
constexpr double kRows = 36.0;
constexpr double kFrameSec = 0.0165;  // 25,344 / 1,536,000 s
constexpr double kEps = 1e-9;

constexpr RgbColor kRed{222, 0, 0};
constexpr RgbColor kCream{255, 222, 174};
constexpr RgbColor kWhite{222, 222, 255};
constexpr RgbColor kYellow{222, 222, 0};
constexpr RgbColor kGreen{0, 255, 0};
constexpr RgbColor kBlue{33, 104, 255};

constexpr double kLogoUx = 25.0;
constexpr double kLogoUy = 80.0;
constexpr double kHouseRoofUy = 24.0;
constexpr double kHouseBgUy = 64.0;

struct TrampolineSpan {
    double world_x;
    double screen_y;
    double width;
};

constexpr std::array<TrampolineSpan, 2> kTrampolines = {{
    {6.0, 261.0, 28.0},
    {422.0, 261.0, 28.0},
}};

struct Vec2 {
    double x;
    double y;
};

// Continuous parabolic arc from floor 3 ledge (27, 176) into the left shaft (12, 175).
constexpr std::array<Vec2, 21> kHopOffLedgeArc = {{
    {27, 176}, {26, 176}, {26, 175}, {26, 174}, {25, 173},
    {25, 172}, {24, 171}, {23, 170}, {22, 170}, {21, 169},
    {20, 169}, {19, 169}, {18, 169}, {17, 169}, {16, 170},
    {15, 170}, {14, 171}, {13, 172}, {13, 173}, {12, 174},
    {12, 175},
}};

// Continuous parabolic rebound arc from shaft (13, 236) onto floor 1 (29, 239).
constexpr std::array<Vec2, 19> kBounceToFloorArc = {{
    {13, 236}, {14, 235}, {15, 235}, {16, 234}, {17, 234},
    {18, 233}, {19, 233}, {20, 233}, {21, 233}, {22, 233},
    {23, 233}, {24, 234}, {25, 234}, {26, 234}, {27, 235},
    {28, 236}, {28, 237}, {29, 238}, {29, 239},
}};

template <std::size_t N>
Vec2 sample_curve(const std::array<Vec2, N>& pts, double step) {
    if (step <= 0.0) {
        return pts.front();
    }
    const double max_idx = static_cast<double>(N - 1);
    if (step >= max_idx) {
        return pts.back();
    }
    const std::size_t i0 = static_cast<std::size_t>(std::floor(step));
    const double frac = step - static_cast<double>(i0);
    const Vec2& a = pts[i0];
    const Vec2& b = pts[i0 + 1];
    return Vec2{a.x + (b.x - a.x) * frac, a.y + (b.y - a.y) * frac};
}

template <std::size_t N>
double sample_scalar(const std::array<double, N>& vals, double step) {
    if (step <= 0.0) {
        return vals.front();
    }
    const double max_idx = static_cast<double>(N - 1);
    if (step >= max_idx) {
        return vals.back();
    }
    const std::size_t i0 = static_cast<std::size_t>(std::floor(step));
    const double frac = step - static_cast<double>(i0);
    return vals[i0] + (vals[i0 + 1] - vals[i0]) * frac;
}

void push_text(std::vector<TextDrawCmd>& dst, int row, int col, const char* text, RgbColor color) {
    TextDrawCmd cmd;
    cmd.text = text;
    cmd.rel_x = static_cast<double>(col) / kCols;
    cmd.rel_y = static_cast<double>(row) / kRows;
    cmd.color = color;
    dst.push_back(std::move(cmd));
}

void emit_hud(FrameDrawList& out) {
    push_text(out.fg_texts, 0, 3, "1UP   HIGH SCORE", kRed);
    push_text(out.fg_texts, 1, 5, "00     20000", kCream);
    push_text(out.fg_texts, 35, 2, "CREDIT 0", kYellow);
}

}  // namespace

double HowtoTrampolineScene::phase_duration(Phase p) {
    switch (p) {
        case Phase::IntroHold:      return 63.0 * kFrameSec;  // f=1974..2036
        case Phase::WalkLeft:       return 13.0 * kFrameSec;  // f=2037..2049
        case Phase::HopOffLedge:    return 21.0 * kFrameSec;  // f=2050..2070
        case Phase::ShaftDrop:      return 31.0 * kFrameSec;  // f=2071..2101
        case Phase::TutorialPause:  return 47.0 * kFrameSec;  // f=2102..2148
        case Phase::TrampolineDip:  return  4.0 * kFrameSec;  // f=2149..2152
        case Phase::TrampolineRise: return  6.0 * kFrameSec;  // f=2153..2158
        case Phase::BounceToFloor:  return 19.0 * kFrameSec;  // f=2159..2177
        case Phase::LandedScore:    return 91.0 * kFrameSec;  // f=2178..2268
        case Phase::PostGap:        return 31.0 * kFrameSec;  // f=2269..2299
    }
    return 0.0;
}

void HowtoTrampolineScene::reset() {
    phase_ = Phase::IntroHold;
    phase_t_ = 0.0;
    finished_ = false;
}

double HowtoTrampolineScene::advance(double dt_sec) {
    if (finished_ || dt_sec <= 0.0) {
        return dt_sec;
    }

    double rem = dt_sec;
    while (rem > kEps && !finished_) {
        const double dur = phase_duration(phase_);
        const double need = dur - phase_t_;
        if (rem + kEps < need) {
            phase_t_ += rem;
            rem = 0.0;
            break;
        }
        rem = std::max(0.0, rem - need);
        phase_t_ = 0.0;
        switch (phase_) {
            case Phase::IntroHold:      phase_ = Phase::WalkLeft;       break;
            case Phase::WalkLeft:       phase_ = Phase::HopOffLedge;    break;
            case Phase::HopOffLedge:    phase_ = Phase::ShaftDrop;      break;
            case Phase::ShaftDrop:      phase_ = Phase::TutorialPause;  break;
            case Phase::TutorialPause:  phase_ = Phase::TrampolineDip;  break;
            case Phase::TrampolineDip:  phase_ = Phase::TrampolineRise; break;
            case Phase::TrampolineRise: phase_ = Phase::BounceToFloor;  break;
            case Phase::BounceToFloor:  phase_ = Phase::LandedScore;    break;
            case Phase::LandedScore:    phase_ = Phase::PostGap;        break;
            case Phase::PostGap:        finished_ = true;               break;
        }
    }
    return rem;
}

void HowtoTrampolineScene::collect_draw_commands(FrameDrawList& out) const {
    out.clear();

    // Whole-layer house interior (bg, 1 draw call) and foreground roof (fg, 1 draw call)
    // at hardware scroll $1389 = $FF (1 px).
    constexpr double kScrollRelX = 1.0 / kRefW;
    {
        ImageDrawCmd bg;
        bg.image = "house_howto_bg";
        bg.rel_x = -kScrollRelX;
        bg.rel_y = kHouseBgUy / kRefH;
        out.bg_images.push_back(std::move(bg));

        ImageDrawCmd roof;
        roof.image = "house_howto_roof";
        roof.rel_x = -kScrollRelX;
        roof.rel_y = kHouseRoofUy / kRefH;
        out.fg_images.push_back(std::move(roof));
    }

    // Evaluate Mappy's continuous state, trampoline dip/color, and tutorial text visibility.
    bool show_mappy = false;
    double mappy_ux = 0.0;
    double mappy_uy = 0.0;
    int mappy_sp = 0;
    bool mappy_flip_h = false;

    double left_tramp_dip = 0.0;
    RgbColor left_tramp_color = kGreen;
    bool show_jump_text = false;
    bool show_score_text = false;

    const double step = phase_t_ / kFrameSec;
    const int k = static_cast<int>(std::floor(step + 1e-6));

    switch (phase_) {
        case Phase::IntroHold:
            break;

        case Phase::WalkLeft:
            show_mappy = true;
            mappy_ux = 40.0 - step;
            mappy_uy = 176.0;
            mappy_sp = (k == 2 || (k >= 7 && k <= 10)) ? 1 : 0;
            break;

        case Phase::HopOffLedge: {
            show_mappy = true;
            const Vec2 pos = sample_curve(kHopOffLedgeArc, step);
            mappy_ux = pos.x;
            mappy_uy = pos.y;
            mappy_sp = 7;
            break;
        }

        case Phase::ShaftDrop:
            show_mappy = true;
            mappy_ux = 12.0;
            mappy_uy = 178.0 + 2.0 * step;
            mappy_sp = (k == 0) ? 4 : (((k / 4) & 1) ? 4 : 5);
            break;

        case Phase::TutorialPause:
            show_mappy = true;
            mappy_ux = 12.0;
            mappy_uy = 241.0;
            mappy_sp = 4;
            show_jump_text = true;
            break;

        case Phase::TrampolineDip: {
            constexpr std::array<double, 4> kDipY = {243.0, 245.0, 247.0, 247.0};
            constexpr std::array<double, 4> kDipLevel = {1.0 / 3.0, 2.0 / 3.0, 1.0, 2.0 / 3.0};
            show_mappy = true;
            mappy_ux = 12.0;
            mappy_uy = sample_scalar(kDipY, step);
            mappy_sp = 4;
            left_tramp_dip = sample_scalar(kDipLevel, step);
            show_jump_text = true;
            break;
        }

        case Phase::TrampolineRise: {
            constexpr std::array<double, 6> kRiseLevel = {
                1.0 / 3.0, 0.0, -1.0 / 3.0, -2.0 / 3.0, -1.0 / 3.0, 0.0
            };
            show_mappy = true;
            mappy_ux = 12.0;
            mappy_uy = 247.0 - 2.0 * step;
            mappy_sp = 7;
            mappy_flip_h = true;
            left_tramp_dip = sample_scalar(kRiseLevel, step);
            if (k >= 5) {
                left_tramp_color = kBlue;
            }
            show_jump_text = true;
            break;
        }

        case Phase::BounceToFloor: {
            show_mappy = true;
            const Vec2 pos = sample_curve(kBounceToFloorArc, step);
            mappy_ux = pos.x;
            mappy_uy = pos.y;
            mappy_sp = 7;
            mappy_flip_h = true;
            left_tramp_color = (k < 18) ? kBlue : kGreen;
            show_jump_text = true;
            break;
        }

        case Phase::LandedScore:
            show_mappy = true;
            mappy_ux = 30.0;
            mappy_uy = 240.0;
            mappy_sp = (k == 0) ? 0 : 1;
            mappy_flip_h = true;
            show_jump_text = true;
            show_score_text = true;
            break;

        case Phase::PostGap:
            show_mappy = true;
            mappy_ux = 30.0;
            mappy_uy = 240.0;
            mappy_sp = 1;
            mappy_flip_h = true;
            break;
    }

    // Layer 1: procedural parabola trampolines (only visible ones).
    const double scroll_px = kScrollRelX * kRefW;
    for (std::size_t i = 0; i < kTrampolines.size(); ++i) {
        const TrampolineSpan& tr = kTrampolines[i];
        const double sx = tr.world_x - scroll_px;
        if (sx + tr.width <= 0.0 || sx >= kRefW) {
            continue;
        }
        TrampolineDrawCmd cmd;
        cmd.rel_x = sx / kRefW;
        cmd.rel_y = tr.screen_y / kRefH;
        cmd.rel_w = tr.width / kRefW;
        cmd.dip = (i == 0) ? left_tramp_dip : 0.0;
        cmd.color = (i == 0) ? left_tramp_color : kGreen;
        out.bg_trampolines.push_back(cmd);
    }

    // Layer 1: tutorial texts inside the scrolled house playfield.
    if (show_jump_text) {
        TextDrawCmd cmd{"JUMP ON TRAMPOLINE", 5.0 / kCols - kScrollRelX, 19.0 / kRows, kWhite};
        out.bg_texts.push_back(std::move(cmd));
    }
    if (show_score_text) {
        out.bg_texts.push_back(TextDrawCmd{"10", 10.0 / kCols - kScrollRelX, 21.0 / kRows, kYellow});
        out.bg_texts.push_back(TextDrawCmd{"PTS.", 13.0 / kCols - kScrollRelX, 21.0 / kRows, kGreen});
    }

    // Layer 2: MAPPY logo + Mappy sprite.
    {
        ImageDrawCmd logo;
        logo.image = "mappy_logo";
        logo.rel_x = kLogoUx / kRefW;
        logo.rel_y = kLogoUy / kRefH;
        out.sprites.push_back(std::move(logo));
    }
    if (show_mappy) {
        ImageDrawCmd mappy;
        mappy.image = "mappy";
        mappy.frame_index = mappy_sp;
        mappy.frame_w = 16;
        mappy.rel_x = mappy_ux / kRefW;
        mappy.rel_y = mappy_uy / kRefH;
        mappy.flip_h = mappy_flip_h;
        out.sprites.push_back(std::move(mappy));
    }

    // Layer 3: top & bottom HUD.
    emit_hud(out);
}

}  // namespace mappy
