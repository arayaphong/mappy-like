#include "scenes/bonus_round_scene.hpp"

#include "core/constants.hpp"
#include "world/round_difficulty.hpp"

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

constexpr std::array<RgbColor, 8> kBonusTitleColors = {{
    colors::kYellow,
    colors::kRed,
    colors::kGreen,
    kCyan,
    colors::kPink,
    colors::kOrange,
    colors::kCream,
    colors::kBlue,
}};

constexpr std::array<int, 2> kBonusScoreThresholds = {20000, 70000};

// 9 trampoline shafts across Bonus Round (48 px pitch).
constexpr std::array<double, 9> kShaftCenterWx = {
    28.0, 76.0, 124.0, 172.0, 220.0, 268.0, 316.0, 364.0, 412.0,
};

// 8 inner partition walls between shaft[i] and shaft[i+1].
constexpr std::array<double, 8> kInnerWallWx = {
    56.0, 104.0, 152.0, 200.0, 248.0, 296.0, 344.0, 392.0,
};

struct WallGapRange {
    double uy0;
    double uy1;
};

// Open pass-through gaps in each inner wall (8 walls, up to 3 gaps each, terminated by -1).
constexpr std::array<std::array<WallGapRange, 3>, 8> kWallGaps = {{
    {{{ 64.0, 104.0}, {160.0, 200.0}, {192.0, 232.0}}},  // wall 0 (wx=56)
    {{{192.0, 232.0}, { -1.0,  -1.0}, { -1.0,  -1.0}}},  // wall 1 (wx=104)
    {{{ 64.0, 104.0}, { 96.0, 136.0}, { -1.0,  -1.0}}},  // wall 2 (wx=152)
    {{{128.0, 168.0}, {160.0, 200.0}, { -1.0,  -1.0}}},  // wall 3 (wx=200)
    {{{ 64.0, 104.0}, { 96.0, 136.0}, {160.0, 200.0}}},  // wall 4 (wx=248)
    {{{ 96.0, 136.0}, { -1.0,  -1.0}, { -1.0,  -1.0}}},  // wall 5 (wx=296)
    {{{128.0, 168.0}, {160.0, 200.0}, { -1.0,  -1.0}}},  // wall 6 (wx=344)
    {{{ 64.0, 104.0}, {192.0, 232.0}, { -1.0,  -1.0}}},  // wall 7 (wx=392)
}};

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

// Alternate 8 balloons for odd bonus rounds (Bonus #1, #3, ...) vs even bonus rounds (#2, #4, ...).
constexpr std::array<Vec2d, 8> kOddBonusBalloons = {{
    {364.0,  64.0},
    {312.0,  48.0},
    {264.0,  64.0},
    {220.0,  48.0},
    {168.0,  40.0},
    {156.0,  96.0},
    {128.0,  64.0},
    { 32.0,  56.0},
}};

