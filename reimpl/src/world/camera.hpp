#ifndef MAPPY_REIMPL_WORLD_CAMERA_HPP
#define MAPPY_REIMPL_WORLD_CAMERA_HPP

#include "core/constants.hpp"

#include <algorithm>
#include <cmath>

namespace mappy {

// Horizontal follow-camera for a 480-px-wide mansion viewed through the 224-px portrait window.
// Follow-camera: scroll_px stays at target_wx - 104 within [1, max_scroll_px], moved step by step.
class Camera {
public:
    static constexpr double kFollowColumnPx = 104.0;
    static constexpr double kSpriteMinScrollPx = 2.0;
    static constexpr double kPlayerMinScrollPx = -1.0;
    // Positions build up from fractional steps: a stop counts once the target is within this of it.
    static constexpr double kStopEpsPx = 1e-6;

    explicit Camera(double max_scroll_px = 232.0) : max_scroll_px_(max_scroll_px) {}

    void reset(double max_scroll_px = 232.0) {
        max_scroll_px_ = max_scroll_px;
        scroll_px_ = 1.0;
        player_scroll_px_ = 1.0;
        has_target_ = false;
        locked_ = false;
        player_column_shift_px_ = 0.0;
    }

    void lock_at(double scroll_px) {
        locked_ = true;
        scroll_px_ = std::clamp(scroll_px, 1.0, max_scroll_px_);
        player_scroll_px_ = scroll_px_;
        has_target_ = false;
        player_column_shift_px_ = 0.0;
    }

    void lock_unclamped(double scroll_px) {
        locked_ = true;
        scroll_px_ = scroll_px;
        player_scroll_px_ = scroll_px_;
        has_target_ = false;
        player_column_shift_px_ = 0.0;
    }

    void unlock() { locked_ = false; }

    void set_scroll(double scroll_px) {
        scroll_px_ = std::clamp(scroll_px, 1.0, max_scroll_px_);
        player_scroll_px_ = scroll_px_;
        has_target_ = false;
        player_column_shift_px_ = 0.0;
    }

    // The follow moves the playfield by the target's own step while the target is between the
    // two scroll stops, and snaps to a stop once the target reaches it. The left stop holds
    // through the target's first pixel back out, so the playfield comes back a pixel further
    // along than it went in.
    void follow(double target_wx) {
        if (!locked_) {
            const double left_stop_wx = kFollowColumnPx + 1.0;
            const double right_stop_wx = max_scroll_px_ + kFollowColumnPx;
            const bool at_right_stop = has_target_ && scroll_px_ >= max_scroll_px_;
            const bool was_left_stop = has_target_ && scroll_px_ <= 1.0;
            if (!has_target_) {
                scroll_px_ = std::clamp(target_wx - kFollowColumnPx, 1.0, max_scroll_px_);
            } else if (target_wx < target_wx_) {
                // Walking back in it follows one pixel further than where it started going out.
                if (target_wx <= left_stop_wx - 1.0 + kStopEpsPx) {
                    scroll_px_ = 1.0;
                } else if (target_wx < right_stop_wx - kStopEpsPx) {
                    scroll_px_ = std::max(1.0, scroll_px_ + (target_wx - target_wx_));
                }
            } else if (target_wx > target_wx_) {
                if (target_wx + kStopEpsPx >= right_stop_wx) {
                    scroll_px_ = max_scroll_px_;
                } else if (target_wx > left_stop_wx - 1.0 + kStopEpsPx) {
                    scroll_px_ = std::min(max_scroll_px_, scroll_px_ + (target_wx - target_wx_));
                }
            }
            const bool left_right_stop = at_right_stop && scroll_px_ < max_scroll_px_;
            // The player's own scroll also moves by his step, from its left stop: a step of
            // more than a pixel out of it (a door throw) leaves him that much further along.
            const double player_left_wx = kFollowColumnPx + kPlayerMinScrollPx;
            const bool left_player_stop = has_target_ && target_wx_ < player_left_wx - kStopEpsPx
                && target_wx > player_left_wx + kStopEpsPx;
            const double prev_target_wx = target_wx_;
            target_wx_ = target_wx;
            has_target_ = true;
            if (left_player_stop) {
                player_column_shift_px_ = player_left_wx - prev_target_wx;
            } else if ((scroll_px_ <= 1.0 && was_left_stop) || scroll_px_ >= max_scroll_px_) {
                // Back at the left stop the player's scroll follows it a step later.
                player_column_shift_px_ = 0.0;
            } else if (left_right_stop) {
                // Leaving the right stop the player keeps the column he reached there.
                player_column_shift_px_ = scroll_px_ - (target_wx - kFollowColumnPx);
            }
            player_scroll_px_ = std::clamp(target_wx - kFollowColumnPx + player_column_shift_px_,
                                           kPlayerMinScrollPx, max_scroll_px_);
        }
    }

    double scroll_px() const { return scroll_px_; }
    double snapped_scroll_px() const { return std::ceil(scroll_px_ - kStopEpsPx); }
    double scroll_rel_x() const { return snapped_scroll_px() / kRefW; }

    double world_to_screen_x(double wx) const { return wx - snapped_scroll_px(); }
    // Sprites: when the follow runs into the far left, the playfield stops a pixel before
    // the sprites do; a camera held in place moves both together.
    double sprite_to_screen_x(double wx) const {
        const double s = snapped_scroll_px();
        return wx - (locked_ ? s : std::max(s, kSpriteMinScrollPx));
    }
    // The followed player holds its fixed screen column a little past where the playfield
    // stops scrolling at the far left.
    double player_to_screen_x(double wx) const {
        return (has_target_ && wx == target_wx_) ? wx - player_scroll_px_ : wx - snapped_scroll_px();
    }
    void forget_target() { has_target_ = false; }
    double to_rel_x(double wx) const { return (wx - snapped_scroll_px()) / kRefW; }
    static double to_rel_y(double uy) { return uy / kRefH; }

private:
    double max_scroll_px_ = 232.0;
    double scroll_px_ = 1.0;
    double player_scroll_px_ = 1.0;
    double player_column_shift_px_ = 0.0;
    double target_wx_ = 0.0;
    bool has_target_ = false;
    bool locked_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_CAMERA_HPP
