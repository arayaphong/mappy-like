#include "world/microwave.hpp"

#include "core/constants.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace mappy {

namespace {
constexpr std::array<int, 10> kWaveScorePoints = {
    0, 200, 400, 800, 1200, 1600, 2000, 3000, 4000, 5000,
};
constexpr double kBeamSpeedPxPerSec = 1.25 / kSimStepSec;
constexpr double kScoreSpeedPxPerSec = 3.0 / kSimStepSec;
constexpr double kScoreColourStopPx = -20.0;
}  // namespace

void MicrowaveBeam::reset() {
    active_ = false;
    at_right_edge_ = false;
    score_holds_first_step_ = false;
    score_from_right_edge_ = false;
    start_wx_ = 0.0;
    wx_ = 0.0;
    uy_ = 224.0;
    dir_ = -1;
    speed_px_per_sec_ = kBeamSpeedPxPerSec;
    age_sec_ = 0.0;

    score_active_ = false;
    score_dir_ = -1;
    score_count_idx_ = 1;
    score_has_goro_ = false;
    score_wx_ = 0.0;
    score_uy_ = 230.0;
    score_age_sec_ = 0.0;
    score_scroll_px_ = 0.0;
    score_slot1_active_ = false;
    score_slot2_active_ = false;
}

void MicrowaveBeam::fire(double wx, double uy, int dir) {
    active_ = true;
    at_right_edge_ = false;
    // A hold left by an earlier wave that took no cat is not this wave's.
    score_holds_first_step_ = false;
    last_scroll_px_ = -1.0e9;
    start_wx_ = wx;
    uy_ = uy;
    dir_ = (dir >= 0) ? 1 : -1;
    age_sec_ = 0.0;
    wx_ = wx;
}

MicrowaveBeam::StepResult MicrowaveBeam::update(double dt_sec, double scroll_px) {
    StepResult res;
    if (dt_sec <= 0.0) {
        return res;
    }
    if (active_) {
        const double v = (speed_px_per_sec_ > 0.0) ? speed_px_per_sec_ : kBeamSpeedPxPerSec;
        // A step that reached the right edge ends it on the next step, where it stands.
        if (at_right_edge_) {
            at_right_edge_ = false;
            active_ = false;
            res.beam_finished = true;
            return res;
        }
        // Past the left edge by its width (whole pixels, against the scroll the last step saw)
        // it ends where it stands, before it moves.
        const double prev_scroll_px = last_scroll_px_;
        last_scroll_px_ = scroll_px;
        if (std::floor(wx_ - 1.0 + 1e-6) + 18.0 < prev_scroll_px) {
            active_ = false;
            score_holds_first_step_ = true;
            res.beam_finished = true;
            return res;
        }
        age_sec_ += dt_sec;
        wx_ = start_wx_ + dir_ * (age_sec_ * v);
        // A pixel past the right edge it ends on the next step.
        if (wx_ >= scroll_px + kRefW + 1.0 - 1e-6) {
            at_right_edge_ = true;
        }
    }

    if (score_active_) {
        score_scroll_px_ = scroll_px;
        // Its colours stop cycling once the lead number is well past the left edge.
        // Going right they stop once it reaches the screen's right edge (the lead slot ends there).
        if (!score_holds_first_step_ && !(score_dir_ < 0 && score_wx_ - scroll_px <= kScoreColourStopPx + 1e-6)
            && !(score_dir_ > 0 && score_wx_ - scroll_px >= kRefW)) {
            score_age_sec_ += dt_sec;
        }
        if (score_from_right_edge_) {
            score_from_right_edge_ = false;
            score_wx_ = scroll_px + kRefW - 1.0;
        }
        if (score_holds_first_step_) {
            score_holds_first_step_ = false;
        } else {
            score_wx_ += score_dir_ * kScoreSpeedPxPerSec * dt_sec;
        }

        if (score_dir_ < 0) {
            const double right_edge = scroll_px + kRefW;
            if (!score_slot1_active_ && (right_edge - score_wx_) >= 13.0) {
                score_slot1_active_ = true;
            }
            if (score_has_goro_ && score_slot1_active_ && !score_slot2_active_ &&
                (right_edge - (score_wx_ + 16.0)) >= 13.0) {
                score_slot2_active_ = true;
            }
            double rightmost_wx = score_wx_;
            if (score_slot2_active_) {
                rightmost_wx = score_wx_ + 32.0;
            } else if (score_slot1_active_) {
                rightmost_wx = score_wx_ + 16.0;
            }
            if (rightmost_wx + 17.0 < scroll_px) {
                score_active_ = false;
            }
        } else {
            // Its distance from the left edge is taken unsigned: one still left of the edge
            // counts as far in.
            const double from_left = score_wx_ - scroll_px;
            if (!score_slot1_active_ && (from_left >= 13.0 || from_left < 0.0)) {
                score_slot1_active_ = true;
            }
            const double from_left2 = (score_wx_ - 16.0) - scroll_px;
            if (score_has_goro_ && score_slot1_active_ && !score_slot2_active_ &&
                (from_left2 >= 13.0 || from_left2 < 0.0)) {
                score_slot2_active_ = true;
            }
            double leftmost_wx = score_wx_;
            if (score_slot2_active_) {
                leftmost_wx = score_wx_ - 32.0;
            } else if (score_slot1_active_) {
                leftmost_wx = score_wx_ - 16.0;
            }
            if (leftmost_wx > scroll_px + kRefW) {
                score_active_ = false;
            }
        }
    }

    return res;
}

