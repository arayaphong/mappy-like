#ifndef MAPPY_REIMPL_WORLD_DOOR_HPP
#define MAPPY_REIMPL_WORLD_DOOR_HPP

#include "core/draw_commands.hpp"
#include "world/camera.hpp"

namespace mappy {

// Mansion door (normal wooden door or flashing power microwave door).
// Uses continuous progress [0..3] for Hybrid Smooth rendering.
class Door {
public:
    Door(double wx, double uy, bool is_power, bool opens_right);

    void enable_flashing(bool enabled, int initial_step = 1);
    void set_closed_color_idx(int idx) { closed_color_idx_ = idx; }
    void update_flash(double dt_sec);

    bool is_closed() const { return !opening_ && !closing_ && progress_ <= 0.0; }
    bool is_opening() const { return opening_ && progress_ < 3.0; }
    bool is_closing() const { return closing_; }
    bool is_open() const { return !closing_ && progress_ >= 3.0; }
    // Moving because Mappy pushed it, until the swing ends (a cat that opens it clears this).
    bool mappy_request_pending() const { return mappy_request_ && (is_opening() || closing_); }
    void set_mappy_request() { mappy_request_ = true; }
    bool is_power() const { return is_power_; }
    bool opens_right() const { return opens_right_; }
    double wx() const { return wx_; }
    double uy() const { return uy_; }
    double hinge_wx() const { return opens_right_ ? wx_ : (wx_ + 16.0); }
    double floor_uy() const { return uy_ + 8.0; }

    // Open the door if closed. Returns true if opening just began.
    bool open();
    // Open the door visually without triggering microwave wave/SFX.
    bool open_without_beam();
    // Swing a fully open door shut again (the same three steps backwards).
    // A power door that has fired its microwave closes as a normal door.
    // Returns true if closing just began.
    bool close();

    // Advance door swing animation.
    // Outputs one-shot edge triggers on the step they cross.
    struct UpdateEvents {
        bool slammed = false;         // normal door began swinging open
        bool fire_microwave = false;  // power door spawned microwave wave
        bool microwave_sfx = false;   // power door triggered sfx_microwave
    };
    UpdateEvents update(double dt_sec);

    bool is_near_actor(double actor_wx, double actor_uy) const;
    void emit_draw(FrameDrawList& out, const Camera& cam) const;

private:
    double wx_ = 0.0;
    double uy_ = 232.0;
    bool is_power_ = false;
    bool opens_right_ = true;

    bool opening_ = false;
    double open_sec_ = 0.0;
    double progress_ = 0.0;
    bool closing_ = false;
    double close_sec_ = 0.0;
    bool fired_microwave_ = false;
    bool mappy_request_ = false;

    bool flashing_ = false;
    double flash_sec_ = 0.0;
    int flash_initial_step_ = 1;
    int closed_color_idx_ = 0;

    bool emitted_slam_ = false;
    bool emitted_microwave_ = false;
    bool emitted_microwave_sfx_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_DOOR_HPP
