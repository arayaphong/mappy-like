#include "scenes/bonus_round_scene.hpp"

#include "core/constants.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <iomanip>
#include <sstream>

namespace mappy {

namespace {

struct Vec2d {
    double x;
    double y;
};

constexpr RgbColor kCyan{0x00, 0xDE, 0xFF};

// Title colours: text colours 0..7 in turn (green, blue, yellow, red, blue, red, green, white).
constexpr std::array<RgbColor, 8> kBonusTitleColors = {{
    colors::kGreen,
    colors::kBlue,
    colors::kYellow,
    colors::kRed,
    colors::kBlue,
    colors::kRed,
    colors::kGreen,
    colors::kIceWhite,
}};


// 9 trampoline shafts across Bonus Round (48 px pitch).
constexpr std::array<double, 9> kShaftCenterWx = {
    28.0, 76.0, 124.0, 172.0, 220.0, 268.0, 316.0, 364.0, 412.0,
};

constexpr double kBonusCamLeftStopWx = 105.0;
constexpr double kBonusCamRightStopWx = 337.0;
constexpr double kBonusCamMaxScrollPx = 232.0;

struct BonusTrampolineDef {
    std::size_t shaft_idx;
    double wx;
    double uy;
};

constexpr std::array<BonusTrampolineDef, 12> kBonusTrampolines = {{
    {8, 400.0, 245.0},
    {7, 352.0, 245.0},
    {6, 304.0, 245.0},
    {5, 256.0, 245.0},
    {4, 208.0, 245.0},
    {3, 160.0, 245.0},
    {2, 112.0, 245.0},
    {1,  64.0, 245.0},
    {8, 400.0, 141.0},
    {5, 256.0, 157.0},
    {2, 112.0, 173.0},
    {0,  16.0, 125.0},
}};

// 8 common balloons (index 0 is the 32x32 Goro balloon; uy includes +16 screen offset).
constexpr std::array<Vec2d, 8> kCommonBalloons = {{
    { 20.0, 208.0},
    {412.0,  40.0},
    {408.0, 152.0},
    {340.0, 152.0},
    {268.0, 168.0},
    {196.0, 176.0},
    { 24.0,  32.0},
    { 76.0,  48.0},
}};

// Bonus course variant (0..3 across the 4-bonus-round cycle: rounds 3, 7, 11, 15, ...):
int bonus_course_variant(int round_number) {
    const int cycle = std::max(0, (round_number - 3) / 4);
    return cycle % 4;
}

// Secondary 8-balloon formation: variant 0 uses kFirstSetBalloons; variants 1..3 use kSecondSetBalloons.
constexpr std::array<Vec2d, 8> kFirstSetBalloons = {{
    {364.0,  64.0},
    {312.0,  48.0},
    {264.0,  64.0},
    {220.0,  48.0},
    {168.0,  40.0},
    {156.0,  96.0},
    {128.0,  64.0},
    { 32.0,  56.0},
}};

constexpr std::array<Vec2d, 8> kSecondSetBalloons = {{
    {364.0,  40.0},
    {320.0,  72.0},
    {272.0,  40.0},
    {232.0,  88.0},
    {176.0,  64.0},
    {120.0,  40.0},
    {124.0, 184.0},
    { 76.0, 120.0},
}};

// 24-step horizontal shaft-to-shaft leap trajectory (dx = +48, dy = -9), precomputed per step.
constexpr std::array<Vec2d, 25> kLeapArc = {{
    { 0.0,  0.0}, { 2.0, -3.0}, { 4.0, -6.0}, { 6.0, -8.0}, { 8.0, -10.0},
    {10.0, -12.0}, {12.0, -14.0}, {14.0, -15.0}, {16.0, -16.0}, {18.0, -17.0},
    {20.0, -18.0}, {22.0, -19.0}, {24.0, -19.0}, {26.0, -19.0}, {28.0, -19.0},
    {30.0, -19.0}, {32.0, -19.0}, {34.0, -18.0}, {36.0, -17.0}, {38.0, -16.0},
    {40.0, -15.0}, {42.0, -14.0}, {44.0, -13.0}, {46.0, -11.0}, {48.0, -9.0},
}};

// 6-step brick wall rebound trajectory back toward origin shaft (dx = -12, dy = +4).
constexpr std::array<Vec2d, 7> kWallReboundArc = {{
    { 0.0, 0.0}, {-2.0, 0.0}, {-4.0, 0.0}, {-6.0, 0.0}, {-8.0, 1.0}, {-10.0, 2.0}, {-12.0, 4.0},
}};

// The ceiling bounce, one point a step from the height where the ceiling was met (as in the
// house); the fall then starts 1 px lower.
constexpr std::array<double, 11> kCeilingBounceDy = {
    -2.0, -3.0, -4.0, -5.0, -5.0, -5.0, -5.0, -4.0, -3.0, -2.0, 0.0,
};
// The ceiling is met when Mappy is at or above this height before a rising step.
constexpr double kCeilingMeetUy = 40.0;
// He lands on a trampoline once a falling step reaches this far above its line.
constexpr double kTrampolineContactDy = 21.0;
constexpr int kTrampolineLandPoints = 10;
// Through a torn trampoline: the landing step sinks 3 from the contact height, the next 2.
constexpr double kTearFirstDy = 3.0;
constexpr double kTearSecondDy = 2.0;

constexpr double kShaftSpeedPxPerSec = 2.0 / kSimStepSec;

// Positions are the course's own x; the pictures sit 1 px left (Mappy, Goro) or right (balloons).
constexpr double kActorDrawDx = -1.0;
constexpr double kBalloonDrawDx = 1.0;

// In bonus course variants 2 and 3 (rounds 11, 15, 27, ...), balloon 3 shifts position.
constexpr Vec2d kMovedBalloon3 = {220.0, 56.0};

// Intro card (from the step the title appears).
constexpr double kIntroTotalSec = 256.0 * kSimStepSec;
constexpr double kIntroStingTextSec = 46.0 * kSimStepSec;
constexpr double kIntroStingIconSec = 48.0 * kSimStepSec;
constexpr double kIntroStingTailSec = 48.0 * kSimStepSec;
constexpr double kIntroBeforeTextSec = 94.0 * kSimStepSec;
constexpr double kIntroBeforeIconSec = 96.0 * kSimStepSec;
constexpr double kIntroBeforeTailSec = 96.0 * kSimStepSec;
constexpr double kIntroColorStartSec = 100.0 * kSimStepSec;
constexpr double kIntroColorStepSec = 4.0 * kSimStepSec;
constexpr int kIntroColorSteps = 24;
// The text goes first, the two pictures one step later.
constexpr double kIntroTextClearSec = 254.0 * kSimStepSec;
constexpr double kIntroBlankSec = 255.0 * kSimStepSec;
// Course shown, Mappy held; he drops one shaft step at kPreStartNudgeSec.
constexpr double kPreStartSec = 157.0 * kSimStepSec;
constexpr double kPreStartNudgeSec = 95.0 * kSimStepSec;
constexpr double kPreStartSpritesSec = 50.0 * kSimStepSec;
// Mappy shows from the step after his first drop.
constexpr double kPreStartMappyShownSec = 96.0 * kSimStepSec;

// Goro's run after his balloon pops: 1 to 4 calls (by course variant 0..3), one every 38 steps,
// each 27 steps long. Goro climbs his shaft (hops one shaft right first in variant 3);
// reaching the top during the last call, he pops balloon 6 (or 7 after the hop).
constexpr int kGoroCallSpacingSteps = 38;
constexpr int kGoroCallLengthSteps = 27;
constexpr double kGoroStartWx = 28.0;
constexpr double kGoroStartUy = 208.0;
constexpr double kGoroTopUy = 40.0;
constexpr double kGoroHopEndDy = -8.0;
constexpr double kGoroCatchUy = 225.0;
constexpr double kGoroHopFloorUy = 231.0;
constexpr double kBonusPlayMusicSec = 2216.0 * kSimStepSec;
constexpr double kBlink1UpIntervalSec = 16.0 * kSimStepSec;
constexpr double kBalloonBobIntervalSec = 40.0 * kSimStepSec;
// From the end of play to EARNINGS: 46 steps (Goro's run, music over), one more after a fall.
constexpr double kEndPauseSec = 46.0 * kSimStepSec;
constexpr double kEndPauseAfterFallSec = 46.0 * kSimStepSec;

// EARNINGS, steps from its start (the screen cleared).
constexpr int kTallyTitleStep = 2;
constexpr int kTallyRedIconStep = 124;
constexpr int kTallyRedCountStep = 145;
constexpr int kTallyRedPointsStep = 166;
constexpr int kTallyGoroIconStep = 228;
constexpr int kTallyGoroLineStep = 238;
constexpr int kTallyGoroCountStep = 259;
constexpr int kTallyGoroPointsStep = 280;
constexpr int kTallyPerfectLineStep = 341;
constexpr int kTallyPerfectPointsStep = 362;
constexpr int kTallyTotalLineStep = 423;
constexpr int kTallyTotalPointsStep = 444;
constexpr int kTallyAwardStep = 486;
constexpr int kTallySecretStep = 486;
constexpr int kSecretComplete = 9;
constexpr int kSecretRound = 11;
constexpr int kTallyNextRoundStep = 577;
constexpr int kTallyClearStep = 578;  // text gone, the icons (sprites) shown one step more
constexpr int kTallyEndStep = 580;
constexpr int kRedBalloonPoints = 200;
constexpr int kGoroBalloonPoints = 2000;
constexpr int kPerfectPoints = 5000;

// Balloon hit box around Mappy: dy -8..8, dx -8..7 (Goro's balloon -16..15).
constexpr double kBalloonHitDy = 8.0;
constexpr double kBalloonHitDxLow = -8.0;
constexpr double kBalloonHitDxHigh = 7.0;
constexpr double kGoroBalloonHitDxLow = -16.0;
constexpr double kGoroBalloonHitDxHigh = 15.0;

bool is_wall_column(int col) {
    return col >= 1 && col <= 55 && (col % 6) == 1;
}

bool wall_gap_open_at_row(int col, int row) {
    switch (col) {
        case 7:
            return (row >= 6 && row <= 10) || (row >= 18 && row <= 26);
        case 13:
            return row >= 22 && row <= 26;
        case 19:
            return row >= 6 && row <= 14;
        case 25:
            return row >= 14 && row <= 22;
        case 31:
            return (row >= 6 && row <= 14) || (row >= 18 && row <= 22);
        case 37:
            return row >= 10 && row <= 14;
        case 43:
            return row >= 14 && row <= 22;
        case 49:
            return (row >= 6 && row <= 10) || (row >= 22 && row <= 26);
        default:
            return false;
    }
}

bool wall_anchor_at_row(int col, int row) {
    switch (col) {
        case 1:
        case 7:
            return row == 12 || row == 13;
        case 13:
        case 19:
            return row == 18 || row == 19;
        case 31:
        case 37:
            return row == 16 || row == 17;
        case 49:
        case 55:
            return row == 14 || row == 15;
        default:
            return false;
    }
}

bool cell_blocks_upper(int col, int row) {
    if (!is_wall_column(col) || row < 2 || row > 26) {
        return false;
    }
    return !wall_gap_open_at_row(col, row) && !wall_anchor_at_row(col, row);
}

bool cell_blocks_lower(int col, int row) {
    if (col < 0 || col > 55 || row < 1 || row > 31) {
        return false;
    }
    if (row == 1 && col >= 1 && col <= 55) {
        return true;
    }
    if (is_wall_column(col)) {
        return !wall_gap_open_at_row(col, row);
    }
    if (col == 0 || col == 2 || col == 6) {
        return row >= 28;
    }
    if (col >= 8 && col <= 54 && ((col % 6) == 0 || (col % 6) == 2)) {
        return row >= 29;
    }
    return false;
}

bool is_leap_blocked_by_wall(double wx, double uy, int dir) {
    const int x_check = static_cast<int>(std::floor(wx + 1e-6)) + (dir > 0 ? 15 : 0);
    const int col = x_check / 8;
    const int row = (static_cast<int>(std::floor(uy + 1e-6)) - 16) / 8;
    return cell_blocks_upper(col, row) || cell_blocks_lower(col, row + 1);
}

}  // namespace

void BonusRoundScene::start_bonus(int round_number,
                                  int score_1up,
                                  int high_score,
                                  int credits,
                                  int reserve_lives,
                                  int bonus_lives_given) {
    hud_ = HudState{};
    hud_.score_1up = score_1up;
    hud_.high_score = std::max(high_score, score_1up);
    hud_.credits = std::clamp(credits, 0, 99);
    hud_.round_number = std::clamp(round_number, 1, 99);
    course_round_ = hud_.round_number;
    hud_.reserve_lives = std::max(0, reserve_lives);
    hud_.show_lives = true;
    hud_.show_1up_label = true;
    hud_.score_enabled = true;

    hud_.bonus_lives_given = bonus_lives_given;
    live_move_x_ = 0;
    finished_ = false;
    phase_ = Phase::Intro;
    prestart_nudged_ = false;
    scene_sec_ = 0.0;
    phase_sec_ = 0.0;
    play_elapsed_sec_ = 0.0;
    play_remaining_sec_ = kBonusPlayMusicSec;
    red_popped_ = 0;
    goro_popped_ = false;
    goro_count_ = 0;
    is_perfect_ = false;
    tally_awarded_ = false;
    tally_music_started_ = false;
    end_pause_sec_ = kEndPauseSec;
    total_bonus_pts_ = 0;

    pending_sfx_.clear();
    next_step_sfx_.clear();
    pending_rumble_.clear();
    // The tune starts the step after the card is drawn.
    next_step_sfx_.emplace_back("bgm_bonus_intro");

    setup_course();
}

void BonusRoundScene::reset() {
    start_bonus(3, 0, 20000, 0, 2, 0);
}

void BonusRoundScene::set_player_controls(const PlayerInput& raw_input) {
    live_move_x_ = raw_input.move_x;
}

void BonusRoundScene::note_buttons(bool door, bool start1, bool start2) {
    // A secret sequence during play: the door button 3 times, 1P start 3 times, 2P start 3 times.
    // Any other press starts it again; one more 2P start after the ninth spoils it too.
    if (phase_ != Phase::Playing) {
        return;
    }
    if (secret_count_ > kSecretComplete) {
        secret_count_ = 0;
        return;
    }
    const bool expected = (secret_count_ < 3) ? door : (secret_count_ < 6) ? start1 : start2;
    if (expected) {
        ++secret_count_;
    } else if (door || start1 || start2) {
        secret_count_ = 0;
    }
}

void BonusRoundScene::add_coins(int count) {
    if (count <= 0) {
        return;
    }
    hud_.credits = std::clamp(hud_.credits + count, 0, 99);
    pending_sfx_.emplace_back("sfx_coin");
}

void BonusRoundScene::test_pop_goro_balloon() {
    if (phase_ != Phase::Playing || balloons_.empty() || balloons_[0].popped) {
        return;
    }
    balloons_[0].popped = true;
    goro_popped_ = true;
    goro_count_ = 1;
    pending_sfx_.emplace_back("sfx_item");
    pending_sfx_.emplace_back("stop:bgm_bonus_play");
    start_goro_run();
}

void BonusRoundScene::test_pop_red_balloons(int count, bool count_goro) {
    if (count_goro) {
        goro_popped_ = true;
        goro_count_ = 1;
    }
    for (Balloon& b : balloons_) {
        if (count <= 0) {
            break;
        }
        if (!b.is_goro && !b.popped) {
            b.popped = true;
            ++red_popped_;
            --count;
        }
    }
}

void BonusRoundScene::test_set_pop_count(int total, bool goro) {
    goro_popped_ = goro;
    goro_count_ = goro ? 1 : 0;
    red_popped_ = std::max(0, total - goro_count_);
}

void BonusRoundScene::test_set_course_round(int round_number) {
    if (phase_ != Phase::Intro) {
        return;
    }
    course_round_ = std::clamp(round_number, 1, 99);
    setup_course();
}

void BonusRoundScene::setup_course() {
    trampolines_.clear();
    for (const BonusTrampolineDef& def : kBonusTrampolines) {
        trampolines_.emplace_back(def.wx + 6.0, def.uy, 28.0);
    }

    balloons_.clear();
    for (std::size_t i = 0; i < kCommonBalloons.size(); ++i) {
        balloons_.push_back({kCommonBalloons[i].x, kCommonBalloons[i].y, i == 0, false});
    }
    const int variant = bonus_course_variant(course_round_);
    if (variant >= 2) {
        balloons_[3].wx = kMovedBalloon3.x;
        balloons_[3].uy = kMovedBalloon3.y;
    }
    const auto& alt_set = (variant == 0) ? kFirstSetBalloons : kSecondSetBalloons;
    for (const Vec2d& pt : alt_set) {
        balloons_.push_back({pt.x, pt.y, false, false, 1});
    }

    shaft_idx_ = 8;
    active_tramp_idx_ = 0;
    mappy_wx_ = kShaftCenterWx[shaft_idx_];
    mappy_uy_ = 96.0;
    goro_wx_ = kGoroStartWx;
    goro_uy_ = kGoroStartUy;
    mappy_facing_right_ = false;
    mappy_state_ = MappyState::ShaftFall;
    state_sec_ = 0.0;
    ceil_base_uy_ = 36.0;
    ceiling_step_ = 0;
    anim_count_ = 0;
    mappy_pose_ = 4;
    fall_start_pending_ = false;
    tear_steps_left_ = -1;
    play_step_accum_sec_ = 0.0;
    arc_origin_wx_ = mappy_wx_;
    arc_origin_uy_ = mappy_uy_;
    arc_dir_ = -1;
    arc_step_ = 0;

    camera_.reset(232.0);
    camera_.lock_at(232.0);
}

void BonusRoundScene::award_points(int points) {
    if (points <= 0) {
        return;
    }
    if (add_score(hud_, points)) {
        pending_sfx_.emplace_back("sfx_extra_life");
    }
}

void BonusRoundScene::update_camera() {
}

void BonusRoundScene::check_balloon_pops() {
    // One pop a step at most, the first balloon in the list that Mappy touches.
    for (Balloon& b : balloons_) {
        if (b.popped) {
            continue;
        }
        const double dy = b.uy - mappy_uy_;
        const double dx = b.wx - mappy_wx_;
        const double dx_low = b.is_goro ? kGoroBalloonHitDxLow : kBalloonHitDxLow;
        const double dx_high = b.is_goro ? kGoroBalloonHitDxHigh : kBalloonHitDxHigh;
        if (std::abs(dy) > kBalloonHitDy + 1e-6 || dx < dx_low - 1e-6 || dx >= dx_high + 1.0 - 1e-6) {
            continue;
        }
        b.popped = true;
        pending_sfx_.emplace_back("sfx_item");
        if (b.is_goro) {
            goro_popped_ = true;
            goro_count_ = 1;
            pending_sfx_.emplace_back("stop:bgm_bonus_play");
            start_goro_run();
            return;
        }
        ++red_popped_;
        // A pop while bouncing up stops the climb: Mappy falls again from the next step.
        if (mappy_state_ == MappyState::TrampolineRise) {
            mappy_state_ = MappyState::ShaftFall;
            state_sec_ = 0.0;
            fall_start_pending_ = true;
        }
        return;
    }
}

void BonusRoundScene::begin_rise() {
    // The dip is over: he holds this step and rises from the next.
    mappy_state_ = MappyState::TrampolineRise;
    state_sec_ = 0.0;
}

void BonusRoundScene::advance_pose() {
    ++anim_count_;
    if ((anim_count_ % 2) == 0) {
        mappy_pose_ = 4 + ((anim_count_ / 4) % 2);
        mappy_facing_right_ = false;
    }
}

void BonusRoundScene::sync_shaft_idx() {
    shaft_idx_ = static_cast<std::size_t>(
        std::clamp(static_cast<int>(std::lround((mappy_wx_ - 28.0) / 48.0)), 0, 8));
}

void BonusRoundScene::start_shaft_fall_from_arc() {
    mappy_state_ = MappyState::ShaftFall;
    state_sec_ = 0.0;
    fall_start_pending_ = false;
    anim_count_ = 0;
    mappy_uy_ = 2.0 * std::floor(mappy_uy_ / 2.0 + 1e-9) + 2.0;
    mappy_pose_ = 4;
    sync_shaft_idx();
}

void BonusRoundScene::scroll_camera_for_move(int dir, double dx) {
    double scroll = camera_.scroll_px();
    if (dir < 0) {
        if (mappy_wx_ <= kBonusCamLeftStopWx + 1e-6) {
            scroll = 1.0;
        } else if (mappy_wx_ < kBonusCamRightStopWx - 1e-6) {
            scroll = std::max(1.0, scroll - dx);
        }
    } else if (dir > 0) {
        if (mappy_wx_ >= kBonusCamRightStopWx - 1e-6) {
            scroll = kBonusCamMaxScrollPx;
        } else if (mappy_wx_ > kBonusCamLeftStopWx + 1e-6) {
            scroll = std::min(kBonusCamMaxScrollPx, scroll + dx);
        }
    }
    camera_.set_scroll(scroll);
}

void BonusRoundScene::step_mappy(double dt_sec) {
    if (dt_sec <= 0.0) {
        return;
    }
    step_mappy_motion(dt_sec);
    // The trampoline task runs after Mappy each step: it draws the bounce and counts it.
    for (Trampoline& tr : trampolines_) {
        if (tr.task_step()) {
            pending_sfx_.emplace_back("sfx_trampoline");
        }
    }
}

void BonusRoundScene::step_mappy_motion(double dt_sec) {
    switch (mappy_state_) {
        case MappyState::ShaftFall: {
            const int prev_anim_count = anim_count_;
            const int prev_pose = mappy_pose_;
            if (fall_start_pending_) {
                // The fall starts from his height with the low bit cleared, in pose 4, and the
                // pose counter waits a step.
                fall_start_pending_ = false;
                mappy_uy_ = 2.0 * std::floor(mappy_uy_ / 2.0 + 1e-9) + kShaftSpeedPxPerSec * dt_sec;
                mappy_pose_ = 4;
            } else {
                mappy_uy_ += kShaftSpeedPxPerSec * dt_sec;
                advance_pose();
            }

            // Check landing onto any trampoline whose horizontal course span catches Mappy.
            const int mappy_col = static_cast<int>(std::floor(mappy_wx_ + 8.0 + 1e-6)) / 8;
            const int mappy_row = static_cast<int>(std::floor(mappy_uy_ + 1e-6)) / 8;
            for (std::size_t ti = 0; ti < trampolines_.size(); ++ti) {
                Trampoline& tr = trampolines_[ti];
                if (tr.is_broken()) {
                    continue;
                }
                const int tramp_col = static_cast<int>(kBonusTrampolines[ti].wx) / 8;
                const int tramp_row = static_cast<int>(kBonusTrampolines[ti].uy - kTrampolineContactDy) / 8;
                if (mappy_row == tramp_row && mappy_col >= tramp_col && mappy_col <= tramp_col + 3) {
                    award_points(kTrampolineLandPoints);  // the torn landing scores too
                    // The landing step is a dip step: the pose counter does not count.
                    anim_count_ = prev_anim_count;
                    mappy_pose_ = prev_pose;
                    if (tr.bounce_count() >= 3) {
                        // The 4th landing tears the red trampoline: Mappy sinks 3 px, then 2 px,
                        // and falls on through.
                        pending_rumble_.push_back(RumbleEvent::TrampolineBreak);
                        active_tramp_idx_ = ti;
                        mappy_state_ = MappyState::TrampolineDip;
                        state_sec_ = 0.0;
                        tear_steps_left_ = 1;
                        mappy_uy_ += kTearFirstDy;
                        return;
                    }
                    // Trampoline dip trajectory selected from the trampoline's current deflection phase.
                    pending_rumble_.push_back(trampoline_rumble_for_bounce_count(tr.bounce_count()));
                    active_tramp_idx_ = ti;
                    mappy_state_ = MappyState::TrampolineDip;
                    state_sec_ = 0.0;
                    dip_path_.begin(tr, false);
                    const TrampolineDipPath::Step st = dip_path_.step(tr, true, mappy_uy_);
                    mappy_uy_ = st.uy;
                    if (st.ended) {
                        begin_rise();
                    }
                    return;
                }
            }

            // Falling through bottom pit ends the bonus play phase cleanly (no life lost).
            if (mappy_uy_ >= 256.0) {
                mappy_pose_ = 4;  // leaving the course at the bottom he is shown in pose 4
                next_step_sfx_.emplace_back("stop:bgm_bonus_play");
                phase_ = Phase::EndPause;
                phase_sec_ = 0.0;
                end_pause_sec_ = kEndPauseAfterFallSec;
            }
            return;
        }

        case MappyState::TrampolineDip: {
            state_sec_ += dt_sec;
            if (tear_steps_left_ > 0) {
                --tear_steps_left_;
                mappy_uy_ += kTearSecondDy;
                trampolines_[active_tramp_idx_].break_under_mappy();
                return;
            }
            if (tear_steps_left_ == 0) {
                tear_steps_left_ = -1;
                mappy_state_ = MappyState::ShaftFall;
                fall_start_pending_ = true;
                step_mappy_motion(dt_sec);
                return;
            }
            const TrampolineDipPath::Step st = dip_path_.step(trampolines_[active_tramp_idx_], true, mappy_uy_);
            mappy_uy_ = st.uy;
            if (st.ended) {
                begin_rise();
            }
            return;
        }

        case MappyState::TrampolineRise: {
            state_sec_ += dt_sec;
            // The ceiling is looked for before this step's rise.
            if (mappy_uy_ <= kCeilingMeetUy + 1e-6) {
                ceil_base_uy_ = mappy_uy_;
                ceiling_step_ = 0;
                mappy_uy_ = ceil_base_uy_ + kCeilingBounceDy[0];
                mappy_state_ = MappyState::CeilingBounce;
                state_sec_ = 0.0;
                return;
            }
            if (live_move_x_ != 0) {
                mappy_facing_right_ = (live_move_x_ > 0);
                arc_dir_ = (live_move_x_ > 0) ? 1 : -1;
                arc_origin_wx_ = mappy_wx_;
                arc_origin_uy_ = mappy_uy_;
                arc_step_ = 0;
                mappy_state_ = MappyState::LeapArc;
                state_sec_ = 0.0;
                return;
            }
            mappy_uy_ -= kShaftSpeedPxPerSec * dt_sec;
            advance_pose();
            return;
        }

        case MappyState::CeilingBounce: {
            ++ceiling_step_;
            if (ceiling_step_ >= static_cast<int>(kCeilingBounceDy.size())) {
                // The fall starts 1 px below where the bounce ended.
                mappy_state_ = MappyState::ShaftFall;
                state_sec_ = 0.0;
                fall_start_pending_ = true;
                step_mappy_motion(dt_sec);
                return;
            }
            mappy_uy_ = ceil_base_uy_ + kCeilingBounceDy[static_cast<std::size_t>(ceiling_step_)];
            return;
        }

        case MappyState::LeapArc: {
            if (is_leap_blocked_by_wall(mappy_wx_, mappy_uy_, arc_dir_)) {
                arc_origin_wx_ = mappy_wx_;
                arc_origin_uy_ = mappy_uy_;
                arc_step_ = 0;
                mappy_state_ = MappyState::WallRebound;
                state_sec_ = 0.0;
                return;
            }

            ++arc_step_;
            const Vec2d& off = kLeapArc[static_cast<std::size_t>(arc_step_)];
            mappy_wx_ = arc_origin_wx_ + arc_dir_ * off.x;
            mappy_uy_ = arc_origin_uy_ + off.y;
            scroll_camera_for_move(arc_dir_, 2.0);
            sync_shaft_idx();

            if (arc_step_ >= static_cast<int>(kLeapArc.size()) - 1) {
                start_shaft_fall_from_arc();
                return;
            }
            if (mappy_wx_ <= 5.0 || mappy_wx_ >= 435.0) {
                arc_origin_wx_ = mappy_wx_;
                arc_origin_uy_ = mappy_uy_;
                arc_step_ = 0;
                mappy_state_ = MappyState::WallRebound;
                state_sec_ = 0.0;
            }
            return;
        }

        case MappyState::WallRebound: {
            ++arc_step_;
            const Vec2d& off = kWallReboundArc[static_cast<std::size_t>(arc_step_)];
            mappy_wx_ = arc_origin_wx_ + arc_dir_ * off.x;
            mappy_uy_ = arc_origin_uy_ + off.y;
            scroll_camera_for_move(-arc_dir_, 2.0);
            sync_shaft_idx();
            if (arc_step_ >= static_cast<int>(kWallReboundArc.size()) - 1) {
                start_shaft_fall_from_arc();
            }
            return;
        }
    }
}

void BonusRoundScene::start_goro_run() {
    const int variant = bonus_course_variant(course_round_);
    goro_calls_ = 1 + variant;
    goro_hops_ = (variant == 3);
    goro_target_balloon_ = (variant == 0) ? -1 : (goro_hops_ ? 7 : 6);
    goro_step_ = 0;
    goro_step_accum_sec_ = 0.0;
    goro_wx_ = kGoroStartWx;
    goro_uy_ = kGoroStartUy;
    goro_motion_ = goro_hops_ ? GoroMotion::Hop : GoroMotion::Rise;
    pending_sfx_.emplace_back("sfx_bonus_goro");
    phase_ = Phase::GoroReveal;
    phase_sec_ = 0.0;
}

void BonusRoundScene::end_goro_run() {
    phase_ = Phase::EndPause;
    phase_sec_ = 0.0;
    end_pause_sec_ = kEndPauseSec;
}

void BonusRoundScene::step_goro_run() {
    ++goro_step_;
    const int last_call_start = kGoroCallSpacingSteps * (goro_calls_ - 1);

    if (goro_step_ < last_call_start) {
        if (goro_step_ % kGoroCallSpacingSteps == 0) {
            pending_sfx_.emplace_back("sfx_bonus_goro");
        }
    } else if (goro_step_ == last_call_start && goro_calls_ > 1) {
        pending_sfx_.emplace_back("sfx_bonus_goro");
    }

    const double shaft_step = kShaftSpeedPxPerSec * kSimStepSec;
    switch (goro_motion_) {
        case GoroMotion::Hop: {
            // The hop starts one step after the balloon pops.
            const int i = goro_step_ - 1;
            if (i >= 1) {
                const Vec2d off = kLeapArc[static_cast<std::size_t>(std::min<int>(i, kLeapArc.size() - 1))];
                goro_wx_ = kGoroStartWx + off.x;
                goro_uy_ = kGoroStartUy + off.y;
                if (i >= static_cast<int>(kLeapArc.size()) - 1) {
                    goro_uy_ = kGoroStartUy + kGoroHopEndDy;
                    goro_motion_ = GoroMotion::Fall;
                }
            }
            break;
        }
        case GoroMotion::Fall:
            // Caught by the trampoline below: sinks to its floor, holds one step, then climbs.
            if (goro_uy_ + shaft_step + 1e-6 >= kGoroCatchUy - 1.0) {
                goro_uy_ = kGoroCatchUy;
                goro_motion_ = GoroMotion::Dip;
            } else {
                goro_uy_ += shaft_step;
            }
            break;
        case GoroMotion::Dip:
            if (goro_uy_ + 1e-6 >= kGoroHopFloorUy + shaft_step) {
                goro_uy_ = kGoroHopFloorUy;
                goro_motion_ = GoroMotion::Rise;
            } else {
                goro_uy_ += shaft_step;
            }
            break;
        case GoroMotion::Rise:
            // The climb starts one step after the balloon pops (matching Hop).
            if (goro_step_ >= 2) {
                goro_uy_ = std::max(kGoroTopUy - 1.0, goro_uy_ - shaft_step);
            }
            break;
    }
    if (goro_step_ >= last_call_start) {
        if (goro_uy_ <= kGoroTopUy + 1e-6) {
            const int popped_total = red_popped_ + (goro_popped_ ? 1 : 0);
            if (goro_target_balloon_ >= 0 && popped_total < 16) {
                Balloon& target = balloons_[static_cast<std::size_t>(goro_target_balloon_)];
                if (!target.popped) {
                    target.popped = true;
                    ++red_popped_;
                    pending_sfx_.emplace_back("sfx_item");
                }
            }
            end_goro_run();
            return;
        }
        if (goro_step_ >= last_call_start + kGoroCallLengthSteps) {
            end_goro_run();
        }
    }
}

void BonusRoundScene::start_tally() {
    phase_ = Phase::Tally;
    phase_sec_ = 0.0;
    tally_awarded_ = false;
    tally_music_started_ = false;
    show_secret_text_ = (secret_count_ == kSecretComplete && course_round_ == kSecretRound);
    is_perfect_ = (red_popped_ == 15 && goro_popped_);
    total_bonus_pts_ = red_popped_ * kRedBalloonPoints + goro_count_ * kGoroBalloonPoints
        + (is_perfect_ ? kPerfectPoints : 0);
}

int BonusRoundScene::tally_step() const {
    return static_cast<int>(std::floor(phase_sec_ / kSimStepSec + 1e-6));
}

double BonusRoundScene::advance(double dt_sec) {
    if (finished_ || dt_sec <= 0.0) {
        return std::max(0.0, dt_sec);
    }

    // Tune changes queued last step sound now (the game writes them a step after it decides).
    for (std::string& sfx : next_step_sfx_) {
        pending_sfx_.push_back(std::move(sfx));
    }
    next_step_sfx_.clear();

    double remaining = dt_sec;
    while (remaining > kTimeEpsilon && !finished_) {
        const double before = remaining;
        advance_phase(remaining);
        scene_sec_ += before - remaining;
    }

    return finished_ ? std::max(0.0, remaining) : 0.0;
}

bool BonusRoundScene::label_1up_visible() const {
    // The 1UP label blinks on its own 32-step cycle through the whole bonus round.
    int steps = static_cast<int>(std::floor(scene_sec_ / kSimStepSec + 1e-6));
    if (phase_ == Phase::Tally && tally_step() == 0) {
        --steps;  // the step that clears the screen for the tally leaves the label as it was
    }
    const int cycle = static_cast<int>(2.0 * kBlink1UpIntervalSec / kSimStepSec + 0.5);
    const int pos = ((steps - 2) % cycle + cycle) % cycle;
    return pos < cycle / 2;
}

void BonusRoundScene::advance_phase(double& remaining) {
    {
        switch (phase_) {
            case Phase::Intro: {
                const double step_dt = std::min(remaining, std::max(0.0, kIntroTotalSec - phase_sec_));
                phase_sec_ += step_dt;
                remaining -= step_dt;
                if (phase_sec_ + kTimeEpsilon >= kIntroTotalSec) {
                    phase_ = Phase::PreStart;
                    phase_sec_ = 0.0;
                }
                break;
            }

            case Phase::PreStart: {
                double step_dt = std::min(remaining, std::max(0.0, kPreStartSec - phase_sec_));
                if (!prestart_nudged_ && phase_sec_ + kTimeEpsilon < kPreStartNudgeSec) {
                    step_dt = std::min(step_dt, kPreStartNudgeSec - phase_sec_);
                }
                phase_sec_ += step_dt;
                remaining -= step_dt;
                if (!prestart_nudged_ && phase_sec_ + kTimeEpsilon >= kPreStartNudgeSec) {
                    prestart_nudged_ = true;
                    mappy_uy_ += kShaftSpeedPxPerSec * kSimStepSec;
                }
                if (phase_sec_ + kTimeEpsilon >= kPreStartSec) {
                    camera_.unlock();
                    update_camera();
                    next_step_sfx_.emplace_back("bgm_bonus_play");
                    phase_ = Phase::Playing;
                    phase_sec_ = 0.0;
                    play_elapsed_sec_ = 0.0;
                    play_step_accum_sec_ = 0.0;
                    secret_count_ = 0;
                    play_remaining_sec_ = kBonusPlayMusicSec;
                }
                break;
            }

            case Phase::Playing: {
                const double step_dt = std::min(remaining, std::max(0.0, play_remaining_sec_));

                if (step_dt <= kTimeEpsilon) {
                    next_step_sfx_.emplace_back("stop:bgm_bonus_play");
                    phase_ = Phase::EndPause;
                    phase_sec_ = 0.0;
                    end_pause_sec_ = kEndPauseSec;
                    break;
                }

                play_elapsed_sec_ += step_dt;
                play_remaining_sec_ -= step_dt;
                remaining -= step_dt;

                // Mappy moves in whole steps, as the game does.
                play_step_accum_sec_ += step_dt;
                if (play_step_accum_sec_ + kTimeEpsilon >= kSimStepSec) {
                    play_step_accum_sec_ = 0.0;
                    step_mappy(kSimStepSec);
                    update_camera();
                    if (phase_ == Phase::Playing) {
                        check_balloon_pops();
                    }
                }
                if (phase_ == Phase::Playing && play_remaining_sec_ <= kTimeEpsilon) {
                    next_step_sfx_.emplace_back("stop:bgm_bonus_play");
                    phase_ = Phase::EndPause;
                    phase_sec_ = 0.0;
                    end_pause_sec_ = kEndPauseSec;
                }
                break;
            }

            case Phase::GoroReveal: {
                const double step_dt = std::min(remaining, kSimStepSec - goro_step_accum_sec_);
                phase_sec_ += step_dt;
                goro_step_accum_sec_ += step_dt;
                remaining -= step_dt;
                if (goro_step_accum_sec_ + kTimeEpsilon >= kSimStepSec) {
                    goro_step_accum_sec_ = 0.0;
                    step_goro_run();
                }
                break;
            }

            case Phase::EndPause: {
                const double step_dt = std::min(remaining, std::max(0.0, end_pause_sec_ - phase_sec_));
                phase_sec_ += step_dt;
                remaining -= step_dt;
                if (phase_sec_ + kTimeEpsilon >= end_pause_sec_) {
                    start_tally();
                }
                break;
            }

            case Phase::Tally: {
                const double end_sec = kTallyEndStep * kSimStepSec;
                double step_dt = std::min(remaining, std::max(0.0, end_sec - phase_sec_));
                const double music_sec = kTallyTitleStep * kSimStepSec;
                const double award_sec = kTallyAwardStep * kSimStepSec;
                if (!tally_music_started_ && phase_sec_ + kTimeEpsilon < music_sec) {
                    step_dt = std::min(step_dt, music_sec - phase_sec_);
                } else if (!tally_awarded_ && phase_sec_ + kTimeEpsilon < award_sec) {
                    step_dt = std::min(step_dt, award_sec - phase_sec_);
                }
                phase_sec_ += step_dt;
                remaining -= step_dt;
                if (!tally_music_started_ && phase_sec_ + kTimeEpsilon >= music_sec) {
                    tally_music_started_ = true;
                    // The tune starts the step after the title is drawn.
                    next_step_sfx_.emplace_back("bgm_bonus_end");
                }
                if (!tally_awarded_ && phase_sec_ + kTimeEpsilon >= award_sec) {
                    tally_awarded_ = true;
                    award_points(total_bonus_pts_);
                }
                if (phase_sec_ + kTimeEpsilon >= end_sec) {
                    finished_ = true;
                }
                break;
            }
        }
    }
}

void BonusRoundScene::emit_tally(FrameDrawList& out) const {
    const int t = tally_step();
    const std::string times = "\xC3\x97";  // the multiplication sign of the font
    auto icon = [&out](const char* image, int frame_w, double x, double y) {
        ImageDrawCmd cmd;
        cmd.image = image;
        cmd.frame_index = 0;
        cmd.frame_w = frame_w;
        cmd.rel_x = x / kRefW;
        cmd.rel_y = y / kRefH;
        out.sprites.push_back(std::move(cmd));
    };
    auto digit = [](int v) { return std::string(1, static_cast<char>('0' + v)); };

    if (t > kTallyClearStep) {
        return;
    }
    if (t == kTallyClearStep) {
        icon("sprites/balloon_red", 16, 43.0, 82.0);
        icon("sprites/balloon_goro", 32, 31.0, 112.0);
        return;
    }

    if (t >= kTallyTitleStep) {
        put_stage_text(out.fg_texts, 10, 6, colors::kPink, "EARNINGS");
    }
    if (t >= kTallyRedIconStep) {
        icon("sprites/balloon_red", 16, 43.0, 82.0);
        put_stage_text(out.fg_texts, 7, 11, colors::kIceWhite, " 200 " + times);
    }
    if (t >= kTallyRedCountStep) {
        if (red_popped_ >= 10) {
            put_stage_text(out.fg_texts, 14, 11, colors::kYellow, "1");
        }
        put_stage_text(out.fg_texts, 15, 11, colors::kYellow, digit(red_popped_ % 10));
        put_stage_text(out.fg_texts, 17, 11, colors::kIceWhite, "=");
    }
    if (t >= kTallyRedPointsStep) {
        const int hundreds = red_popped_ * 2;  // red points / 100
        if (hundreds >= 10) {
            put_stage_text(out.fg_texts, 19, 11, colors::kRed, digit(hundreds / 10));
        }
        put_stage_text(out.fg_texts, 20, 11, colors::kRed, digit(hundreds % 10) + "00");
    }
    if (t >= kTallyGoroIconStep) {
        icon("sprites/balloon_goro", 32, 31.0, 112.0);
    }
    if (t >= kTallyGoroLineStep) {
        put_stage_text(out.fg_texts, 7, 16, colors::kIceWhite, " 2000 " + times);
    }
    if (t >= kTallyGoroCountStep) {
        put_stage_text(out.fg_texts, 15, 16, colors::kYellow, digit(goro_count_));
        put_stage_text(out.fg_texts, 17, 16, colors::kIceWhite, "=");
    }
    if (t >= kTallyGoroPointsStep) {
        if (goro_popped_) {
            put_stage_text(out.fg_texts, 19, 16, colors::kBlue, "2");
        }
        put_stage_text(out.fg_texts, 20, 16, colors::kBlue, "000");
    }
    if (t >= kTallyPerfectLineStep) {
        put_stage_text(out.fg_texts, 4, 21, colors::kIceWhite, "PERFECT GAME");
        put_stage_text(out.fg_texts, 17, 21, colors::kIceWhite, "=");
    }
    if (t >= kTallyPerfectPointsStep) {
        if (is_perfect_) {
            put_stage_text(out.fg_texts, 19, 21, colors::kYellow, "5");
        }
        put_stage_text(out.fg_texts, 20, 21, colors::kYellow, "000");
    }
    if (t >= kTallyTotalLineStep) {
        put_stage_text(out.fg_texts, 11, 27, colors::kOrange, "TOTAL");
        put_stage_text(out.fg_texts, 17, 27, colors::kIceWhite, "=");
    }
    if (show_secret_text_ && t >= kTallySecretStep) {
        put_stage_text(out.fg_texts, 7, 31, colors::kIceWhite, "\xC2\xA9 1983 NAMCO");
        put_stage_text(out.fg_texts, 4, 33, colors::kIceWhite, "ALL RIGHTS RESERVED");
    }
    if (t >= kTallyTotalPointsStep) {
        if (total_bonus_pts_ >= 10000) {
            put_stage_text(out.fg_texts, 19, 27, colors::kGreen, "10000");
        } else {
            const int thousands = (total_bonus_pts_ / 1000) % 10;
            if (thousands != 0) {
                put_stage_text(out.fg_texts, 19, 27, colors::kGreen, digit(thousands));
            }
            put_stage_text(out.fg_texts, 20, 27, colors::kGreen, digit((total_bonus_pts_ / 100) % 10) + "00");
        }
    }
}

int BonusRoundScene::select_mappy_sprite() const {
    switch (mappy_state_) {
        case MappyState::ShaftFall:
        case MappyState::TrampolineDip:
        case MappyState::CeilingBounce:
        case MappyState::TrampolineRise:
            return mappy_pose_;
        case MappyState::LeapArc:
        case MappyState::WallRebound:
            return 7;
    }
    return 4;
}

void BonusRoundScene::drain_sfx(std::vector<std::string>& out) {
    for (std::string& sfx : pending_sfx_) {
        out.push_back(std::move(sfx));
    }
    pending_sfx_.clear();
}

void BonusRoundScene::drain_rumble(std::vector<RumbleEvent>& out) {
    for (RumbleEvent ev : pending_rumble_) {
        out.push_back(ev);
    }
    pending_rumble_.clear();
}

const char* BonusRoundScene::phase_name() const {
    switch (phase_) {
        case Phase::Intro: return "bonus_intro";
        case Phase::PreStart: return "bonus_pre_start";
        case Phase::Playing: return "bonus_playing";
        case Phase::GoroReveal: return "bonus_goro_reveal";
        case Phase::EndPause: return "bonus_end_pause";
        case Phase::Tally: return "bonus_tally";
    }
    return "unknown";
}

const char* BonusRoundScene::mappy_state_name() const {
    switch (mappy_state_) {
        case MappyState::ShaftFall: return "shaft_fall";
        case MappyState::TrampolineDip: return "trampoline_dip";
        case MappyState::TrampolineRise: return "trampoline_rise";
        case MappyState::CeilingBounce: return "ceiling_bounce";
        case MappyState::LeapArc: return "leap_arc";
        case MappyState::WallRebound: return "wall_rebound";
    }
    return "unknown";
}

int BonusRoundScene::balloons_remaining() const {
    int count = 0;
    for (const Balloon& b : balloons_) {
        if (!b.popped) {
            ++count;
        }
    }
    return count;
}

void BonusRoundScene::collect_draw_commands(FrameDrawList& out) const {
    out.clear();
    HudState hud = hud_;
    hud.show_1up_label = label_1up_visible();
    if (phase_ == Phase::Tally && tally_step() >= kTallyNextRoundStep) {
        hud.round_number = std::min(course_round_ + 1, 99);  // the round flags move on before the card
    }
    emit_hud(out, hud);

    if (phase_ == Phase::Intro) {
        if (phase_sec_ + kTimeEpsilon >= kIntroBlankSec) {
            return;
        }
        const bool text_on = phase_sec_ + kTimeEpsilon < kIntroTextClearSec;
        int col_step = 0;
        if (phase_sec_ + kTimeEpsilon >= kIntroColorStartSec) {
            col_step = std::min(kIntroColorSteps,
                                1 + static_cast<int>(std::floor(
                                        (phase_sec_ - kIntroColorStartSec) / kIntroColorStepSec + 1e-6)));
        }
        if (text_on) {
            put_stage_text(out.fg_texts, 9, 8,
                       kBonusTitleColors[static_cast<std::size_t>(col_step) % kBonusTitleColors.size()],
                           "BONUS ROUND");
        }

        if (text_on && phase_sec_ + kTimeEpsilon >= kIntroStingTextSec) {
            put_stage_text(out.fg_texts, 10, 16, colors::kIceWhite, "STING");
        }
        if (phase_sec_ + kTimeEpsilon >= kIntroStingIconSec) {
            ImageDrawCmd b_icon;
            b_icon.image = "sprites/balloon_red";
            b_icon.frame_index = 0;
            b_icon.frame_w = 16;
            b_icon.rel_x = 126.0 / kRefW;
            b_icon.rel_y = 124.0 / kRefH;
            out.sprites.push_back(std::move(b_icon));
        }
        if (text_on && phase_sec_ + kTimeEpsilon >= kIntroStingTailSec) {
            put_stage_text(out.fg_texts, 18, 16, colors::kIceWhite, "S");
        }
        if (text_on && phase_sec_ + kTimeEpsilon >= kIntroBeforeTextSec) {
            put_stage_text(out.fg_texts, 8, 19, colors::kPink, "BEFORE");
        }
        if (phase_sec_ + kTimeEpsilon >= kIntroBeforeIconSec) {
            ImageDrawCmd note_icon;
            note_icon.image = "ui/music_note";
            note_icon.frame_index = 0;
            note_icon.frame_w = 16;
            note_icon.rel_x = 115.0 / kRefW;
            note_icon.rel_y = 145.0 / kRefH;
            out.sprites.push_back(std::move(note_icon));
        }
        if (text_on && phase_sec_ + kTimeEpsilon >= kIntroBeforeTailSec) {
            put_stage_text(out.fg_texts, 17, 19, colors::kPink, "ENDS");
        }
        return;
    }

    // On the tally's first step the course is gone but the sprites still show for one more step.
    const bool sprites_only = (phase_ == Phase::Tally && tally_step() == 0);
    if (phase_ == Phase::Tally && !sprites_only) {
        emit_tally(out);
        return;
    }

    if (!sprites_only) {
        // Playfield rendering for PreStart / Playing / GoroReveal / EndPause:
        ImageDrawCmd stage_bg;
        stage_bg.image = "house/bonus_stage";
        stage_bg.rel_x = -camera_.scroll_rel_x();
        stage_bg.rel_y = 16.0 / kRefH;
        out.bg_images.push_back(std::move(stage_bg));

        for (const Trampoline& tr : trampolines_) {
            tr.emit_draw(out, camera_);
        }
    }
    if (phase_ == Phase::PreStart && phase_sec_ + kTimeEpsilon < kPreStartSpritesSec) {
        return;
    }

    // Mappy is the game's first sprite, then Goro (already behind his balloon), then the balloons.
    const double mappy_scroll = (camera_.scroll_px() <= 1.0 + 1e-6)
        ? std::max(Camera::kPlayerMinScrollPx, mappy_wx_ - (kBonusCamLeftStopWx + 1.0))
        : camera_.snapped_scroll_px();
    const double msx = mappy_wx_ + kActorDrawDx - mappy_scroll;
    const bool mappy_held_hidden = phase_ == Phase::PreStart && phase_sec_ + kTimeEpsilon < kPreStartMappyShownSec;
    if (!mappy_held_hidden && msx + 16.0 > 0.0 && msx < kRefW) {
        ImageDrawCmd mappy;
        mappy.image = "sprites/mappy";
        mappy.frame_index = select_mappy_sprite();
        mappy.frame_w = 16;
        mappy.rel_x = msx / kRefW;
        mappy.rel_y = Camera::to_rel_y(mappy_uy_);
        mappy.flip_h = mappy_facing_right_;
        out.sprites.push_back(std::move(mappy));
    }

    if (phase_ == Phase::Playing || phase_ == Phase::GoroReveal || phase_ == Phase::EndPause ||
        (sprites_only && goro_popped_)) {
        const double gsx = camera_.sprite_to_screen_x(goro_wx_ + kBalloonDrawDx);
        if (gsx + 16.0 > 0.0 && gsx < kRefW) {
            ImageDrawCmd goro;
            goro.image = "sprites/goro";
            goro.frame_index = (phase_ == Phase::Playing || (phase_ == Phase::GoroReveal && goro_step_ < 2))
                ? 8
                : (5 - ((std::max(0, goro_step_ - 2) / 4) & 1));
            goro.frame_w = 16;
            goro.rel_x = gsx / kRefW;
            goro.rel_y = Camera::to_rel_y(goro_uy_);
            out.sprites.push_back(std::move(goro));
        }
    }

    // The balloons swing every 40 steps of play, shown a step after the count.
    const double bob_sec = std::max(0.0, play_elapsed_sec_ - kSimStepSec);
    const int bob = static_cast<int>(std::floor(bob_sec / kBalloonBobIntervalSec + 1e-6)) & 1;
    for (const Balloon& b : balloons_) {
        if (b.popped) {
            continue;
        }
        const double sx = camera_.sprite_to_screen_x(b.wx + kBalloonDrawDx);
        const double cull_w = b.is_goro ? 19.0 : 16.0;
        if (sx + cull_w <= 0.0 || sx >= kRefW) {
            continue;
        }
        ImageDrawCmd cmd;
        cmd.image = b.is_goro ? "sprites/balloon_goro" : "sprites/balloon_red";
        cmd.frame_index = b.is_goro ? bob : (bob ^ b.first_frame);
        cmd.frame_w = b.is_goro ? 32 : 16;
        cmd.rel_x = sx / kRefW;
        cmd.rel_y = Camera::to_rel_y(b.uy);
        out.sprites.push_back(std::move(cmd));
    }
}

}  // namespace mappy
