#ifndef MAPPY_REIMPL_WORLD_TRAMPOLINE_HPP
#define MAPPY_REIMPL_WORLD_TRAMPOLINE_HPP

#include "core/draw_commands.hpp"
#include "world/camera.hpp"

namespace mappy {

// Interactive procedural parabola trampoline in a mansion shaft.
// Tracks bounce fatigue color: Green (0) -> Blue (1) -> Yellow (2) -> Red (3) -> Broken (4).
class Trampoline {
public:
    Trampoline(double wx, double uy, double width);

    void set_dip(double dip);
    void increment_bounce();
    void reset_bounce();

    // Shared 11-frame trampoline dip/rebound phase ($20A0+1) for arcade Cat physics ($E948).
    int arcade_phase() const { return arcade_phase_; }
    void trigger_cat_dip();
    void step_arcade_phase();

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
    int bounce_count_ = 0;
    int arcade_phase_ = 0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_TRAMPOLINE_HPP
