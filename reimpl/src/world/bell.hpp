#ifndef MAPPY_REIMPL_WORLD_BELL_HPP
#define MAPPY_REIMPL_WORLD_BELL_HPP

#include "core/draw_commands.hpp"
#include "world/camera.hpp"
#include "world/mansion_layout.hpp"

namespace mappy {

// A bell hanging above an outer shaft (rounds 8-10). It swings while it hangs; when Mappy
// bounces up under it, it falls down the shaft and stuns the cats it passes (once a round).
class Bell {
public:
    enum class State { Hanging, Falling, Gone };

    explicit Bell(const BellDef& def);

    // One simulation step (Mappy's position after his move this step).
    void step(double mappy_wx, double mappy_uy);
    // The bell dropped this step (not on its last step) and touches a cat at (cat_wx, cat_uy).
    bool hits(double cat_wx, double cat_uy) const;

    State state() const { return state_; }
    const char* state_name() const;
    double wx() const { return wx_; }
    double uy() const { return uy_; }
    int picture() const { return picture_; }

    void emit_draw(FrameDrawList& out, const Camera& cam) const;

private:
    State state_ = State::Hanging;
    double wx_ = 0.0;
    double uy_ = 48.0;
    int swing_steps_ = 0;
    int picture_ = 0;
    bool dropped_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_BELL_HPP