constexpr std::array<Vec2d, 8> kEvenBonusBalloons = {{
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

// 11-step ceiling rebound trajectory.
constexpr std::array<double, 12> kCeilingBounceDy = {
    0.0, -2.0, -3.0, -4.0, -5.0, -5.0, -5.0, -5.0, -4.0, -3.0, -2.0, 0.0,
};

constexpr double kShaftSpeedPxPerSec = 2.0 / kSimStepSec;
constexpr double kLeapDurationSec = 24.0 * kSimStepSec;
constexpr double kWallReboundDurationSec = 6.0 * kSimStepSec;
constexpr double kCeilingBounceDurationSec = 11.0 * kSimStepSec;
constexpr double kDipFallStepSpeed = 2.0 / kSimStepSec;

constexpr double kIntroTotalSec = 229.0 * kSimStepSec;
constexpr double kIntroStingShowSec = 45.0 * kSimStepSec;
constexpr double kIntroBeforeShowSec = 90.0 * kSimStepSec;
constexpr double kIntroColorStepSec = 2.0 * kSimStepSec;
constexpr double kPreStartSec = 60.0 * kSimStepSec;
constexpr double kBonusPlayMusicSec = 2216.0 * kSimStepSec;
constexpr double kBlink1UpIntervalSec = 16.0 * kSimStepSec;
constexpr double kBalloonBobIntervalSec = 40.0 * kSimStepSec;
constexpr double kGoroPopIntervalSec = 30.0 * kSimStepSec;
constexpr double kEndPauseSec = 45.0 * kSimStepSec;

constexpr double kTallyStage1Sec = 60.0 * kSimStepSec;
constexpr double kTallyStage2Sec = 120.0 * kSimStepSec;
constexpr double kTallyStage3Sec = 180.0 * kSimStepSec;
constexpr double kTallyStage4Sec = 240.0 * kSimStepSec;
constexpr double kTallyTotalSec = 360.0 * kSimStepSec;

template <std::size_t N>
double interpolate_1d(const std::array<double, N>& samples, double sample_pos) {
    const double clamped = std::clamp(sample_pos, 0.0, static_cast<double>(N - 1));
    const std::size_t i0 = static_cast<std::size_t>(std::floor(clamped));
    if (i0 + 1 >= N) {
        return samples.back();
    }
    const double frac = clamped - static_cast<double>(i0);
    return samples[i0] + (samples[i0 + 1] - samples[i0]) * frac;
}

template <std::size_t N>
Vec2d interpolate_2d(const std::array<Vec2d, N>& samples, double sample_pos) {
    const double clamped = std::clamp(sample_pos, 0.0, static_cast<double>(N - 1));
    const std::size_t i0 = static_cast<std::size_t>(std::floor(clamped));
    if (i0 + 1 >= N) {
        return samples.back();
    }
    const double frac = clamped - static_cast<double>(i0);
    return {
        samples[i0].x + (samples[i0 + 1].x - samples[i0].x) * frac,
        samples[i0].y + (samples[i0 + 1].y - samples[i0].y) * frac,
    };
}

bool is_wall_gap_open(std::size_t wall_idx, double actor_uy) {
    if (wall_idx >= kWallGaps.size()) {
        return false;
    }
    const double mid_y = actor_uy + 8.0;
    for (const WallGapRange& g : kWallGaps[wall_idx]) {
        if (g.uy0 < 0.0) {
            break;
        }
        if (mid_y >= g.uy0 + 2.0 && mid_y <= g.uy1 - 2.0) {
            return true;
        }
    }
    return false;
}

std::string pad_right_int(int val, int width) {
    std::ostringstream oss;
    oss << std::setw(width) << val;
    return oss.str();
}

}  // namespace

void BonusRoundScene::start_bonus(int round_number,
                                  int score_1up,
                                  int high_score,
                                  int credits,
                                  int reserve_lives,
                                  std::size_t next_bonus_life_idx) {
    hud_ = HudState{};
    hud_.score_1up = score_1up;
    hud_.high_score = std::max(high_score, score_1up);
    hud_.credits = std::clamp(credits, 0, 99);
    hud_.round_number = std::clamp(round_number, 1, 99);
    hud_.reserve_lives = std::max(0, reserve_lives);
    hud_.show_lives = true;
    hud_.show_1up_label = true;
    hud_.score_enabled = true;

    next_bonus_life_idx_ = next_bonus_life_idx;
    live_move_x_ = 0;
    finished_ = false;
    phase_ = Phase::Intro;
    phase_sec_ = 0.0;
    play_elapsed_sec_ = 0.0;
    play_remaining_sec_ = kBonusPlayMusicSec;
    red_popped_ = 0;
    goro_popped_ = false;
    goro_count_ = 0;
    is_perfect_ = false;
    tally_stage_ = 0;
    total_bonus_pts_ = 0;

    pending_sfx_.clear();
    pending_sfx_.emplace_back("bgm_bonus_intro");

    setup_course();
}

void BonusRoundScene::reset() {
    start_bonus(3, 0, 20000, 0, 2, 0);
}

void BonusRoundScene::set_player_controls(const PlayerInput& raw_input) {
    live_move_x_ = raw_input.move_x;
}

void BonusRoundScene::add_coins(int count) {
    if (count <= 0) {
        return;
    }
    hud_.credits = std::clamp(hud_.credits + count, 0, 99);
    pending_sfx_.emplace_back("sfx_coin");
}

void BonusRoundScene::setup_course() {
    trampolines_.clear();
    for (const BonusTrampolineDef& def : kBonusTrampolines) {
        trampolines_.emplace_back(def.wx, def.uy, 40.0);
    }

    balloons_.clear();
    for (std::size_t i = 0; i < kCommonBalloons.size(); ++i) {
        balloons_.push_back({kCommonBalloons[i].x, kCommonBalloons[i].y, i == 0, false});
    }
    const int bonus_idx = bonus_round_index(hud_.round_number);
    const auto& alt_set = ((bonus_idx % 2) == 0) ? kOddBonusBalloons : kEvenBonusBalloons;
    for (const Vec2d& pt : alt_set) {
        balloons_.push_back({pt.x, pt.y, false, false});
    }

    shaft_idx_ = 8;
    active_tramp_idx_ = 0;
    mappy_wx_ = kShaftCenterWx[shaft_idx_];
    mappy_uy_ = 96.0;
    mappy_facing_right_ = false;
    mappy_state_ = MappyState::ShaftFall;
    state_sec_ = 0.0;
    dip_duration_sec_ = 0.0;
    dip_start_uy_ = 224.0;
    ceil_base_uy_ = 36.0;
    arc_origin_wx_ = mappy_wx_;
    arc_origin_uy_ = mappy_uy_;
    arc_dir_ = -1;
    rebound_checked_ = false;

    camera_.reset(232.0);
    camera_.lock_at(232.0);
}

void BonusRoundScene::award_points(int points) {
    if (points <= 0) {
        return;
    }
    hud_.score_1up += points;
    hud_.high_score = std::max(hud_.high_score, hud_.score_1up);
    while (next_bonus_life_idx_ < kBonusScoreThresholds.size()
           && hud_.score_1up >= kBonusScoreThresholds[next_bonus_life_idx_]) {
        ++hud_.reserve_lives;
        ++next_bonus_life_idx_;
        pending_sfx_.emplace_back("sfx_extra_life");
    }
}

void BonusRoundScene::update_camera() {
    camera_.follow(mappy_wx_);
}

void BonusRoundScene::check_balloon_pops() {
    for (Balloon& b : balloons_) {
        if (b.popped) {
            continue;
        }
        if (b.is_goro) {
            const double cx = b.wx + 8.0;
            const double cy = b.uy + 8.0;
            if (std::abs(mappy_wx_ - cx) <= 18.0 && std::abs(mappy_uy_ - cy) <= 18.0) {
                b.popped = true;
                goro_popped_ = true;
                goro_count_ = 1;
                pending_sfx_.emplace_back("sfx_item");
                pending_sfx_.emplace_back("stop:bgm_bonus_play");

                goro_wx_ = 28.0;
                goro_uy_ = 210.0;
                goro_reveal_sec_ = 0.0;
                const int unpopped = static_cast<int>(
                    std::count_if(balloons_.begin(), balloons_.end(), [](const Balloon& q) {
                        return !q.popped && !q.is_goro;
                    }));
                goro_pops_remaining_ = std::min(4, unpopped);
                phase_ = Phase::GoroReveal;
                phase_sec_ = 0.0;
                return;
            }
        } else {
            if (std::abs(mappy_wx_ - b.wx) <= 12.0 && std::abs(mappy_uy_ - b.uy) <= 12.0) {
                b.popped = true;
                ++red_popped_;
                pending_sfx_.emplace_back("sfx_item");
                if (red_popped_ >= 15 && goro_popped_) {
                    pending_sfx_.emplace_back("stop:bgm_bonus_play");
                    phase_ = Phase::EndPause;
                    phase_sec_ = 0.0;
                    return;
                }
            }
        }
    }
}

void BonusRoundScene::step_mappy(double dt_sec) {
    if (dt_sec <= 0.0) {
        return;
    }

    for (Trampoline& tr : trampolines_) {
        tr.update(dt_sec);
    }

    switch (mappy_state_) {
        case MappyState::ShaftFall: {
            const double prev_uy = mappy_uy_;
            mappy_uy_ += kShaftSpeedPxPerSec * dt_sec;

            if (live_move_x_ != 0 && mappy_uy_ < 220.0) {
                mappy_facing_right_ = (live_move_x_ > 0);
                arc_dir_ = live_move_x_;
                arc_origin_wx_ = kShaftCenterWx[shaft_idx_];
                arc_origin_uy_ = mappy_uy_;
                mappy_state_ = MappyState::LeapArc;
                state_sec_ = 0.0;
                rebound_checked_ = false;
                return;
            }

            // Check landing onto any intact trampoline centered in this shaft.
            for (std::size_t ti = 0; ti < trampolines_.size(); ++ti) {
                if (kBonusTrampolines[ti].shaft_idx != shaft_idx_) {
                    continue;
                }
                Trampoline& tr = trampolines_[ti];
                if (tr.is_broken()) {
                    continue;
                }
                const double contact_uy = tr.uy() - 21.0;
                if (prev_uy <= contact_uy + 1e-6 && mappy_uy_ + 1e-6 >= contact_uy) {
                    if (tr.bounce_count() >= 3) {
                        tr.increment_bounce();  // 4th landing breaks the red trampoline.
                        break;
                    }
                    active_tramp_idx_ = ti;
                    dip_start_uy_ = contact_uy;
                    dip_duration_sec_ = tr.landing_dip_sec();
                    tr.trigger_bounce_wave();
                    if (dip_duration_sec_ <= kTimeEpsilon) {
                        tr.increment_bounce();
                        pending_sfx_.emplace_back("sfx_trampoline");
                        mappy_state_ = MappyState::TrampolineRise;
                        state_sec_ = 0.0;
                    } else {
                        mappy_uy_ = dip_start_uy_;
                        mappy_state_ = MappyState::TrampolineDip;
                        state_sec_ = 0.0;
                    }
                    return;
                }
            }

            // Falling through bottom pit ends the bonus play phase cleanly (no life lost).
            if (mappy_uy_ >= 256.0) {
                pending_sfx_.emplace_back("stop:bgm_bonus_play");
                phase_ = Phase::EndPause;
                phase_sec_ = 0.0;
            }
            return;
        }

        case MappyState::TrampolineDip: {
            state_sec_ += dt_sec;
            const double t = (dip_duration_sec_ > kTimeEpsilon)
                ? std::min(1.0, state_sec_ / dip_duration_sec_)
                : 1.0;
            mappy_uy_ = dip_start_uy_ + 6.0 * t;
            if (state_sec_ + 1e-9 >= dip_duration_sec_) {
                if (active_tramp_idx_ < trampolines_.size()) {
                    trampolines_[active_tramp_idx_].increment_bounce();
                }
                pending_sfx_.emplace_back("sfx_trampoline");
                mappy_state_ = MappyState::TrampolineRise;
                state_sec_ = 0.0;
            }
            return;
        }

        case MappyState::TrampolineRise: {
            mappy_uy_ -= kShaftSpeedPxPerSec * dt_sec;

            if (live_move_x_ != 0 && mappy_uy_ < 220.0 && mappy_uy_ > 44.0) {
                mappy_facing_right_ = (live_move_x_ > 0);
                arc_dir_ = live_move_x_;
                arc_origin_wx_ = kShaftCenterWx[shaft_idx_];
                arc_origin_uy_ = mappy_uy_;
                mappy_state_ = MappyState::LeapArc;
                state_sec_ = 0.0;
                rebound_checked_ = false;
                return;
            }

            if (mappy_uy_ <= 36.0) {
                ceil_base_uy_ = mappy_uy_;
                mappy_state_ = MappyState::CeilingBounce;
                state_sec_ = 0.0;
            }
            return;
        }

        case MappyState::CeilingBounce: {
            state_sec_ += dt_sec;
            const double t = std::min(1.0, state_sec_ / kCeilingBounceDurationSec);
            mappy_uy_ = ceil_base_uy_ + interpolate_1d(kCeilingBounceDy, t * (kCeilingBounceDy.size() - 1));
            if (state_sec_ + 1e-9 >= kCeilingBounceDurationSec) {
                mappy_state_ = MappyState::ShaftFall;
                state_sec_ = 0.0;
            }
            return;
        }

        case MappyState::LeapArc: {
            state_sec_ += dt_sec;
            const double t = std::min(1.0, state_sec_ / kLeapDurationSec);
            const Vec2d off = interpolate_2d(kLeapArc, t * (kLeapArc.size() - 1));
            mappy_wx_ = arc_origin_wx_ + arc_dir_ * off.x;
            mappy_uy_ = std::clamp(arc_origin_uy_ + off.y, 28.0, 250.0);

            if (!rebound_checked_ && t >= 0.35) {
                rebound_checked_ = true;
                bool pass = false;
                if (arc_dir_ < 0 && shaft_idx_ > 0) {
                    pass = is_wall_gap_open(shaft_idx_ - 1, mappy_uy_);
                } else if (arc_dir_ > 0 && shaft_idx_ + 1 < kShaftCenterWx.size()) {
                    pass = is_wall_gap_open(shaft_idx_, mappy_uy_);
                }
                if (!pass) {
                    arc_origin_wx_ = mappy_wx_;
                    arc_origin_uy_ = mappy_uy_;
                    mappy_state_ = MappyState::WallRebound;
                    state_sec_ = 0.0;
                    return;
                }
            }

            if (state_sec_ + 1e-9 >= kLeapDurationSec) {
                if (arc_dir_ < 0 && shaft_idx_ > 0) {
                    --shaft_idx_;
                } else if (arc_dir_ > 0 && shaft_idx_ + 1 < kShaftCenterWx.size()) {
                    ++shaft_idx_;
                }
                mappy_wx_ = kShaftCenterWx[shaft_idx_];
                mappy_state_ = MappyState::ShaftFall;
                state_sec_ = 0.0;
            }
            return;
        }

        case MappyState::WallRebound: {
            state_sec_ += dt_sec;
            const double t = std::min(1.0, state_sec_ / kWallReboundDurationSec);
            const Vec2d off = interpolate_2d(kWallReboundArc, t * (kWallReboundArc.size() - 1));
            mappy_wx_ = arc_origin_wx_ + arc_dir_ * off.x;
            mappy_uy_ = arc_origin_uy_ + off.y;
            if (state_sec_ + 1e-9 >= kWallReboundDurationSec) {
                mappy_wx_ = kShaftCenterWx[shaft_idx_];
                mappy_state_ = MappyState::ShaftFall;
                state_sec_ = 0.0;
            }
            return;
        }
    }
}

void BonusRoundScene::apply_tally_stage(int stage) {
    if (tally_stage_ >= stage) {
        return;
    }
    tally_stage_ = stage;
    if (stage >= 1 && stage <= 4) {
        pending_sfx_.emplace_back("sfx_bonus_goro");
    }
    if (stage == 4) {
        is_perfect_ = (red_popped_ >= 15 && goro_popped_);
        total_bonus_pts_ = red_popped_ * 200 + goro_count_ * 2000 + (is_perfect_ ? 5000 : 0);
        award_points(total_bonus_pts_);
    }
}

double BonusRoundScene::advance(double dt_sec) {
    if (finished_ || dt_sec <= 0.0) {
        return std::max(0.0, dt_sec);
    }

    double remaining = dt_sec;
    while (remaining > kTimeEpsilon && !finished_) {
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
                const double step_dt = std::min(remaining, std::max(0.0, kPreStartSec - phase_sec_));
                phase_sec_ += step_dt;
                remaining -= step_dt;
                if (phase_sec_ + kTimeEpsilon >= kPreStartSec) {
                    camera_.unlock();
                    update_camera();
                    pending_sfx_.emplace_back("bgm_bonus_play");
                    phase_ = Phase::Playing;
                    phase_sec_ = 0.0;
                    play_elapsed_sec_ = 0.0;
                    play_remaining_sec_ = kBonusPlayMusicSec;
                }
                break;
            }

            case Phase::Playing: {
                const bool blink_on =
                    (static_cast<int>(std::floor(play_elapsed_sec_ / kBlink1UpIntervalSec + 1e-6)) & 1) != 0;
                hud_.show_1up_label = blink_on;

                const double next_blink =
                    (std::floor(play_elapsed_sec_ / kBlink1UpIntervalSec + 1e-6) + 1.0) * kBlink1UpIntervalSec;
                const double step_dt = std::min({
                    remaining,
                    std::max(kSimStepSec * 0.1, next_blink - play_elapsed_sec_),
                    std::max(0.0, play_remaining_sec_),
                });

                if (step_dt <= kTimeEpsilon) {
                    pending_sfx_.emplace_back("stop:bgm_bonus_play");
                    phase_ = Phase::EndPause;
                    phase_sec_ = 0.0;
                    break;
                }

                play_elapsed_sec_ += step_dt;
                play_remaining_sec_ -= step_dt;
                remaining -= step_dt;

                step_mappy(step_dt);
                update_camera();
                if (phase_ == Phase::Playing) {
                    check_balloon_pops();
                }
                if (phase_ == Phase::Playing && play_remaining_sec_ <= kTimeEpsilon) {
                    pending_sfx_.emplace_back("stop:bgm_bonus_play");
                    phase_ = Phase::EndPause;
                    phase_sec_ = 0.0;
                }
                break;
            }

            case Phase::GoroReveal: {
                const double next_pop = (goro_pops_remaining_ > 0)
                    ? std::max(0.0, kGoroPopIntervalSec - goro_reveal_sec_)
                    : std::max(0.0, (goro_uy_ - 32.0) / kShaftSpeedPxPerSec);
                const double step_dt = std::min(remaining, std::max(kSimStepSec * 0.1, next_pop));
                phase_sec_ += step_dt;
                goro_reveal_sec_ += step_dt;
                remaining -= step_dt;

                goro_uy_ = std::max(32.0, goro_uy_ - kShaftSpeedPxPerSec * step_dt);
                if (goro_pops_remaining_ > 0 && goro_reveal_sec_ + kTimeEpsilon >= kGoroPopIntervalSec) {
                    goro_reveal_sec_ = 0.0;
                    --goro_pops_remaining_;
                    pending_sfx_.emplace_back("sfx_bonus_goro");
                    for (Balloon& b : balloons_) {
                        if (!b.popped && !b.is_goro) {
                            b.popped = true;
                            ++red_popped_;
                            break;
                        }
                    }
                }
                if (goro_pops_remaining_ <= 0 && goro_uy_ <= 32.5) {
                    phase_ = Phase::EndPause;
                    phase_sec_ = 0.0;
                }
                break;
            }

            case Phase::EndPause: {
                const double step_dt = std::min(remaining, std::max(0.0, kEndPauseSec - phase_sec_));
                phase_sec_ += step_dt;
                remaining -= step_dt;
                if (phase_sec_ + kTimeEpsilon >= kEndPauseSec) {
                    hud_.show_1up_label = true;
                    phase_ = Phase::Tally;
                    phase_sec_ = 0.0;
                    tally_stage_ = 0;
                    pending_sfx_.emplace_back("bgm_bonus_end");
                }
                break;
            }

            case Phase::Tally: {
                const double step_dt = std::min(remaining, std::max(0.0, kTallyTotalSec - phase_sec_));
                phase_sec_ += step_dt;
                remaining -= step_dt;

                if (phase_sec_ + kTimeEpsilon >= kTallyStage4Sec) {
                    apply_tally_stage(4);
                } else if (phase_sec_ + kTimeEpsilon >= kTallyStage3Sec) {
                    apply_tally_stage(3);
                } else if (phase_sec_ + kTimeEpsilon >= kTallyStage2Sec) {
                    apply_tally_stage(2);
                } else if (phase_sec_ + kTimeEpsilon >= kTallyStage1Sec) {
                    apply_tally_stage(1);
                }

                if (phase_sec_ + kTimeEpsilon >= kTallyTotalSec) {
                    finished_ = true;
                }
                break;
            }
        }
    }

    return finished_ ? std::max(0.0, remaining) : 0.0;
}

