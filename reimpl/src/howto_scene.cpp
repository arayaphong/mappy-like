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
constexpr int kSceneStartFrame = 1974;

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
constexpr double kPowerDoorClosedWorldX = 176.0;
constexpr double kPowerDoorOpenWorldX = 160.0;
constexpr double kFloor1DoorUy = 232.0;

// Power door flashes starting at master frame 2301 (327 frames after 1974):
// 24-frame period = 8 steps of 3 frames: [cyan, cyan, red, red, gold, pink, pink, gold]
// starting at step 1 (remaining 3 frames of cyan).
constexpr double kPowerDoorFlashStartSec = 327.0 * kFrameSec;
constexpr std::array<int, 8> kPowerDoorColorCycle = {1, 1, 2, 2, 3, 4, 4, 3};

// Timed SFX triggers (master frame numbers relative to 1974):
constexpr int kSfxLeftTrampFrame = 2153;
constexpr int kSfxMicrowaveFrame = 2616;
constexpr int kSfxRightTrampFrame = 3171;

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

// Collectible items in the howto mansion (5 pairs = 10 items, spawn at master frame 2853).
// item_type: 0=Radio(100), 1=TV(200), 2=Computer(300), 3=Painting(400), 4=Safe(500).
// mult_badge: -1=none, 0=x2, 1=x3, 2=x4.
struct HowtoItem {
    int item_type;
    double wx;
    double uy;
    double score_wx;
    double score_uy;
    int collect_frame;
    int mult_badge;
    int pair_blink_start;  // master frame when twin was collected (0 = none)
    int pair_blink_end;    // stops blinking when collected OR another item breaks the combo
};

