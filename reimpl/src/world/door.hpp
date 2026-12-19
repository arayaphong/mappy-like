#ifndef MAPPY_REIMPL_WORLD_DOOR_HPP
#define MAPPY_REIMPL_WORLD_DOOR_HPP

#include "core/draw_commands.hpp"
#include "world/camera.hpp"

namespace mappy {

// Periodic beat scheduler for mansion doors (3 simulation steps per swing/flash beat).
class DoorTimer {
public:
    static constexpr int kBeatIntervalSteps = 3;
    static constexpr int kIdleCycleSteps = 8;

    void reset();
    void advance(double dt_sec);
    void set_running(bool running);
    bool start_with_this_step();
    bool running() const { return running_; }
    long beats() const { return beats_; }
    long beats_before_step() const { return beats_ - (beat_this_step_ ? 1 : 0); }
    bool beat_last_step() const { return beat_last_step_; }

private:
    int steps_until_beat_ = kBeatIntervalSteps;
    bool running_ = false;
    long beats_ = 0;
    double carry_sec_ = 0.0;
    int saved_steps_before_beat_ = -1;
    bool beat_this_step_ = false;
    bool beat_last_step_ = false;
};

// Cooldown timer pacing cat releases from the roof chimney (32-step cooldown, 32-step release window).
class ChimneyTimer {
public:
    static constexpr int kCooldownSteps = 32;
    static constexpr int kReleaseWindowSteps = 32;

    void reset();
    void advance(double dt_sec);
    void restart_cooldown();
    long steps() const { return steps_; }
    bool try_take_release_beat();

private:
    int cooldown_steps_ = 17;
    int window_steps_ = kReleaseWindowSteps;
    long steps_ = 0;
    double carry_sec_ = 0.0;
};

// Mansion door (normal wooden door or flashing power microwave door).
// Uses continuous progress [0..3] for Hybrid Smooth rendering.
class Door {
public:
    Door(double wx, double uy, bool is_power, bool opens_right, const DoorTimer* timer = nullptr);

    // Power doors take the game-wide colour on every door clock beat from now on.
    void enable_flashing(bool enabled);
    void set_closed_color_idx(int idx) { closed_color_idx_ = idx; }
    void update_flash(double dt_sec);
    // Shows the colour of the current beat count again (after a beat is taken back).
    void refresh_flash_color();
    // The colour of the present beat now, without waiting for the next one.
    void show_beat_color();

    bool is_closed() const { return !opening_ && !closing_ && progress_ <= 0.0; }
    bool is_opening() const { return opening_ && progress_ < 3.0; }
    bool is_closing() const { return closing_; }
    // The game's swing frame: 0 shut, 1-2 opening, 3 open, 4-5 shutting.
    int swing_frame() const {
        const int p = static_cast<int>(progress_ + 0.5);
        return closing_ ? (p >= 3 ? 3 : 6 - p) : p;
    }
    // The swing Mappy sees: he runs a step behind the doors, so a beat they took in the last
    // step (other than one he asked for on his own frame) is not his yet.
    int mappy_swing_frame() const {
        const double p0 = moved_by_beat_ ? progress_before_ : progress_;
        const int p = static_cast<int>(p0 + 0.5);
        return mappy_sees_closing() ? (p >= 3 ? 3 : 6 - p) : p;
    }
    // Shutting as Mappy sees it: a door that shut on the last beat is still on its last step to him.
    bool mappy_sees_closing() const { return closing_ || (moved_by_beat_ && closing_before_); }
    // Shutting and past the open frame.
    bool has_swung_shut() const { return closing_ && progress_ < 3.0 - 1e-6; }
    // Shutting, and its first shutting step falls in this step's door work.
    bool takes_shut_step_now() const;
    // True when a press consumed the previous beat immediately.
    bool took_press_beat() const { return press_beat_taken_; }
    bool is_open() const { return !closing_ && progress_ >= 3.0; }
    // Moving because Mappy pushed it, until the swing ends (a cat that opens it clears this).
    bool mappy_request_pending() const { return mappy_request_ && (is_opening() || closing_); }
    void set_mappy_request() { mappy_request_ = true; }
    // The last door Mappy pressed: the cats it knocks score even when a cat opened it.
    bool last_mappy_press() const { return last_mappy_press_; }
    void set_last_mappy_press(bool last) { last_mappy_press_ = last; }
    bool is_power() const { return is_power_; }
    // A power door that has launched its wave is a normal door for the rest of the round.
    bool power_spent() const { return fired_microwave_ || (was_power_ && !is_power_); }
    // A fired power door keeps its open panel appearance until the next swing step;
    // that open panel does not count as a closed barrier for Mappy's standing check.
    bool shows_power_open_leaf() const { return power_leaf_ && mappy_swing_frame() == 3; }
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
    // Mappy runs one step behind the doors: a swing he asks for on a beat frame takes the
    // beat of the step before and shows on the frame he asked.
    void take_last_beat();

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
    bool was_power_ = false;
    bool opens_right_ = true;
    const DoorTimer* timer_ = nullptr;

    bool opening_ = false;
    double open_sec_ = 0.0;
    double microwave_fired_sec_ = 0.0;
    bool microwave_due_ = false;
    double progress_ = 0.0;
    bool closing_ = false;
    bool fired_microwave_ = false;
    bool power_leaf_ = false;
    bool mappy_request_ = false;
    bool last_mappy_press_ = false;
    bool press_beat_taken_ = false;
    double progress_before_ = 0.0;
    bool moved_by_beat_ = false;
    bool closing_before_ = false;

    long swing_seen_beats_ = 0;
    bool flashing_ = false;
    long flash_start_beats_ = 0;
    int closed_color_idx_ = 0;
    int leaf_color_idx_ = 0;

    bool emitted_slam_ = false;
    bool emitted_microwave_ = false;
    bool emitted_microwave_sfx_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_DOOR_HPP
