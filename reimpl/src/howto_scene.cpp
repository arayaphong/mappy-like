#include "howto_scene.hpp"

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

constexpr double kNormalDoorWorldX = 80.0;
constexpr double kPowerDoorWorldX = 176.0;
constexpr double kFloor1DoorUy = 232.0;

// Power door flashes starting at master frame 2301 (327 frames after 1974):
// 24-frame period = 8 steps of 3 frames: [cyan, cyan, red, red, gold, pink, pink, gold]
// starting at step 1 (remaining 3 frames of cyan).
constexpr double kPowerDoorFlashStartSec = 327.0 * kFrameSec;
constexpr std::array<int, 8> kPowerDoorColorCycle = {1, 1, 2, 2, 3, 4, 4, 3};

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

// Continuous knockback deceleration of Meowky when hit by normal door (f=2390..2404).
constexpr std::array<double, 15> kMeowkyKnockbackX = {
    86.0, 87.0, 94.0, 98.0, 102.0, 106.0, 110.0, 114.0,
    116.0, 118.0, 120.0, 121.0, 122.0, 123.0, 124.0,
};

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

double HowtoScene::phase_duration(Phase p) {
    switch (p) {
        case Phase::IntroHold:         return 63.0 * kFrameSec;  // f=1974..2036
        case Phase::WalkLeft:          return 13.0 * kFrameSec;  // f=2037..2049
        case Phase::HopOffLedge:       return 21.0 * kFrameSec;  // f=2050..2070
        case Phase::ShaftDrop:         return 31.0 * kFrameSec;  // f=2071..2101
        case Phase::TutorialPause:     return 47.0 * kFrameSec;  // f=2102..2148
        case Phase::TrampolineDip:     return  4.0 * kFrameSec;  // f=2149..2152
        case Phase::TrampolineRise:    return  6.0 * kFrameSec;  // f=2153..2158
        case Phase::BounceToFloor:     return 19.0 * kFrameSec;  // f=2159..2177
        case Phase::LandedScore:       return 91.0 * kFrameSec;  // f=2178..2268
        case Phase::PostTrampolineGap: return 31.0 * kFrameSec;  // f=2269..2299
        case Phase::DoorIntro:         return 32.0 * kFrameSec;  // f=2300..2331
        case Phase::MeowkyApproach:    return 58.0 * kFrameSec;  // f=2332..2389
        case Phase::DoorSlam:          return 11.0 * kFrameSec;  // f=2390..2400
        case Phase::DoorScoreHold:     return 91.0 * kFrameSec;  // f=2401..2491
        case Phase::PostDoorWalk:      return 76.0 * kFrameSec;  // f=2492..2567
    }
    return 0.0;
}

void HowtoScene::reset() {
    phase_ = Phase::IntroHold;
    phase_t_ = 0.0;
    scene_t_ = 0.0;
    finished_ = false;
    pending_sfx_.clear();
}

void HowtoScene::drain_sfx(std::vector<std::string>& out) {
    for (auto& name : pending_sfx_) {
        out.push_back(std::move(name));
    }
    pending_sfx_.clear();
}

double HowtoScene::advance(double dt_sec) {
    if (finished_ || dt_sec <= 0.0) {
        return dt_sec;
    }

    double rem = dt_sec;
    while (rem > kEps && !finished_) {
        const double dur = phase_duration(phase_);
        const double need = dur - phase_t_;
        if (rem + kEps < need) {
            phase_t_ += rem;
            scene_t_ += rem;
            rem = 0.0;
            break;
        }
        rem = std::max(0.0, rem - need);
        scene_t_ += need;
        phase_t_ = 0.0;
        switch (phase_) {
            case Phase::IntroHold:         phase_ = Phase::WalkLeft;          break;
            case Phase::WalkLeft:          phase_ = Phase::HopOffLedge;       break;
            case Phase::HopOffLedge:       phase_ = Phase::ShaftDrop;         break;
            case Phase::ShaftDrop:         phase_ = Phase::TutorialPause;     break;
            case Phase::TutorialPause:     phase_ = Phase::TrampolineDip;     break;
            case Phase::TrampolineDip:
                phase_ = Phase::TrampolineRise;
                pending_sfx_.push_back("sfx_trampoline");
                break;
            case Phase::TrampolineRise:    phase_ = Phase::BounceToFloor;     break;
            case Phase::BounceToFloor:     phase_ = Phase::LandedScore;       break;
            case Phase::LandedScore:       phase_ = Phase::PostTrampolineGap; break;
            case Phase::PostTrampolineGap: phase_ = Phase::DoorIntro;         break;
            case Phase::DoorIntro:         phase_ = Phase::MeowkyApproach;    break;
            case Phase::MeowkyApproach:    phase_ = Phase::DoorSlam;          break;
            case Phase::DoorSlam:          phase_ = Phase::DoorScoreHold;     break;
            case Phase::DoorScoreHold:     phase_ = Phase::PostDoorWalk;      break;
            case Phase::PostDoorWalk:      finished_ = true;                  break;
        }
    }
    return rem;
}