bool MicrowaveBeam::hits_cat(double cat_wx, double cat_uy, double scroll_px, bool live_cat) const {
    if (!active_) {
        return false;
    }
    if (wx_ + 17.0 < scroll_px || wx_ > scroll_px + kRefW) {
        return false;
    }
    if (!live_cat) {
        // A cat the how-to moves by script keeps the plain distance test.
        return cat_uy >= uy_ - 12.0 && cat_uy <= uy_ + 28.0 && std::abs(wx_ - cat_wx) <= 13.0;
    }
    // The game compares whole pixels, the wave where its next step puts it (it is drawn a
    // step behind the cats) and the cat at its own x: 15 px either side.
    const double v = (speed_px_per_sec_ > 0.0) ? speed_px_per_sec_ : kBeamSpeedPxPerSec;
    const double wave_x = std::floor(wx_ + dir_ * v * kSimStepSec - 1.0 + 1e-6);
    const double cat_x = std::floor(cat_wx - 1.0 + 1e-6);
    return cat_uy >= uy_ - 12.0 - 1e-6 && cat_uy <= uy_ + 28.0 + 1e-6 && std::abs(wave_x - cat_x) <= 15.0;
}

int MicrowaveBeam::start_score_popup(int swept_count,
                                     bool goro_included,
                                     double scroll_px) {
    if (swept_count <= 0) {
        return 0;
    }
    const int idx = std::min(swept_count, static_cast<int>(kWaveScorePoints.size()) - 1);
    const int pts = kWaveScorePoints[static_cast<std::size_t>(idx)] * (goro_included ? 2 : 1);

    score_active_ = true;
    score_dir_ = (dir_ >= 0) ? -1 : 1;
    score_count_idx_ = idx;
    score_has_goro_ = goro_included;
    score_uy_ = uy_ + 6.0;
    score_age_sec_ = 0.0;
    // A wave that went right ended a step after it passed the edge: that step is not in its count.
    score_lead_steps_ = (static_cast<int>(std::floor(age_sec_ / kSimStepSec + 1e-6)) - (dir_ > 0 ? 1 : 0)) % 12;
    score_scroll_px_ = scroll_px;
    score_slot1_active_ = false;
    score_slot2_active_ = false;
    // The score sets off from where the wave ended; after a wave that went right, from the
    // screen's right edge as its first step finds it.
    score_wx_ = wx_ - 1.0;
    score_from_right_edge_ = dir_ > 0;
    return pts;
}

void MicrowaveBeam::emit_draw(FrameDrawList& out, const Camera& cam) const {
    if (active_) {
        const double sx = cam.sprite_to_screen_x(wx_);
        if (sx + 16.0 > 0.0 && sx < kRefW) {
            // One 16x32 picture in three colours, 4 steps each, facing the way it travels.
            const int age_steps = static_cast<int>(std::floor(age_sec_ / kSimStepSec + 1e-6));
            ImageDrawCmd cmd;
            cmd.image = "sprites/microwave";
            cmd.frame_index = (age_steps / 4) % 3;
            cmd.frame_w = 16;
            cmd.rel_x = std::floor(sx + 1e-6) / kRefW;
            cmd.rel_y = Camera::to_rel_y(uy_);
            // Its first step is drawn unflipped whichever way it goes.
            cmd.flip_h = (dir_ > 0) && age_steps > 0;
            out.sprites.push_back(std::move(cmd));
        }
    }

    if (score_active_) {
        const int age_int = static_cast<int>(std::floor(score_age_sec_ / kSimStepSec + 1e-6));
        // Three colours, four steps each, counted on from the wave's own colour count.
        const int color_variant = ((age_int + score_lead_steps_) / 4) % 3;
        auto emit_glyph = [&](int glyph_idx, double glyph_wx) {
            const double sx = cam.sprite_to_screen_x(glyph_wx);
            if (sx + 16.0 <= 0.0 || sx >= kRefW) {
                return;
            }
            ImageDrawCmd cmd;
            cmd.image = "sprites/wave_scores";
            cmd.frame_index = glyph_idx * 3 + color_variant;
            cmd.frame_w = 16;
            cmd.rel_x = std::round(sx + 1e-6) / kRefW;
            cmd.rel_y = Camera::to_rel_y(score_uy_);
            cmd.flip_h = false;
            out.sprites.push_back(std::move(cmd));
        };

        if (score_dir_ < 0) {
            // Swept right -> moving left: [score_count_idx_]["00"]["x2"]
            emit_glyph(score_count_idx_, score_wx_);
            if (score_slot1_active_) {
                emit_glyph(0, score_wx_ + 16.0);
            }
            if (score_has_goro_ && score_slot2_active_) {
                emit_glyph(11, score_wx_ + 32.0);
            }
        } else {
            // Swept left -> moving right: leftmost glyph appears last, preserving [count]["00"]["x2"]
            if (score_has_goro_) {
                emit_glyph(11, score_wx_);
                if (score_slot1_active_) {
                    emit_glyph(0, score_wx_ - 16.0);
                }
                if (score_slot2_active_) {
                    emit_glyph(score_count_idx_, score_wx_ - 32.0);
                }
            } else {
                emit_glyph(0, score_wx_);
                if (score_slot1_active_) {
                    emit_glyph(score_count_idx_, score_wx_ - 16.0);
                }
            }
        }
    }
}

}  // namespace mappy
