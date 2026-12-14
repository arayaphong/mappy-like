#include "scenes/credit_scene.hpp"

#include "core/constants.hpp"
#include "core/hud.hpp"

#include <algorithm>
#include <cmath>
#include <utility>

namespace mappy {

namespace {

constexpr double kIntroClearSec = 3.0 * kSimStepSec;
constexpr double kScrollStartPx = 232.0;
constexpr double kScrollSpeedPxPerSec = 4.0 / kSimStepSec;
constexpr double kStartCountdownSec = 3.0 * kSimStepSec;

}  // namespace

void CreditScene::reset() {
    phase_ = Phase::WaitStart;
    phase_sec_ = 0.0;
    scroll_offset_px_ = 0.0;
    credits_ = std::max(1, credits_);
    prev_credits_ = credits_;
    pre_start_credits_ = credits_;
    score_1up_ = 0;
    round_number_ = 0;
    show_credit_in_intro_ = true;
    finished_ = false;
    pending_sfx_.clear();
}

void CreditScene::enter_from_coin(int prev_credits, int new_credits, int score_1up) {
    phase_ = Phase::IntroClear;
    phase_sec_ = 0.0;
    scroll_offset_px_ = kScrollStartPx;
    prev_credits_ = prev_credits;
    credits_ = new_credits;
    pre_start_credits_ = new_credits;
    score_1up_ = std::max(0, score_1up);
    round_number_ = 0;
    show_credit_in_intro_ = true;
    finished_ = false;
    pending_sfx_.clear();
    // The game sounds the coin the step it is dropped in.
    pending_sfx_.emplace_back("sfx_coin");
}

void CreditScene::enter_from_game_end(int credits, int high_score, int score_1up, int round_number) {
    phase_ = Phase::IntroClear;
    phase_sec_ = 0.0;
    scroll_offset_px_ = kScrollStartPx;
    prev_credits_ = credits;
    credits_ = credits;
    pre_start_credits_ = credits;
    high_score_ = high_score;
    score_1up_ = std::max(0, score_1up);
    round_number_ = std::max(0, round_number);
    show_credit_in_intro_ = false;
    finished_ = false;
    pending_sfx_.clear();
}

void CreditScene::add_coins(int count) {
    if (count <= 0) {
        return;
    }
    credits_ = std::clamp(credits_ + count, 0, 99);
    pending_sfx_.emplace_back("sfx_coin");
}

bool CreditScene::try_begin_start_1p(int& session_credits) {
    if (phase_ != Phase::WaitStart || session_credits < 1) {
        return false;
    }
    pre_start_credits_ = session_credits;
    session_credits -= 1;
    credits_ = session_credits;
    phase_ = Phase::StartCountdown;
    phase_sec_ = 0.0;
    return true;
}

double CreditScene::advance(double dt_sec) {
    if (dt_sec <= 0.0 || finished_) {
        return std::max(0.0, dt_sec);
    }

    double dt = dt_sec;
    while (dt > kTimeEpsilon && !finished_) {
        switch (phase_) {
            case Phase::IntroClear: {
                phase_sec_ += dt;
                if (phase_sec_ + kTimeEpsilon >= kIntroClearSec) {
                    dt = std::max(0.0, phase_sec_ - kIntroClearSec);
                    phase_sec_ = 0.0;
                    scroll_offset_px_ = kScrollStartPx;
                    phase_ = Phase::ScrollIn;
                } else {
                    dt = 0.0;
                }
                break;
            }

            case Phase::ScrollIn: {
                const double move_px = kScrollSpeedPxPerSec * dt;
                if (move_px + 1e-12 >= scroll_offset_px_) {
                    const double used_sec = scroll_offset_px_ / kScrollSpeedPxPerSec;
                    scroll_offset_px_ = 0.0;
                    dt = std::max(0.0, dt - used_sec);
                    phase_ = Phase::WaitStart;
                } else {
                    scroll_offset_px_ -= move_px;
                    dt = 0.0;
                }
                break;
            }

            case Phase::WaitStart:
                dt = 0.0;
                break;

            case Phase::StartCountdown: {
                phase_sec_ += dt;
                if (phase_sec_ + kTimeEpsilon >= kStartCountdownSec) {
                    const double rem = std::max(0.0, phase_sec_ - kStartCountdownSec);
                    finished_ = true;
                    return rem;
                }
                dt = 0.0;
                break;
            }
        }
    }
    return 0.0;
}

void CreditScene::collect_draw_commands(FrameDrawList& out) const {
    out.clear();

    if (phase_ == Phase::IntroClear) {
        HudState hud;
        hud.score_1up = score_1up_;
        hud.high_score = high_score_;
        hud.credits = prev_credits_;
        hud.show_credit_line = show_credit_in_intro_;
        hud.round_number = round_number_;
        emit_hud(out, hud);
        return;
    }

    HudState hud;
    hud.score_1up = score_1up_;
    hud.high_score = high_score_;
    if (phase_ == Phase::StartCountdown) {
        hud.score_1up = 0;
        const int s = static_cast<int>(std::floor(phase_sec_ / kSimStepSec + 1e-6));
        if (s == 0) {
            hud.credits = pre_start_credits_;
            hud.round_number = round_number_;
        } else if (s == 1) {
            hud.show_lives = true;
            hud.reserve_lives = 2;
            hud.round_number = round_number_;
        } else {
            hud.show_lives = true;
            hud.reserve_lives = 2;
            hud.round_number = 1;
        }
    } else {
        hud.credits = credits_;
        hud.credit_same_frame = true;
        hud.round_number = round_number_;
    }
    emit_hud(out, hud);

    const double dx = scroll_offset_px_;

    {
        ImageDrawCmd roof;
        roof.image = "house/credit_roof";
        roof.rel_x = (3.0 + dx) / kRefW;
        roof.rel_y = 24.0 / kRefH;
        out.fg_images.push_back(std::move(roof));
    }

    {
        ImageDrawCmd left_wall;
        left_wall.image = "house/walls";
        left_wall.frame_index = 0;
        left_wall.frame_w = 8;
        left_wall.src_h = 192;
        left_wall.rel_x = (3.0 + dx) / kRefW;
        left_wall.rel_y = 64.0 / kRefH;
        out.bg_images.push_back(std::move(left_wall));

        ImageDrawCmd right_wall;
        right_wall.image = "house/walls";
        right_wall.frame_index = 1;
        right_wall.frame_w = 8;
        right_wall.src_h = 192;
        right_wall.rel_x = (211.0 + dx) / kRefW;
        right_wall.rel_y = 64.0 / kRefH;
        out.bg_images.push_back(std::move(right_wall));
    }

    for (int i = 0; i < 25; ++i) {
        ImageDrawCmd seg;
        seg.image = "house/beam";
        seg.frame_index = 1;
        seg.frame_w = 8;
        seg.rel_x = (11.0 + static_cast<double>(i) * 8.0 + dx) / kRefW;
        seg.rel_y = 64.0 / kRefH;
        out.bg_images.push_back(std::move(seg));
    }

    {
        ImageDrawCmd left_cap;
        left_cap.image = "house/foundation_caps";
        left_cap.frame_index = 0;
        left_cap.frame_w = 8;
        left_cap.rel_x = (-5.0 + dx) / kRefW;
        left_cap.rel_y = 256.0 / kRefH;
        out.bg_images.push_back(std::move(left_cap));

        ImageDrawCmd body;
        body.image = "house/foundation";
        body.frame_index = 0;
        body.frame_w = 216;
        body.rel_x = (3.0 + dx) / kRefW;
        body.rel_y = 256.0 / kRefH;
        out.bg_images.push_back(std::move(body));

        ImageDrawCmd right_cap;
        right_cap.image = "house/foundation_caps";
        right_cap.frame_index = 1;
        right_cap.frame_w = 8;
        right_cap.rel_x = (219.0 + dx) / kRefW;
        right_cap.rel_y = 256.0 / kRefH;
        out.bg_images.push_back(std::move(right_cap));
    }

    auto put_credit_text = [&](int col, int row, RgbColor color, const std::string& text) {
        out.bg_texts.push_back(TextDrawCmd{
            text,
            (3.0 + static_cast<double>(col) * 8.0 + dx) / kRefW,
            (static_cast<double>(row) * 8.0) / kRefH,
            color,
        });
    };

    const int effective_credits = (phase_ == Phase::StartCountdown) ? pre_start_credits_ : credits_;
    const bool show_two_player = (phase_ != Phase::ScrollIn) && (effective_credits >= 2);
    put_credit_text(5, 11, colors::kGreen, "PUSH START BUTTON");
    put_credit_text(7, 14, colors::kYellow,
                    show_two_player ? "1 OR 2 PLAYERS" : "1 PLAYER ONLY");
    for (int i = 0; i < bonus_life_line_count(); ++i) {
        put_credit_text(1, 18 + 2 * i, colors::kCream, bonus_life_line(i));
    }
    put_credit_text(7, 26, colors::kCream, "\xC2\xA9 1983 NAMCO");
    put_credit_text(4, 28, colors::kCream, "ALL RIGHTS RESERVED");

    {
        ImageDrawCmd namco;
        namco.image = "ui/namco_logo";
        namco.rel_x = (83.0 + dx) / kRefW;
        namco.rel_y = 240.0 / kRefH;
        out.bg_images.push_back(std::move(namco));
    }
}

void CreditScene::drain_sfx(std::vector<std::string>& out) {
    for (std::string& s : pending_sfx_) {
        out.push_back(std::move(s));
    }
    pending_sfx_.clear();
}

}  // namespace mappy
