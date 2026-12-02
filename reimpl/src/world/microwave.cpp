#include "world/microwave.hpp"

#include "core/arcade_constants.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace mappy {

namespace {
constexpr std::array<int, 10> kWaveScorePoints = {
    0, 200, 400, 800, 1200, 1600, 2000, 3000, 4000, 5000,
};
constexpr double kScoreSpeedPxPerFrame = 3.0;
}  // namespace

void MicrowaveBeam::reset() {
    active_ = false;
    start_wx_ = 0.0;
    wx_ = 0.0;
    uy_ = 224.0;
    dir_ = -1;
    age_frames_ = 0.0;

    score_active_ = false;
    score_dir_ = -1;
    score_count_idx_ = 1;
    score_has_goro_ = false;
    score_wx_ = 0.0;
    score_uy_ = 230.0;
    score_age_frames_ = 0.0;
    score_scroll_px_ = 0.0;
    score_slot1_active_ = false;
    score_slot2_active_ = false;
}

void MicrowaveBeam::fire(double wx, double uy, int dir) {
    active_ = true;
    start_wx_ = wx;
    wx_ = wx;
    uy_ = uy;
    dir_ = (dir >= 0) ? 1 : -1;
    age_frames_ = 0.0;
}

MicrowaveBeam::StepResult MicrowaveBeam::update(double dt_frames, double scroll_px) {
    StepResult res;
    if (active_) {
        age_frames_ += dt_frames;
        wx_ = start_wx_ + dir_ * (age_frames_ * 1.25);
        // Deactivate once the 16 px beam sprite exits the visible 224 px camera window ($C89B-$C90F):
        // for howto left sweep (start=160, scroll=37), exits at age 111 (wx+15.5 = 36.75 < 37.0).
        if (wx_ + 15.5 < scroll_px || wx_ > scroll_px + kRefW) {
            active_ = false;
            res.beam_finished = true;
        }
    }

    if (score_active_) {
        score_scroll_px_ = scroll_px;
        score_age_frames_ += dt_frames;
        score_wx_ += score_dir_ * kScoreSpeedPxPerFrame * dt_frames;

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
            if (!score_slot1_active_ && (score_wx_ - scroll_px) >= 13.0) {
                score_slot1_active_ = true;
            }
            if (score_has_goro_ && score_slot1_active_ && !score_slot2_active_ &&
                ((score_wx_ - 16.0) - scroll_px) >= 13.0) {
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

bool MicrowaveBeam::hits_cat(double cat_wx, double cat_uy) const {
    if (!active_) {
        return false;
    }
    const double floor_uy = uy_ + 16.0;
    return std::abs(cat_uy - floor_uy) < 8.0 && std::abs(wx_ - cat_wx) <= 13.0;
}

bool MicrowaveBeam::hits_cat_arcade(double cat_wx, double cat_uy, double scroll_px) const {
    if (!active_) {
        return false;
    }
    if (wx_ + 17.0 < scroll_px || wx_ > scroll_px + kRefW) {
        return false;
    }
    // $C8CC-$C8E1: (beam_y - cat_y + 0x1C) <= 0x28, and |beam_x - cat_x| <= 15
    const double dy = uy_ - cat_uy;
    const double y_check = dy + 28.0;
    if (y_check < 0.0 || y_check > 40.0) {
        return false;
    }
    return std::abs(wx_ - cat_wx) <= 15.0;
}

void MicrowaveBeam::start_score_popup(int swept_count,
                                      bool goro_included,
                                      double scroll_px,
                                      HudState& hud) {
    if (swept_count <= 0) {
        return;
    }
    const int idx = std::min(swept_count, static_cast<int>(kWaveScorePoints.size()) - 1);
    const int pts = kWaveScorePoints[static_cast<std::size_t>(idx)] * (goro_included ? 2 : 1);
    hud.score_1up += pts;
    if (hud.score_1up > hud.high_score) {
        hud.high_score = hud.score_1up;
    }

    score_active_ = true;
    score_dir_ = (dir_ >= 0) ? -1 : 1;
    score_count_idx_ = idx;
    score_has_goro_ = goro_included;
    score_uy_ = uy_ + 6.0;  // uy=224 -> 230.0 ($C904 ADDA #$06)
    score_age_frames_ = 0.0;
    score_scroll_px_ = scroll_px;
    score_slot1_active_ = false;
    score_slot2_active_ = false;
    // Initial lead tile spawns just inside the exited screen edge and takes its first -3/+3 step.
    score_wx_ = (score_dir_ < 0) ? (scroll_px + kRefW - 4.0 - kScoreSpeedPxPerFrame)
                                 : (scroll_px - 4.0 + kScoreSpeedPxPerFrame);
}

void MicrowaveBeam::emit_draw(FrameDrawList& out, const Camera& cam) const {
    if (active_) {
        const double sx = cam.world_to_screen_x(wx_);
        if (sx + 16.0 > 0.0 && sx < kRefW) {
            MicrowaveDrawCmd cmd;
            cmd.rel_x = sx / kRefW;
            cmd.rel_y = Camera::to_rel_y(uy_);
            cmd.age_frames = age_frames_;
            cmd.dir_right = (dir_ > 0);
            out.sprite_microwaves.push_back(cmd);
        }
    }

    if (score_active_) {
        const int age_int = static_cast<int>(std::floor(score_age_frames_ + 1e-6));
        const int pal = (age_int / 4) % 3;
        auto emit_tile = [&](int sprite_slot, double tile_wx) {
            const double sx = cam.world_to_screen_x(tile_wx);
            if (sx + 16.0 <= 0.0 || sx >= kRefW) {
                return;
            }
            ImageDrawCmd cmd;
            cmd.image = "sprites/wave_scores";
            cmd.frame_index = sprite_slot * 3 + pal;
            cmd.frame_w = 16;
            cmd.rel_x = sx / kRefW;
            cmd.rel_y = Camera::to_rel_y(score_uy_);
            cmd.flip_h = false;
            out.sprites.push_back(std::move(cmd));
        };

        if (score_dir_ < 0) {
            // Swept right -> moving left: [score_count_idx_]["00"]["x2"]
            emit_tile(score_count_idx_, score_wx_);
            if (score_slot1_active_) {
                emit_tile(0, score_wx_ + 16.0);
            }
            if (score_has_goro_ && score_slot2_active_) {
                emit_tile(11, score_wx_ + 32.0);
            }
        } else {
            // Swept left -> moving right: leftmost slot appears last, preserving [count]["00"]["x2"]
            if (score_has_goro_) {
                emit_tile(11, score_wx_);
                if (score_slot1_active_) {
                    emit_tile(0, score_wx_ - 16.0);
                }
                if (score_slot2_active_) {
                    emit_tile(score_count_idx_, score_wx_ - 32.0);
                }
            } else {
                emit_tile(0, score_wx_);
                if (score_slot1_active_) {
                    emit_tile(score_count_idx_, score_wx_ - 16.0);
                }
            }
        }
    }
}

}  // namespace mappy
