#include "scenes/name_entry_scene.hpp"

#include "core/constants.hpp"

#include <algorithm>
#include <cmath>
#include <string>

namespace mappy {

namespace {

// Steps from the hand-over (the score just put in the table).
constexpr int kBoardStep = 1;           // board drawn off to the right, Goro on its roof
constexpr int kTuneStartStep = 3;       // the name-entry tune starts (the one after it, two steps after the entry)
constexpr double kBoardStartDx = 236.0;
constexpr double kScrollInPxPerStep = 2.0;
constexpr int kScrollInStartStep = 3;   // the first step the board moves in
constexpr int kEntryStartStep = 228;    // prompt, cursor; Goro starts walking
constexpr int kEntryTimeoutStep = 2019; // the name-entry tune is over: the entry ends as it is
// A free-running countdown, as it stands at the hand-over in the recorded game; the lever moves
// the letter on steps where its bit 4 is clear (17 steps apart while held, as a change clears it),
// and after the entry the new row changes colour every step its bit 3 is clear.
constexpr int kTickAtHandOver = 0x32;

// Steps from the end of the entry.
constexpr int kGoroLeaveStep = 405;
constexpr int kScrollOutStartStep = 406;
constexpr int kBoardGoneStep = 674;
constexpr int kCreditEndStep = 676;
constexpr int kSceneEndStep = 688;

// Goro on the roof (the original's coordinates: screen x = x - 236 + dx, top = y + 16).
constexpr double kGoroHomeX = 340.0;
constexpr double kGoroRoofY = 32.0;
constexpr double kGoroTurnLeftX = 272.0;
constexpr double kGoroTurnRightX = 408.0;
constexpr double kGoroHopX = 235.0;
constexpr int kGoroHopSteps = 21;
// The hop off a ledge (the same arc as a cat's, CatActor kHopArc), mirrored to the left: px from
// where the hop starts, one point a step.
constexpr double kGoroHopArc[kGoroHopSteps][2] = {
    {0, 0},   {1, 0},   {1, -1},  {1, -2},  {2, -3},  {2, -4},  {3, -5},
    {4, -6},  {5, -6},  {6, -7},  {7, -7},  {8, -7},  {9, -7},  {10, -7},
    {11, -6}, {12, -6}, {13, -5}, {14, -4}, {14, -3}, {15, -2}, {15, -1},
};
constexpr double kGoroHopDropX = 15.0;
constexpr double kGoroFallPxPerStep = 2.5;
constexpr double kGoroGoneY = 232.0;
constexpr int kGoroWalkCountStart = 8;
constexpr int kGoroStandFrame = 8;
constexpr int kGoroHopFrame = 7;

constexpr const char* kPrompt = "ENTER YOUR INITIALS!";

char next_letter(char c, int dir) {
    // A-Z then '.', round again.
    static const std::string kLetters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ.";
    const std::size_t pos = kLetters.find(c);
    const int n = static_cast<int>(kLetters.size());
    const int idx = (pos == std::string::npos) ? n - 1 : static_cast<int>(pos);
    return kLetters[static_cast<std::size_t>(((idx + dir) % n + n) % n)];
}

}  // namespace

void NameEntryScene::begin(const std::array<HighScoreEntry, 5>& entries, int rank, const HudState& hud,
                           int goro_anim_count) {
    goro_count_at_hand_over_ = goro_anim_count & 0xFF;
    entries_ = entries;
    rank_ = std::clamp(rank, 0, 4);
    hud_ = hud;
    // The screen is cleared but for the lives' row, which is empty after the last life unless a
    // test's lives were never drawn (HudState::stale_badges).
    hud_.show_lives = hud_.stale_badges > 0;
    hud_.show_credit_line = false;  // the bottom line stays clear until the title
    reset();
}

void NameEntryScene::reset() {
    step_ = 0;
    carry_sec_ = 0.0;
    finished_ = false;
    cursor_ = 0;
    entry_done_step_ = -1;
    entry_end_step_ = -1;
    pending_sfx_.clear();
    tick_ = kTickAtHandOver;
    prompt_alt_ = false;
    row_alt_ = true;
    row_blink_started_ = false;
    input_ = PlayerInput{};
    button_pressed_ = false;
    goro_mode_ = GoroMode::Stand;
    goro_x_ = kGoroHomeX;
    goro_y_ = kGoroRoofY;
    goro_dir_ = -1;
    goro_count_ = goro_count_at_hand_over_;
    goro_pose_ = kGoroStandFrame;
    goro_flip_ = false;
    goro_mode_steps_ = 0;
    has_credits_ = false;
}

void NameEntryScene::drain_sfx(std::vector<std::string>& out) {
    for (std::string& sfx : pending_sfx_) {
        out.push_back(std::move(sfx));
    }
    pending_sfx_.clear();
}

void NameEntryScene::set_controls(const PlayerInput& input, bool button_pressed) {
    input_ = input;
    button_pressed_ = button_pressed_ || button_pressed;
}

double NameEntryScene::advance(double dt_sec) {
    if (dt_sec <= 0.0 || finished_) {
        return std::max(0.0, dt_sec);
    }
    carry_sec_ += dt_sec;
    while (carry_sec_ + kTimeEpsilon >= kSimStepSec && !finished_) {
        carry_sec_ -= kSimStepSec;
        step_once();
    }
    if (finished_) {
        const double rem = std::max(0.0, carry_sec_);
        carry_sec_ = 0.0;
        return rem;
    }
    return 0.0;
}

char NameEntryScene::current_letter() const {
    const std::string& name = entries_[static_cast<std::size_t>(rank_)].name;
    return (cursor_ < static_cast<int>(name.size())) ? name[static_cast<std::size_t>(cursor_)] : '.';
}

void NameEntryScene::step_once() {
    ++step_;
    tick_ = (tick_ - 1) & 0xFF;
    if (step_ == kTuneStartStep) {
        pending_sfx_.emplace_back("bgm_name_entry");
    }
    if (entry_end_step_ >= 0 && step_ == entry_end_step_ + 1) {
        // The game cuts the name-entry tune the step after the entry ends, and starts the next one a step later.
        pending_sfx_.emplace_back("stop:bgm_name_entry");
    }
    if (entry_end_step_ >= 0 && step_ == entry_end_step_ + 2) {
        pending_sfx_.emplace_back("bgm_name_entry_end");
    }
    const bool pressed = button_pressed_;
    button_pressed_ = false;

    if (entry_done_step_ < 0 && step_ >= kEntryStartStep) {
        // The prompt changes colour every step while bit 3 of a countdown from 255 is clear.
        const int k = step_ - kEntryStartStep;
        if (((0xFF - k) & 8) == 0) {
            prompt_alt_ = !prompt_alt_;
        }
        std::string& name = entries_[static_cast<std::size_t>(rank_)].name;
        if (step_ >= kEntryTimeoutStep) {
            entry_done_step_ = step_;
            entry_end_step_ = step_;
        } else if (k > 0 && pressed) {
            ++cursor_;
            if (cursor_ >= 3) {
                entry_done_step_ = step_;
                entry_end_step_ = step_;
            }
        } else if (k > 0 && input_.move_x != 0 && (tick_ & 0x10) == 0) {
            name[static_cast<std::size_t>(cursor_)] = next_letter(current_letter(), input_.move_x);
            tick_ = 0;
        }
        if (entry_done_step_ >= 0 && goro_mode_ == GoroMode::Walk) {
            goro_mode_ = GoroMode::Settle;
        }
    } else if (entry_done_step_ >= 0) {
        // On the step Goro walks onto his home spot the row does not blink (the original's work for
        // that frame ends early; Goro stands on the next).
        const bool goro_stands_now = goro_mode_ == GoroMode::Settle &&
                                     std::abs(goro_x_ + goro_dir_ - kGoroHomeX) < 0.5;
        if ((tick_ & 8) == 0 && !goro_stands_now) {
            row_alt_ = !row_alt_;
            row_blink_started_ = true;
        }
        if (goro_stands_now) {
            ++entry_done_step_;  // the lost step: the timers counted from the entry's end wait too
        }
        const int k = step_ - entry_done_step_;
        if (k == kGoroLeaveStep) {
            goro_mode_ = GoroMode::Leave;
            goro_dir_ = -1;  // the walk counter goes on as it was
        }
        // The scene ends with the tune, which the lost step does not hold up.
        // When credits remain, the credit screen starts immediately instead of the title wait.
        const int end_step = has_credits_ ? kCreditEndStep : kSceneEndStep;
        if (step_ - entry_end_step_ >= end_step) {
            finished_ = true;
        }
    }

    if (step_ == kEntryStartStep + 1) {  // Goro sets off the step after the prompt
        goro_mode_ = GoroMode::Walk;
        goro_dir_ = -1;  // the walk counter goes on from where the game left it
    }
    step_goro();
}

void NameEntryScene::step_goro() {
    auto walk = [&](bool turn) {
        if (turn && (goro_x_ <= kGoroTurnLeftX || goro_x_ >= kGoroTurnRightX)) {
            goro_dir_ = -goro_dir_;
        }
        goro_x_ += goro_dir_;
        goro_count_ = (goro_count_ + 1) & 0xFF;
        if ((goro_count_ & 2) != 0) {
            goro_count_ = (goro_count_ + 4) & 0xFF;
            goro_pose_ = (goro_count_ & 0x0C) >> 2;
            goro_flip_ = (goro_dir_ > 0);
        }
    };

    switch (goro_mode_) {
        case GoroMode::Stand:
        case GoroMode::Gone:
            break;
        case GoroMode::Walk:
            walk(true);
            break;
        case GoroMode::Settle:
            if (std::abs(goro_x_ - kGoroHomeX) < 0.5) {
                goro_mode_ = GoroMode::Stand;
                goro_pose_ = kGoroStandFrame;
                goro_flip_ = false;
            } else {
                walk(true);
            }
            break;
        case GoroMode::Leave:
            walk(false);
            if (goro_x_ <= kGoroHopX) {
                goro_mode_ = GoroMode::Hop;
                goro_mode_steps_ = 0;
                goro_pose_ = kGoroHopFrame;
            }
            break;
        case GoroMode::Hop:
            ++goro_mode_steps_;
            if (goro_mode_steps_ < kGoroHopSteps) {
                goro_x_ = kGoroHopX - kGoroHopArc[goro_mode_steps_][0];
                goro_y_ = kGoroRoofY + kGoroHopArc[goro_mode_steps_][1];
                break;
            }
            // The hop ends where the fall starts: from the roof's height, falling at once.
            goro_x_ = kGoroHopX - kGoroHopDropX;
            goro_y_ = kGoroRoofY;
            goro_mode_ = GoroMode::Fall;
            goro_mode_steps_ = 0;
            [[fallthrough]];
        case GoroMode::Fall: {
            if (goro_y_ > kGoroGoneY) {
                goro_mode_ = GoroMode::Gone;  // shown the step he passed the bottom, gone the next
                break;
            }
            ++goro_mode_steps_;
            goro_y_ += kGoroFallPxPerStep;
            const int n = goro_mode_steps_;
            // First step 4, then 5 for three steps, then 4 and 5 by turns every four.
            goro_pose_ = (n == 1 || (((n - 1) / 4) & 1) != 0) ? 4 : 5;
            break;
        }
    }
}

double NameEntryScene::board_dx() const {
    if (entry_done_step_ >= 0) {
        const int k = step_ - entry_done_step_;
        if (k >= kScrollOutStartStep) {
            return std::min(kBoardStartDx, static_cast<double>(k - kScrollOutStartStep + 1));
        }
        return 0.0;
    }
    if (step_ < kScrollInStartStep) {
        return kBoardStartDx;
    }
    return std::max(0.0, kBoardStartDx - kScrollInPxPerStep * (step_ - kScrollInStartStep + 1));
}

void NameEntryScene::collect_draw_commands(FrameDrawList& out) const {
    out.clear();
    const bool board_gone = entry_done_step_ >= 0 && step_ - entry_done_step_ >= kBoardGoneStep;
    HudState hud = hud_;
    if (board_gone && !has_credits_) {
        hud.round_number = 0;
        hud.show_credit_line = true;  // the game's end puts the CREDIT line back
    }
    emit_hud(out, hud);
    if (step_ < kBoardStep || board_gone) {
        return;
    }

    const double dx = board_dx();
    const bool entering = entry_done_step_ < 0 && step_ >= kEntryStartStep;
    // After the entry the row keeps the entry's colours, the cursor's included, until its blink
    // first changes them.
    const bool row_blinks = row_blink_started_;
    const RgbColor new_row = row_blinks ? (row_alt_ ? colors::kBlue : colors::kGreen) : colors::kYellow;
    RgbColor row_colors[5];
    for (int i = 0; i < 5; ++i) {
        row_colors[i] = (i == rank_) ? new_row : colors::kIceWhite;
    }
    emit_top5_board(out, entries_, dx, row_colors, rank_);

    const std::string& name = entries_[static_cast<std::size_t>(rank_)].name;
    for (int i = 0; i < 3 && i < static_cast<int>(name.size()); ++i) {
        const RgbColor c = (!row_blinks && step_ >= kEntryStartStep && i == cursor_) ? colors::kCyan : new_row;
        out.bg_texts.push_back(TextDrawCmd{std::string(1, name[static_cast<std::size_t>(i)]),
                                           (3.0 + (20.0 + i) * 8.0 + dx) / kRefW,
                                           (static_cast<double>(17 + 3 * rank_) * 8.0) / kRefH, c});
    }
    if (entering) {
        out.bg_texts.push_back(TextDrawCmd{kPrompt, (3.0 + 3.0 * 8.0 + dx) / kRefW, (10.0 * 8.0) / kRefH,
                                           prompt_alt_ ? colors::kBlue : colors::kGreen});
    }

    if (goro_mode_ != GoroMode::Gone) {
        const double sx = std::floor(goro_x_ + 1e-6) - kBoardStartDx + dx;
        if (sx > -16.0 && sx < kRefW) {
            ImageDrawCmd cmd;
            cmd.image = "sprites/goro";
            cmd.frame_index = goro_pose_;
            cmd.frame_w = 16;
            cmd.rel_x = sx / kRefW;
            cmd.rel_y = (std::floor(goro_y_ + 1e-6) + 16.0) / kRefH;
            cmd.flip_h = goro_flip_;
            out.sprites.push_back(std::move(cmd));
        }
    }
}

}  // namespace mappy