constexpr int kItemsSpawnFrame = 2852;
constexpr std::array<HowtoItem, 10> kHowtoItems = {{
    {0, 193.0, 240.0, 205.0, 228.0, 2919, -1,    0,    0},  // Radio #1 (Floor 1)
    {0, 201.0, 208.0, 213.0, 196.0, 3420, -1, 2919, 2967},  // Radio #2 (blinks until TV #1 breaks pair)
    {1, 241.0, 240.0, 253.0, 228.0, 2967, -1,    0,    0},  // TV #1 (Floor 1)
    {1, 289.0, 240.0, 301.0, 228.0, 3015,  0, 2967, 3015},  // TV #2 (Floor 1) -> x2
    {2, 385.0, 240.0, 397.0, 228.0, 3111, -1,    0,    0},  // Computer #1 (Floor 1)
    {2, 393.0, 208.0, 405.0, 196.0, 3228,  1, 3111, 3228},  // Computer #2 (Floor 2) -> x3
    {3, 337.0, 240.0, 349.0, 228.0, 3063, -1,    0,    0},  // Painting #1 (Floor 1)
    {3, 345.0, 208.0, 357.0, 196.0, 3276, -1, 3063, 3111},  // Painting #2 (blinks until Computer #1)
    {4, 249.0, 208.0, 261.0, 196.0, 3372,  2, 3325, 3372},  // Safe #2 (Floor 2) -> x4
    {4, 297.0, 208.0, 309.0, 196.0, 3324, -1,    0,    0},  // Safe #1 (Floor 2)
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

// 4-frame alternating Mappy walk pose (sp 0 and 1; frames 2/3 are visually identical to 0/1).
int walk_pose(int k, int offset) {
    return ((k + offset) / 4) & 1;
}

}  // namespace

double HowtoScene::phase_duration(Phase p) {
    switch (p) {
        case Phase::IntroHold:           return  63.0 * kFrameSec;  // f=1974..2036
        case Phase::WalkLeft:            return  13.0 * kFrameSec;  // f=2037..2049
        case Phase::HopOffLedge:         return  21.0 * kFrameSec;  // f=2050..2070
        case Phase::ShaftDrop:           return  31.0 * kFrameSec;  // f=2071..2101
        case Phase::TutorialPause:       return  47.0 * kFrameSec;  // f=2102..2148
        case Phase::TrampolineDip:       return   4.0 * kFrameSec;  // f=2149..2152
        case Phase::TrampolineRise:      return   6.0 * kFrameSec;  // f=2153..2158
        case Phase::BounceToFloor:       return  19.0 * kFrameSec;  // f=2159..2177
        case Phase::LandedScore:         return  91.0 * kFrameSec;  // f=2178..2268
        case Phase::PostTrampolineGap:   return  31.0 * kFrameSec;  // f=2269..2299
        case Phase::DoorIntro:           return  32.0 * kFrameSec;  // f=2300..2331
        case Phase::MeowkyApproach:      return  58.0 * kFrameSec;  // f=2332..2389
        case Phase::DoorSlam:            return  11.0 * kFrameSec;  // f=2390..2400
        case Phase::DoorScoreHold:       return  91.0 * kFrameSec;  // f=2401..2491
        case Phase::PostDoorWalk:        return  76.0 * kFrameSec;  // f=2492..2567
        case Phase::WalkToPowerDoor:     return  38.0 * kFrameSec;  // f=2568..2605
        case Phase::MicrowaveDemo:       return 267.0 * kFrameSec;  // f=2606..2872
        case Phase::Floor1Collect:       return 271.0 * kFrameSec;  // f=2873..3143
        case Phase::RightHopOffLedge:    return  21.0 * kFrameSec;  // f=3144..3164
        case Phase::RightTrampolineDip:  return   6.0 * kFrameSec;  // f=3165..3170
        case Phase::RightTrampolineRise: return  24.0 * kFrameSec;  // f=3171..3194
        case Phase::RightBounceToFloor2: return  19.0 * kFrameSec;  // f=3195..3213
        case Phase::Floor2Collect:       return 237.0 * kFrameSec;  // f=3214..3450
        case Phase::CopyrightHold:       return 181.0 * kFrameSec;  // f=3451..3631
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

    const double prev_t = scene_t_;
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
            case Phase::IntroHold:           phase_ = Phase::WalkLeft;            break;
            case Phase::WalkLeft:            phase_ = Phase::HopOffLedge;         break;
            case Phase::HopOffLedge:         phase_ = Phase::ShaftDrop;           break;
            case Phase::ShaftDrop:           phase_ = Phase::TutorialPause;       break;
            case Phase::TutorialPause:       phase_ = Phase::TrampolineDip;       break;
            case Phase::TrampolineDip:       phase_ = Phase::TrampolineRise;      break;
            case Phase::TrampolineRise:      phase_ = Phase::BounceToFloor;       break;
            case Phase::BounceToFloor:       phase_ = Phase::LandedScore;         break;
            case Phase::LandedScore:         phase_ = Phase::PostTrampolineGap;   break;
            case Phase::PostTrampolineGap:   phase_ = Phase::DoorIntro;           break;
            case Phase::DoorIntro:           phase_ = Phase::MeowkyApproach;      break;
            case Phase::MeowkyApproach:      phase_ = Phase::DoorSlam;            break;
            case Phase::DoorSlam:            phase_ = Phase::DoorScoreHold;       break;
            case Phase::DoorScoreHold:       phase_ = Phase::PostDoorWalk;        break;
            case Phase::PostDoorWalk:        phase_ = Phase::WalkToPowerDoor;     break;
            case Phase::WalkToPowerDoor:     phase_ = Phase::MicrowaveDemo;       break;
            case Phase::MicrowaveDemo:       phase_ = Phase::Floor1Collect;       break;
            case Phase::Floor1Collect:       phase_ = Phase::RightHopOffLedge;    break;
            case Phase::RightHopOffLedge:    phase_ = Phase::RightTrampolineDip;  break;
            case Phase::RightTrampolineDip:  phase_ = Phase::RightTrampolineRise; break;
            case Phase::RightTrampolineRise: phase_ = Phase::RightBounceToFloor2; break;
            case Phase::RightBounceToFloor2: phase_ = Phase::Floor2Collect;       break;
            case Phase::Floor2Collect:       phase_ = Phase::CopyrightHold;       break;
            case Phase::CopyrightHold:       finished_ = true;                    break;
        }
    }

    // Fire edge-triggered SFX whenever scene_t_ crosses a sound start frame.
    auto check_trigger = [&](int master_frame, const char* sfx_name) {
        const double trig_t = static_cast<double>(master_frame - kSceneStartFrame) * kFrameSec;
        if (prev_t + kEps < trig_t && scene_t_ + kEps >= trig_t) {
            pending_sfx_.push_back(sfx_name);
        }
    };
    check_trigger(kSfxLeftTrampFrame, "sfx_trampoline");
    check_trigger(kSfxMicrowaveFrame, "sfx_microwave");
    check_trigger(kSfxRightTrampFrame, "sfx_trampoline");
    for (const HowtoItem& item : kHowtoItems) {
        check_trigger(item.collect_frame, "sfx_item");
    }

    return rem;
}

