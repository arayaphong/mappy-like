#ifndef MAPPY_REIMPL_WORLD_CAMERA_HPP
#define MAPPY_REIMPL_WORLD_CAMERA_HPP

#include "core/arcade_constants.hpp"

#include <algorithm>

namespace mappy {

// Horizontal follow-camera for a 480-px-wide mansion viewed through the 224-px portrait window.
// Arcade scroll formula: scroll_px = clamp(mappy_wx - 104, 1, max_scroll_px).
class Camera {
public:
    explicit Camera(double max_scroll_px = 232.0) : max_scroll_px_(max_scroll_px) {}

    void reset(double max_scroll_px = 232.0) {
        max_scroll_px_ = max_scroll_px;
        scroll_px_ = 1.0;
        locked_ = false;
        arcade_hysteresis_ = false;
    }

    void set_arcade_hysteresis(bool enabled) { arcade_hysteresis_ = enabled; }

    void lock_at(double scroll_px) {
        locked_ = true;
        scroll_px_ = std::clamp(scroll_px, 1.0, max_scroll_px_);
    }

    void unlock() { locked_ = false; }

    void set_scroll(double scroll_px) {
        scroll_px_ = std::clamp(scroll_px, 1.0, max_scroll_px_);
    }

    void follow(double target_wx) {
        if (!locked_) {
            scroll_px_ = std::clamp(target_wx - 104.0, 1.0, max_scroll_px_);
        }
    }

    // Directional 1-px camera scroll hysteresis ($E5FF-$E61E / $E76C-$E789) + center screen pinning ($C081-$C0C4).
    void follow_step(double prev_wx, double new_wx) {
        if (locked_) {
            return;
        }
        if (!arcade_hysteresis_) {
            follow(new_wx);
            return;
        }
        const double dx = new_wx - prev_wx;
        if (dx < -1e-9) {
            if (new_wx <= 104.0) {
                scroll_px_ = 1.0;
            } else if (new_wx < 336.0) {
                scroll_px_ = std::clamp(scroll_px_ + dx, 1.0, max_scroll_px_);
            }
        } else if (dx > 1e-9) {
            if (new_wx >= 336.0) {
                scroll_px_ = max_scroll_px_;
            } else if (new_wx >= 105.0) {
                scroll_px_ = std::clamp(scroll_px_ + dx, 1.0, max_scroll_px_);
            }
        }
    }

    double scroll_px() const { return scroll_px_; }
    double scroll_rel_x() const { return scroll_px_ / kRefW; }

    double world_to_screen_x(double wx) const { return wx - scroll_px_; }
    double mappy_screen_x(double wx) const {
        if (!arcade_hysteresis_ || locked_) {
            return world_to_screen_x(wx);
        }
        if (wx < 104.0) {
            return wx + 1.0;
        }
        if (wx >= 336.0) {
            return wx - max_scroll_px_;
        }
        return 104.0;
    }
    double to_rel_x(double wx) const { return (wx - scroll_px_) / kRefW; }
    static double to_rel_y(double uy) { return uy / kRefH; }

private:
    double max_scroll_px_ = 232.0;
    double scroll_px_ = 1.0;
    bool locked_ = false;
    bool arcade_hysteresis_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_CAMERA_HPP
