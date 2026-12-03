#ifndef MAPPY_REIMPL_WORLD_CAMERA_HPP
#define MAPPY_REIMPL_WORLD_CAMERA_HPP

#include "core/constants.hpp"

#include <algorithm>

namespace mappy {

// Horizontal follow-camera for a 480-px-wide mansion viewed through the 224-px portrait window.
// Standard follow formula: scroll_px = clamp(target_wx - 104, 1, max_scroll_px).
class Camera {
public:
    explicit Camera(double max_scroll_px = 232.0) : max_scroll_px_(max_scroll_px) {}

    void reset(double max_scroll_px = 232.0) {
        max_scroll_px_ = max_scroll_px;
        scroll_px_ = 1.0;
        locked_ = false;
    }

    void lock_at(double scroll_px) {
        locked_ = true;
        scroll_px_ = std::clamp(scroll_px, 1.0, max_scroll_px_);
    }

    void lock_unclamped(double scroll_px) {
        locked_ = true;
        scroll_px_ = scroll_px;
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

    double scroll_px() const { return scroll_px_; }
    double scroll_rel_x() const { return scroll_px_ / kRefW; }

    double world_to_screen_x(double wx) const { return wx - scroll_px_; }
    double to_rel_x(double wx) const { return (wx - scroll_px_) / kRefW; }
    static double to_rel_y(double uy) { return uy / kRefH; }

private:
    double max_scroll_px_ = 232.0;
    double scroll_px_ = 1.0;
    bool locked_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_CAMERA_HPP