void HowtoScene::collect_draw_commands(FrameDrawList& out) const {
    out.clear();

    const double scene_step = scene_t_ / kFrameSec;
    const int master_f = kSceneStartFrame + static_cast<int>(std::floor(scene_step + 1e-6));
    const double step = phase_t_ / kFrameSec;
    const int k = static_cast<int>(std::floor(step + 1e-6));

    // Evaluate Mappy, Meowky, doors, microwave, trampolines, and tutorial texts.
    bool show_mappy = false;
    double mappy_wx = 31.0;
    double mappy_uy = 240.0;
    int mappy_sp = 1;
    bool mappy_flip_h = true;

    bool show_meowky = false;
    double meowky_wx = 125.0;
    double meowky_uy = 240.0;
    int meowky_sp = 0;

    bool show_microwave = false;
    double microwave_wx = 160.0;
    int microwave_pal = 0;

    double normal_door_progress = 0.0;  // continuous [0..3]: 0=closed, 1=swing1, 2=swing2, 3=open
    int power_door_open_frame = -1;     // -1 = closed (use door_power.png), 0..2 = door_power_open.png
    int power_door_closed_frame = 0;    // 0=cream, 1=cyan, 2=red, 3=gold, 4=pink
    if (scene_t_ + kEps >= kPowerDoorFlashStartSec) {
        const double flash_steps = (scene_t_ - kPowerDoorFlashStartSec) / (3.0 * kFrameSec);
        const int idx = (static_cast<int>(std::floor(flash_steps + 1e-6)) + 1) % 8;
        power_door_closed_frame = kPowerDoorColorCycle[static_cast<std::size_t>(idx)];
    }

    double left_tramp_dip = 0.0;
    RgbColor left_tramp_color = kGreen;
    double right_tramp_dip = 0.0;
    RgbColor right_tramp_color = kGreen;

    const char* title_text = nullptr;
    int title_col = 5;
    const char* score_num = nullptr;
    const char* green_subtext = nullptr;
    int green_sub_col = 12;
    bool show_copyright = false;

    double scroll_px = 1.0;

    switch (phase_) {
        case Phase::IntroHold:
            break;

        case Phase::WalkLeft:
            show_mappy = true;
            mappy_wx = 41.0 - step;
            mappy_uy = 176.0;
            mappy_sp = (k == 2 || (k >= 7 && k <= 10)) ? 1 : 0;
            mappy_flip_h = false;
            break;

        case Phase::HopOffLedge: {
            show_mappy = true;
            const Vec2 pos = sample_curve(kHopOffLedgeArc, step);
            mappy_wx = pos.x + 1.0;
            mappy_uy = pos.y;
            mappy_sp = 7;
            mappy_flip_h = false;
            break;
        }

        case Phase::ShaftDrop:
            show_mappy = true;
            mappy_wx = 13.0;
            mappy_uy = 178.0 + 2.0 * step;
            mappy_sp = (k == 0) ? 4 : (((k / 4) & 1) ? 4 : 5);
            mappy_flip_h = false;
            break;

        case Phase::TutorialPause:
            show_mappy = true;
            mappy_wx = 13.0;
            mappy_uy = 241.0;
            mappy_sp = 4;
            mappy_flip_h = false;
            title_text = "JUMP ON TRAMPOLINE";
            break;

        case Phase::TrampolineDip: {
            constexpr std::array<double, 4> kDipY = {243.0, 245.0, 247.0, 247.0};
            constexpr std::array<double, 4> kDipLevel = {1.0 / 3.0, 2.0 / 3.0, 1.0, 2.0 / 3.0};
            show_mappy = true;
            mappy_wx = 13.0;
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
            mappy_wx = 13.0;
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
            mappy_wx = pos.x + 1.0;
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
            meowky_wx = 144.0 - step;
            meowky_sp = (k == 2) ? 1 : (k < 3 ? 0 : (((k - 3) / 4) & 1));
            title_text = "WHEN HIT BY DOOR";
            break;

        case Phase::DoorSlam:
            show_mappy = true;
            show_meowky = true;
            meowky_wx = sample_scalar(kMeowkyKnockbackX, step) + 1.0;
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
            meowky_wx = sample_scalar(kMeowkyKnockbackX, 11.0 + step) + 1.0;
            meowky_sp = 6;
            normal_door_progress = 3.0;
            title_text = "WHEN HIT BY DOOR";
            score_num = "50";
            break;

        case Phase::PostDoorWalk:
            show_mappy = true;
            mappy_wx = std::min(105.0, 31.0 + step);
            mappy_sp = (k < 2) ? 1 : (((k - 2) / 4) & 1);
            show_meowky = true;
            meowky_wx = 125.0;
            meowky_sp = 6;
            normal_door_progress = 3.0;
            break;

        case Phase::WalkToPowerDoor:
            show_mappy = true;
            mappy_wx = std::min(142.0, 106.0 + step);
            scroll_px = std::clamp(mappy_wx - 104.0, 1.0, 232.0);
            mappy_sp = (k >= 37) ? 1 : walk_pose(k, 2);
            show_meowky = true;
            meowky_wx = 126.0;
            meowky_sp = 6;
            normal_door_progress = 3.0;
            break;

        case Phase::MicrowaveDemo: {
            show_mappy = true;
            mappy_wx = (k == 0) ? 142.0 : 141.0;
            scroll_px = std::clamp(mappy_wx - 104.0, 1.0, 232.0);
            mappy_sp = 1;
            mappy_flip_h = (k < 1);
            normal_door_progress = 3.0;

            if (k >= 7) {
                power_door_open_frame = 2;
            } else if (k >= 4) {
                power_door_open_frame = 1;
            } else if (k >= 1) {
                power_door_open_frame = 0;
            }

            // Microwave beam sweeps left at 1.25 px/frame from wx=160 on f=2614..2724 (k=8..118).
            if (k >= 8 && k <= 118) {
                const double mw_step = step - 8.0;
                show_microwave = true;
                microwave_wx = 160.0 - std::floor((mw_step * 5.0 + 3.0) / 4.0 + 1e-6);
                microwave_pal = ((k - 8) / 4) % 3;
            }

            // Meowky waits stunned until microwave hits at f=2631 (k=25), then sweeps off-screen left.
            if (k <= 107) {
                show_meowky = true;
                meowky_sp = 6;
                if (k < 25) {
                    meowky_wx = 126.0;
                } else {
                    const double mk_step = step - 25.0;
                    meowky_wx = 124.0 - std::floor((mk_step * 5.0) / 4.0 + 1e-6);
                }
            }

            if (k <= 213) {  // f=2606..2819
                title_text = "MICROWAVE";
                title_col = 14;
            }
            if (k >= 122 && k <= 213) {  // f=2728..2819
                green_subtext = "MYSTERY SCORE";
                green_sub_col = 12;
            }
            break;
        }

        case Phase::Floor1Collect:
            show_mappy = true;
            mappy_wx = (step < 195.0) ? (142.0 + step)
                     : (step < 196.0) ? 336.0
                     : (336.0 + (step - 195.0));
            scroll_px = std::clamp(mappy_wx - 104.0, 1.0, 232.0);
            mappy_sp = walk_pose(k, 0);
            mappy_flip_h = true;
            normal_door_progress = 3.0;
            power_door_open_frame = 2;
            break;

        case Phase::RightHopOffLedge: {
            show_mappy = true;
            const Vec2 arc = sample_curve(kHopOffLedgeArc, step);
            mappy_wx = 412.0 + (27.0 - arc.x);
            mappy_uy = 240.0 + (arc.y - 176.0);
            mappy_sp = 7;
            mappy_flip_h = true;
            scroll_px = 232.0;
            normal_door_progress = 3.0;
            power_door_open_frame = 2;
            break;
        }

        case Phase::RightTrampolineDip: {
            constexpr std::array<double, 6> kDipY = {242.0, 245.0, 247.0, 249.0, 251.0, 251.0};
            constexpr std::array<double, 6> kDipLevel = {0.0, 0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0, 2.0 / 3.0};
            show_mappy = true;
            mappy_wx = 427.0;
            mappy_uy = sample_scalar(kDipY, step);
            mappy_sp = 4;
            mappy_flip_h = true;
            right_tramp_dip = sample_scalar(kDipLevel, step);
            scroll_px = 232.0;
            normal_door_progress = 3.0;
            power_door_open_frame = 2;
            break;
        }

        case Phase::RightTrampolineRise: {
            constexpr std::array<double, 6> kRiseLevel = {
                1.0 / 3.0, 0.0, -1.0 / 3.0, -2.0 / 3.0, -1.0 / 3.0, 0.0
            };
            show_mappy = true;
            mappy_wx = 427.0;
            if (step <= 21.0) {
                mappy_uy = 249.0 - 2.0 * step;
            } else if (step <= 22.0) {
                mappy_uy = 207.0;
            } else {
                mappy_uy = 207.0 - 2.0 * (step - 22.0);
            }
            mappy_flip_h = false;
            if (k >= 22) {
                mappy_sp = 7;
            } else {
                mappy_sp = (((k + 1) / 4) & 1) ? 4 : 5;
            }
            if (k < 5) {
                right_tramp_dip = sample_scalar(kRiseLevel, step);
            } else {
                right_tramp_dip = 0.0;
                right_tramp_color = kBlue;
            }
            scroll_px = 232.0;
            normal_door_progress = 3.0;
            power_door_open_frame = 2;
            break;
        }

        case Phase::RightBounceToFloor2: {
            show_mappy = true;
            const Vec2 arc = sample_curve(kBounceToFloorArc, step);
            mappy_wx = 426.0 - (arc.x - 13.0);
            mappy_uy = 204.0 + (arc.y - 236.0);
            mappy_sp = 7;
            mappy_flip_h = false;
            right_tramp_color = (k < 18) ? kBlue : kGreen;
            scroll_px = 232.0;
            normal_door_progress = 3.0;
            power_door_open_frame = 2;
            break;
        }

        case Phase::Floor2Collect:
            show_mappy = true;
            mappy_uy = 208.0;
            mappy_flip_h = false;
            mappy_wx = std::max(203.0, 409.0 - step);
            scroll_px = std::clamp(mappy_wx - 104.0, 1.0, 232.0);
            if (k >= 206) {
                mappy_sp = 1;
            } else if (k == 0) {
                mappy_sp = 0;
            } else if (k == 1) {
                mappy_sp = 1;
            } else {
                mappy_sp = walk_pose(k, 6);
            }
            normal_door_progress = 3.0;
            power_door_open_frame = 2;
            break;

        case Phase::CopyrightHold:
            show_mappy = true;
            mappy_wx = 203.0;
            mappy_uy = 208.0;
            mappy_sp = 1;
            mappy_flip_h = false;
            scroll_px = 99.0;
            normal_door_progress = 3.0;
            power_door_open_frame = 2;
            show_copyright = true;
            break;
    }

    const double scroll_rel_x = scroll_px / kRefW;

    // Layer 1 & 3: whole-layer house interior (bg) and foreground roof (fg).
    {
        ImageDrawCmd bg;
        bg.image = "house_howto_bg";
        bg.rel_x = -scroll_rel_x;
        bg.rel_y = kHouseBgUy / kRefH;
        out.bg_images.push_back(std::move(bg));

        ImageDrawCmd roof;
        roof.image = "house_howto_roof";
        roof.rel_x = -scroll_rel_x;
        roof.rel_y = kHouseRoofUy / kRefH;
        out.fg_images.push_back(std::move(roof));
    }

    // Layer 1: dynamic doors on floor 1.
    {
        const double nd_sx = kNormalDoorWorldX - scroll_px;
        if (nd_sx + 24.0 > 0.0 && nd_sx < kRefW) {
            DoorDrawCmd nd;
            nd.rel_x = nd_sx / kRefW;
            nd.rel_y = kFloor1DoorUy / kRefH;
            nd.progress = normal_door_progress;
            out.bg_doors.push_back(nd);
        }

        if (power_door_open_frame < 0) {
            const double pd_sx = kPowerDoorClosedWorldX - scroll_px;
            if (pd_sx + 8.0 > 0.0 && pd_sx < kRefW) {
                ImageDrawCmd pd;
                pd.image = "door_power";
                pd.frame_index = power_door_closed_frame;
                pd.frame_w = 8;
                pd.rel_x = pd_sx / kRefW;
                pd.rel_y = kFloor1DoorUy / kRefH;
                out.bg_images.push_back(std::move(pd));
            }
        } else {
            const double pd_sx = kPowerDoorOpenWorldX - scroll_px;
            if (pd_sx + 24.0 > 0.0 && pd_sx < kRefW) {
                ImageDrawCmd pd;
                pd.image = "door_power_open";
                pd.frame_index = power_door_open_frame;
                pd.frame_w = 24;
                pd.rel_x = pd_sx / kRefW;
                pd.rel_y = kFloor1DoorUy / kRefH;
                out.bg_images.push_back(std::move(pd));
            }
        }
    }

    // Layer 1: procedural parabola trampolines (only visible ones).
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
        cmd.dip = (i == 0) ? left_tramp_dip : right_tramp_dip;
        cmd.color = (i == 0) ? left_tramp_color : right_tramp_color;
        out.bg_trampolines.push_back(cmd);
    }

    // Layer 1: tutorial texts & copyright inside the scrolled house playfield.
    if (title_text) {
        out.bg_texts.push_back(TextDrawCmd{
            title_text, static_cast<double>(title_col) / kCols - scroll_rel_x, 19.0 / kRows, kWhite});
    }
    if (score_num) {
        out.bg_texts.push_back(TextDrawCmd{
            score_num, 10.0 / kCols - scroll_rel_x, 21.0 / kRows, kYellow});
        out.bg_texts.push_back(TextDrawCmd{
            "PTS.", 13.0 / kCols - scroll_rel_x, 21.0 / kRows, kGreen});
    }
    if (green_subtext) {
        out.bg_texts.push_back(TextDrawCmd{
            green_subtext, static_cast<double>(green_sub_col) / kCols - scroll_rel_x, 21.0 / kRows, kGreen});
    }
    if (show_copyright) {
        out.bg_texts.push_back(TextDrawCmd{
            "\xC2\xA9 1983 NAMCO", 20.0 / kCols - scroll_rel_x, 18.0 / kRows, kWhite});
        out.bg_texts.push_back(TextDrawCmd{
            "ALL RIGHTS RESERVED", 17.0 / kCols - scroll_rel_x, 20.0 / kRows, kWhite});
        ImageDrawCmd namco;
        namco.image = "namco_logo";
        namco.rel_x = 23.0 / kCols - scroll_rel_x;
        namco.rel_y = 22.0 / kRows;
        out.bg_images.push_back(std::move(namco));
    }

    // Layer 2: MAPPY logo, collectible items/scores/multipliers, Mappy, Meowky, and Microwave wave.
    {
        ImageDrawCmd logo;
        logo.image = "mappy_logo";
        logo.rel_x = kLogoUx / kRefW;
        logo.rel_y = kLogoUy / kRefH;
        out.sprites.push_back(std::move(logo));
    }

    if (master_f >= kItemsSpawnFrame) {
        for (const HowtoItem& item : kHowtoItems) {
            if (master_f < item.collect_frame) {
                if (item.pair_blink_start > 0
                    && master_f >= item.pair_blink_start
                    && master_f < item.pair_blink_end
                    && (((master_f - item.pair_blink_start) / 4) & 1) != 0) {
                    continue;
                }
                const double sx = item.wx - scroll_px;
                if (sx + 16.0 > 0.0 && sx < kRefW) {
                    ImageDrawCmd cmd;
                    cmd.image = "items";
                    cmd.frame_index = item.item_type;
                    cmd.frame_w = 16;
                    cmd.rel_x = sx / kRefW;
                    cmd.rel_y = item.uy / kRefH;
                    out.sprites.push_back(std::move(cmd));
                }
            } else if (master_f < item.collect_frame + 121) {
                const double sx = item.score_wx - scroll_px;
                if (sx + 16.0 > 0.0 && sx < kRefW) {
                    ImageDrawCmd cmd;
                    cmd.image = "item_scores";
                    cmd.frame_index = item.item_type;
                    cmd.frame_w = 16;
                    cmd.rel_x = sx / kRefW;
                    cmd.rel_y = item.score_uy / kRefH;
                    out.sprites.push_back(std::move(cmd));
                }
                if (item.mult_badge >= 0 && master_f < item.collect_frame + 120) {
                    const double mx = (item.score_wx + 16.0) - scroll_px;
                    if (mx + 16.0 > 0.0 && mx < kRefW) {
                        const int f_off = (item.mult_badge == 2) ? 3 : 0;
                        const int pal_off = (item.mult_badge == 2) ? 2 : 0;
                        const int pal = ((master_f - item.collect_frame + f_off) / 4 + pal_off) % 3;
                        ImageDrawCmd mcmd;
                        mcmd.image = "multipliers";
                        mcmd.frame_index = item.mult_badge * 3 + pal;
                        mcmd.frame_w = 16;
                        mcmd.rel_x = mx / kRefW;
                        mcmd.rel_y = item.score_uy / kRefH;
                        out.sprites.push_back(std::move(mcmd));
                    }
                }
            }
        }
    }

    if (show_mappy) {
        const double sx = mappy_wx - scroll_px;
        if (sx + 16.0 > 0.0 && sx < kRefW) {
            ImageDrawCmd mappy;
            mappy.image = "mappy";
            mappy.frame_index = mappy_sp;
            mappy.frame_w = 16;
            mappy.rel_x = sx / kRefW;
            mappy.rel_y = mappy_uy / kRefH;
            mappy.flip_h = mappy_flip_h;
            out.sprites.push_back(std::move(mappy));
        }
    }
    if (show_meowky) {
        const double sx = meowky_wx - scroll_px;
        if (sx + 16.0 > 0.0 && sx < kRefW) {
            ImageDrawCmd meowky;
            meowky.image = "meowky";
            meowky.frame_index = meowky_sp;
            meowky.frame_w = 16;
            meowky.rel_x = sx / kRefW;
            meowky.rel_y = meowky_uy / kRefH;
            out.sprites.push_back(std::move(meowky));
        }
    }
    if (show_microwave) {
        const double sx = microwave_wx - scroll_px;
        if (sx + 16.0 > 0.0 && sx < kRefW) {
            ImageDrawCmd mw;
            mw.image = "microwave";
            mw.frame_index = microwave_pal;
            mw.frame_w = 16;
            mw.rel_x = sx / kRefW;
            mw.rel_y = 224.0 / kRefH;
            out.sprites.push_back(std::move(mw));
        }
    }

    // Layer 3: top & bottom HUD.
    emit_hud(out);
}

}  // namespace mappy
