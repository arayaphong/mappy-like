#ifndef MAPPY_REIMPL_WORLD_MICROWAVE_HPP
#define MAPPY_REIMPL_WORLD_MICROWAVE_HPP

#include "core/draw_commands.hpp"
#include "world/camera.hpp"

namespace mappy {

// Rainbow microwave beam fired from an opened power door (1.25 px/frame, 3 cycling palettes).
class MicrowaveBeam {
public:
    void reset();
    void fire(double wx, double uy, int dir);
    void update(double dt_frames, double scroll_px);

    bool is_active() const { return active_; }
    int dir() const { return dir_; }
    double wx() const { return wx_; }
    double uy() const { return uy_; }

    bool hits_cat(double cat_wx, double cat_uy) const;
    void emit_draw(FrameDrawList& out, const Camera& cam) const;

private:
    bool active_ = false;
    double start_wx_ = 0.0;
    double wx_ = 0.0;
    double uy_ = 224.0;
    int dir_ = -1;
    double age_frames_ = 0.0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_MICROWAVE_HPP
