#ifndef MAPPY_REIMPL_CORE_CONTROL_EVENTS_HPP
#define MAPPY_REIMPL_CORE_CONTROL_EVENTS_HPP

#include "core/input.hpp"

namespace mappy {

// Held logical switch states across coin, start, and player controls.
struct ControlState {
    bool coin1 = false;
    bool coin2 = false;
    bool service1 = false;
    bool start1 = false;
    bool start2 = false;
    bool p1_left = false;
    bool p1_right = false;
    bool p1_button = false;
};

// Per-step control summary combining edge triggers and held movement input.
struct ControlStepEvents {
    int coins_inserted = 0;
    bool start1_pressed = false;
    bool start2_pressed = false;
    bool p1_door_pressed = false;
    PlayerInput p1_input{};
};

inline ControlState combine_control_states(const ControlState& a, const ControlState& b) {
    ControlState out;
    out.coin1 = a.coin1 || b.coin1;
    out.coin2 = a.coin2 || b.coin2;
    out.service1 = a.service1 || b.service1;
    out.start1 = a.start1 || b.start1;
    out.start2 = a.start2 || b.start2;
    out.p1_left = a.p1_left || b.p1_left;
    out.p1_right = a.p1_right || b.p1_right;
    out.p1_button = a.p1_button || b.p1_button;
    return out;
}

inline ControlStepEvents compute_step_events(const ControlState& prev, const ControlState& curr) {
    ControlStepEvents ev;
    if (!prev.coin1 && curr.coin1) {
        ++ev.coins_inserted;
    }
    if (!prev.coin2 && curr.coin2) {
        ++ev.coins_inserted;
    }
    if (!prev.service1 && curr.service1) {
        ++ev.coins_inserted;
    }
    ev.start1_pressed = (!prev.start1 && curr.start1);
    ev.start2_pressed = (!prev.start2 && curr.start2);
    // Left takes priority when both directions are held simultaneously.
    if (curr.p1_left) {
        ev.p1_input.move_x = -1;
    } else if (curr.p1_right) {
        ev.p1_input.move_x = 1;
    }
    ev.p1_door_pressed = (!prev.p1_button && curr.p1_button);
    ev.p1_input.action_door = ev.p1_door_pressed;
    return ev;
}

}  // namespace mappy

#endif  // MAPPY_REIMPL_CORE_CONTROL_EVENTS_HPP