void HowtoScene::collect_draw_commands(FrameDrawList& out) const {
    out.clear();

    // Whole-layer house interior (bg, 1 draw call) and foreground roof (fg, 1 draw call)
    // at hardware scroll $1389 = $FF (1 px).
    constexpr double kScrollRelX = 1.0 / kRefW;
    constexpr double kScrollPx = kScrollRelX * kRefW;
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

    // Evaluate Mappy, Meowky, doors, trampoline, and tutorial text state.
    bool show_mappy = false;
    double mappy_ux = 30.0;
    double mappy_uy = 240.0;
    int mappy_sp = 1;
    bool mappy_flip_h = true;

    bool show_meowky = false;
    double meowky_ux = 124.0;
    double meowky_uy = 240.0;
    int meowky_sp = 0;

    double normal_door_progress = 0.0;  // continuous [0..3]: 0=closed, 1=swing1, 2=swing2, 3=open
    int power_door_frame = 0;           // 0=cream, 1=cyan, 2=red, 3=gold, 4=pink
    if (scene_t_ + kEps >= kPowerDoorFlashStartSec) {
        const double flash_steps = (scene_t_ - kPowerDoorFlashStartSec) / (3.0 * kFrameSec);
        const int idx = (static_cast<int>(std::floor(flash_steps + 1e-6)) + 1) % 8;
        power_door_frame = kPowerDoorColorCycle[static_cast<std::size_t>(idx)];
    }

    double left_tramp_dip = 0.0;
    RgbColor left_tramp_color = kGreen;
    const char* title_text = nullptr;
    const char* score_num = nullptr;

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
            mappy_flip_h = false;
            break;

        case Phase::HopOffLedge: {
            show_mappy = true;
            const Vec2 pos = sample_curve(kHopOffLedgeArc, step);
            mappy_ux = pos.x;
            mappy_uy = pos.y;
            mappy_sp = 7;
            mappy_flip_h = false;
            break;
        }

        case Phase::ShaftDrop:
            show_mappy = true;
            mappy_ux = 12.0;
            mappy_uy = 178.0 + 2.0 * step;
            mappy_sp = (k == 0) ? 4 : (((k / 4) & 1) ? 4 : 5);
            mappy_flip_h = false;
            break;

        case Phase::TutorialPause:
            show_mappy = true;
            mappy_ux = 12.0;
            mappy_uy = 241.0;
            mappy_sp = 4;
            mappy_flip_h = false;
            title_text = "JUMP ON TRAMPOLINE";
            break;

        case Phase::TrampolineDip: {
            constexpr std::array<double, 4> kDipY = {243.0, 245.0, 247.0, 247.0};
            constexpr std::array<double, 4> kDipLevel = {1.0 / 3.0, 2.0 / 3.0, 1.0, 2.0 / 3.0};
            show_mappy = true;
            mappy_ux = 12.0;
            mappy_uy = sample_scalar(kDipY, step);
            mappy_sp = 4;
            mappy_flip_h = false;
            left_tramp_dip = sample_scalar(kDipLevel, step);
            title_text = "JUMP ON TRAMPOLINE";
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
            title_text = "JUMP ON TRAMPOLINE";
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
            title_text = "JUMP ON TRAMPOLINE";
            break;
        }

        case Phase::LandedScore:
            show_mappy = true;
            mappy_sp = (k == 0) ? 0 : 1;
            title_text = "JUMP ON TRAMPOLINE";
            score_num = "10";
            break;

        case Phase::PostTrampolineGap:
            show_mappy = true;
            break;

        case Phase::DoorIntro:
            show_mappy = true;
            title_text = "WHEN HIT BY DOOR";
            break;

        case Phase::MeowkyApproach:
            show_mappy = true;
            show_meowky = true;
            meowky_ux = 143.0 - step;
            meowky_sp = (k == 2) ? 1 : (k < 3 ? 0 : (((k - 3) / 4) & 1));
            title_text = "WHEN HIT BY DOOR";
            break;

        case Phase::DoorSlam:
            show_mappy = true;
            show_meowky = true;
            meowky_ux = sample_scalar(kMeowkyKnockbackX, step);
            meowky_sp = 6;
            if (step <= 0.0) {
                normal_door_progress = 0.0;
            } else if (step <= 1.0) {
                normal_door_progress = step;
            } else {
                normal_door_progress = std::min(3.0, 1.0 + (step - 1.0) / 3.0);
            }
            title_text = "WHEN HIT BY DOOR";
            break;

        case Phase::DoorScoreHold:
            show_mappy = true;
            show_meowky = true;
            meowky_ux = sample_scalar(kMeowkyKnockbackX, 11.0 + step);
            meowky_sp = 6;
            normal_door_progress = 3.0;
            title_text = "WHEN HIT BY DOOR";
            score_num = "50";
            break;

        case Phase::PostDoorWalk:
            show_mappy = true;
            mappy_ux = std::min(104.0, 30.0 + step);
            mappy_sp = (k < 2) ? 1 : (((k - 2) / 4) & 1);
            show_meowky = true;
            meowky_ux = 124.0;
            meowky_sp = 6;
            normal_door_progress = 3.0;
            break;
    }

    // Layer 1: dynamic doors on floor 1.
    {
        DoorDrawCmd nd;
        nd.rel_x = (kNormalDoorWorldX - kScrollPx) / kRefW;
        nd.rel_y = kFloor1DoorUy / kRefH;
        nd.progress = normal_door_progress;
        out.bg_doors.push_back(nd);

        ImageDrawCmd pd;
        pd.image = "door_power";
        pd.frame_index = power_door_frame;
        pd.frame_w = 8;
        pd.rel_x = (kPowerDoorWorldX - kScrollPx) / kRefW;
        pd.rel_y = kFloor1DoorUy / kRefH;
        out.bg_images.push_back(std::move(pd));
    }

    // Layer 1: procedural parabola trampolines (only visible ones).
    for (std::size_t i = 0; i < kTrampolines.size(); ++i) {
        const TrampolineSpan& tr = kTrampolines[i];
        const double sx = tr.world_x - kScrollPx;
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
    if (title_text) {
        out.bg_texts.push_back(TextDrawCmd{
            title_text, 5.0 / kCols - kScrollRelX, 19.0 / kRows, kWhite});
    }
    if (score_num) {
        out.bg_texts.push_back(TextDrawCmd{
            score_num, 10.0 / kCols - kScrollRelX, 21.0 / kRows, kYellow});
        out.bg_texts.push_back(TextDrawCmd{
            "PTS.", 13.0 / kCols - kScrollRelX, 21.0 / kRows, kGreen});
    }

    // Layer 2: MAPPY logo + Mappy + Meowky sprites.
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
    if (show_meowky) {
        ImageDrawCmd meowky;
        meowky.image = "meowky";
        meowky.frame_index = meowky_sp;
        meowky.frame_w = 16;
        meowky.rel_x = meowky_ux / kRefW;
        meowky.rel_y = meowky_uy / kRefH;
        out.sprites.push_back(std::move(meowky));
    }

    // Layer 3: top & bottom HUD.
    emit_hud(out);
}

}  // namespace mappy
