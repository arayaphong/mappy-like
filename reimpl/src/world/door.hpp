#ifndef MAPPY_REIMPL_WORLD_DOOR_HPP
#define MAPPY_REIMPL_WORLD_DOOR_HPP

#include "core/draw_commands.hpp"
#include "world/camera.hpp"

namespace mappy {

// Game-wide door clock. One counter for the whole game counts down every step; while the doors run,
// the door work happens each time its low three bits read 5, and the counter starts over from 0.
// Every door swing step and every power-door colour change waits for this beat.
class DoorClock {
public:
    static void reset();
    static void advance(double dt_sec);
    static void set_running(bool running);
    // Starts the doors as if they had run this step: a beat due on this step's count is taken.
    // Returns true when it is.
    static bool start_with_this_step();
    static bool running();
    // Number of beats since the game started.
    static long beats();
    // Beats before this step's door work: a door asked to move during a step still takes
    // that step's beat (the door work runs after everyone else).
    static long beats_before_step();
    // True when the step before this one had a beat.
    static bool beat_last_step();
};

// Game-wide chimney clock: another counter that counts down every step. A cat waiting above the
// chimney counts one beat on each step that finds bit 5 of it clear, and clears it; a cat carried
// there by the wave clears it as it arrives, a HURRY reinforcement does not.
class ChimneyClock {
public:
    static void reset();
    static void advance(double dt_sec);
    static void clear();
    // Number of whole steps played since reset (one check a step for a waiting cat).
    static long steps();
    // A waiting cat's check for this step: true on a beat (the counter is cleared).
    static bool take_beat();
};

// Mansion door (normal wooden door or flashing power microwave door).
// Uses continuous progress [0..3] for Hybrid Smooth rendering.
class Door {
public:
    Door(double wx, double uy, bool is_power, bool opens_right);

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
    // The shutting step a press takes on the previous step's beat (the game's press and swing
    // came in one step, a step before Mappy's here).
    bool took_press_beat() const { return same_frame_due_; }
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
    // A power door that fired keeps its open picture until the swing next redraws it; those
    // leaf tiles are not door tiles to Mappy's standing check.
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
    bool same_frame_due_ = false;
    double progress_before_ = 0.0;
    bool moved_by_beat_ = false;
    bool closing_before_ = false;
    bool same_frame_draw_ = false;

    long swing_seen_beats_ = 0;
    bool flashing_ = false;
    long flash_start_beats_ = 0;
    int closed_color_idx_ = 0;
    int leaf_palette_ = 0;

    bool emitted_slam_ = false;
    bool emitted_microwave_ = false;
    bool emitted_microwave_sfx_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_DOOR_HPP