int BonusRoundScene::select_mappy_sprite() const {
    switch (mappy_state_) {
        case MappyState::ShaftFall:
            return 4;
        case MappyState::TrampolineDip:
        case MappyState::CeilingBounce:
            return 5;
        case MappyState::TrampolineRise:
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
    emit_hud(out, hud_);

    if (phase_ == Phase::Intro) {
        const std::size_t col_idx =
            static_cast<std::size_t>(std::floor(phase_sec_ / kIntroColorStepSec + 1e-6))
            % kBonusTitleColors.size();
        put_stage_text(out.fg_texts, 9, 14, kBonusTitleColors[col_idx], "BONUS ROUND");

        if (phase_sec_ + kTimeEpsilon >= kIntroStingShowSec) {
            put_stage_text(out.fg_texts, 8, 17, kCyan, "STING");
            ImageDrawCmd b_icon;
            b_icon.image = "sprites/balloon_red";
            b_icon.frame_index = 0;
            b_icon.frame_w = 16;
            b_icon.rel_x = 116.0 / kRefW;
            b_icon.rel_y = 132.0 / kRefH;
            out.sprites.push_back(std::move(b_icon));
            put_stage_text(out.fg_texts, 17, 17, kCyan, "S");
        }
        if (phase_sec_ + kTimeEpsilon >= kIntroBeforeShowSec) {
            put_stage_text(out.fg_texts, 5, 20, colors::kYellow, "BEFORE");
            ImageDrawCmd note_icon;
            note_icon.image = "ui/music_note";
            note_icon.frame_index = 0;
            note_icon.frame_w = 16;
            note_icon.rel_x = 96.0 / kRefW;
            note_icon.rel_y = 156.0 / kRefH;
            out.sprites.push_back(std::move(note_icon));
            put_stage_text(out.fg_texts, 15, 20, colors::kYellow, "ENDS");
        }
        return;
    }

    if (phase_ == Phase::Tally) {
        put_stage_text(out.fg_texts, 10, 10, colors::kCream, "EARNINGS");

        if (tally_stage_ >= 1) {
            ImageDrawCmd red_icon;
            red_icon.image = "sprites/balloon_red";
            red_icon.frame_index = 0;
            red_icon.frame_w = 16;
            red_icon.rel_x = 40.0 / kRefW;
            red_icon.rel_y = 100.0 / kRefH;
            out.sprites.push_back(std::move(red_icon));

            const std::string line1 =
                "200 x" + pad_right_int(red_popped_, 2) + " =" + pad_right_int(red_popped_ * 200, 4);
            put_stage_text(out.fg_texts, 8, 13, colors::kCream, line1);
        }
        if (tally_stage_ >= 2) {
            ImageDrawCmd goro_icon;
            goro_icon.image = "sprites/balloon_goro";
            goro_icon.frame_index = 0;
            goro_icon.frame_w = 32;
            goro_icon.rel_x = 24.0 / kRefW;
            goro_icon.rel_y = 122.0 / kRefH;
            out.sprites.push_back(std::move(goro_icon));

            const std::string line2 =
                "2000 x " + std::to_string(goro_count_) + " =" + pad_right_int(goro_count_ * 2000, 4);
            put_stage_text(out.fg_texts, 7, 17, colors::kCream, line2);
        }
        if (tally_stage_ >= 3) {
            const std::string line3 =
                std::string("PERFECT  =") + (is_perfect_ ? "5000" : "   0");
            put_stage_text(out.fg_texts, 7, 21, colors::kYellow, line3);
        }
        if (tally_stage_ >= 4) {
            const std::string line4 = "TOTAL    =" + pad_right_int(total_bonus_pts_, 5);
            put_stage_text(out.fg_texts, 7, 25, kCyan, line4);
        }
        return;
    }

    // Playfield rendering for PreStart / Playing / GoroReveal / EndPause:
    ImageDrawCmd stage_bg;
    stage_bg.image = "house/bonus_stage";
    stage_bg.rel_x = -camera_.scroll_rel_x();
    stage_bg.rel_y = 16.0 / kRefH;
    out.bg_images.push_back(std::move(stage_bg));

    for (const Trampoline& tr : trampolines_) {
        tr.emit_draw(out, camera_);
    }

    const int bob =
        static_cast<int>(std::floor(play_elapsed_sec_ / kBalloonBobIntervalSec + 1e-6)) & 1;
    for (const Balloon& b : balloons_) {
        if (b.popped) {
            continue;
        }
        const double sx = camera_.world_to_screen_x(b.wx);
        const double w = b.is_goro ? 32.0 : 16.0;
        if (sx + w <= 0.0 || sx >= kRefW) {
            continue;
        }
        ImageDrawCmd cmd;
        cmd.image = b.is_goro ? "sprites/balloon_goro" : "sprites/balloon_red";
        cmd.frame_index = bob;
        cmd.frame_w = b.is_goro ? 32 : 16;
        cmd.rel_x = sx / kRefW;
        cmd.rel_y = Camera::to_rel_y(b.uy);
        out.sprites.push_back(std::move(cmd));
    }

    if (phase_ == Phase::GoroReveal) {
        const double gsx = camera_.world_to_screen_x(goro_wx_);
        if (gsx + 16.0 > 0.0 && gsx < kRefW) {
            ImageDrawCmd goro;
            goro.image = "sprites/goro";
            goro.frame_index = 4;
            goro.frame_w = 16;
            goro.rel_x = gsx / kRefW;
            goro.rel_y = Camera::to_rel_y(goro_uy_);
            out.sprites.push_back(std::move(goro));
        }
    }

    const double msx = camera_.world_to_screen_x(mappy_wx_);
    if (msx + 16.0 > 0.0 && msx < kRefW) {
        ImageDrawCmd mappy;
        mappy.image = "sprites/mappy";
        mappy.frame_index = select_mappy_sprite();
        mappy.frame_w = 16;
        mappy.rel_x = msx / kRefW;
        mappy.rel_y = Camera::to_rel_y(mappy_uy_);
        mappy.flip_h = mappy_facing_right_;
        out.sprites.push_back(std::move(mappy));
    }
}

}  // namespace mappy
