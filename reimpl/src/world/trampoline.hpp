#ifndef MAPPY_REIMPL_WORLD_TRAMPOLINE_HPP
#define MAPPY_REIMPL_WORLD_TRAMPOLINE_HPP

#include "core/draw_commands.hpp"
#include "world/camera.hpp"

namespace mappy {

// Interactive procedural parabola trampoline in a mansion shaft.
// Tracks bounce fatigue color: Green (0) -> Blue (1) -> Yellow (2) -> Red (3) -> Broken (4).
// Spec: knowledge/maps/states.yaml trampoline.* and draw rules trampoline.color/dip.
// The count and the picture are kept apart: the picture is redrawn only when the
// count goes up or Mappy lands on a floor, so clearing the count after Mappy fell
// through leaves the torn red picture in place.
class Trampoline {
public:
    Trampoline(double wx, double uy, double width);

    void set_dip(double dip);
    void increment_bounce();
    void reset_bounce();
    // Mappy fell through; the count goes back to 0, the picture stays.
    void clear_count_keep_picture() { bounce_count_ = 0; }

    // Continuous spring dip-and-rebound oscillation triggered by cat bounces.
    void trigger_bounce_wave();
    // A wave a cat starts begins the step after the landing and shows a step late, like the cat
    // itself (MansionWorld calls capture_shown before anything moves in a step).
    void trigger_bounce_wave_lagged();
    void capture_shown();
    void update(double dt_sec);
    double landing_dip_sec() const;

    bool is_broken() const { return bounce_count_ >= 4; }
    int bounce_count() const { return bounce_count_; }
    double wx() const { return wx_; }
    double uy() const { return uy_; }
    double width() const { return width_; }

    void emit_draw(FrameDrawList& out, const Camera& cam) const;

private:
    RgbColor current_color() const;

    double wx_ = 0.0;
    double uy_ = 261.0;
    double width_ = 28.0;
    double dip_ = 0.0;
    double shown_dip_ = 0.0;
    bool lag_display_ = false;
    int bounce_count_ = 0;
    int drawn_count_ = 0;  // count the picture was last drawn for
    bool bounce_wave_active_ = false;
    bool visual_override_ = false;
    double bounce_wave_sec_ = 0.0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_TRAMPOLINE_HPP
