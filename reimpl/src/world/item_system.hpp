#ifndef MAPPY_REIMPL_WORLD_ITEM_SYSTEM_HPP
#define MAPPY_REIMPL_WORLD_ITEM_SYSTEM_HPP

#include "core/draw_commands.hpp"
#include "core/hud.hpp"
#include "world/camera.hpp"
#include "world/mansion_layout.hpp"

#include <string>
#include <vector>

namespace mappy {

// Manages all collectible mansion items, Mappy's active-pair blinking rule,
// timed score popups (~2.0 s), x2..x6 multiplier badges (~1.98 s), and item SFX.
class ItemSystem {
public:
    struct Instance {
        ItemDef def;
        bool collected = false;
        double blink_sec = 0.0;
        double popup_sec = 0.0;
        int multiplier = 1;   // score multiplier of this pickup (1, or 2..6 for a completed pair)
        int mult_badge = -1;  // -1 = none, 0 = x2 .. 4 = x6
        bool hold_hidden = false;  // its blink just stopped while hidden: still hidden a step
    };

    void load(const std::vector<ItemDef>& defs);
    static bool blink_hidden(const Instance& inst);
    void set_visible(bool visible) { visible_ = visible; }
    bool is_visible() const { return visible_; }
    bool all_collected() const;
    int remaining_count() const {
        int count = 0;
        for (const Instance& inst : items_) {
            if (!inst.collected) {
                ++count;
            }
        }
        return count;
    }
    // A new life: the score signs go, and the pairs start over (no blink, the count back to 0).
    void clear_popups_for_respawn();
    const std::vector<Instance>& items() const { return items_; }
    int completed_pairs() const { return completed_pairs_; }
    int active_blink_pair() const { return active_blink_pair_; }
    bool any_badge_showing() const {
        for (const Instance& inst : items_) {
            if (inst.collected && inst.mult_badge >= 0
                && inst.popup_sec + kTimeEpsilon < 120.0 * kSimStepSec) {
                return true;
            }
        }
        return false;
    }

    void step(double dt_sec,
              double mappy_wx,
              double mappy_uy,
              bool mappy_can_pickup,
              HudState& hud,
              std::vector<std::string>& sfx_out);

    // The pair badge's colour clock runs only while a badge is on the screen, and it is one
    // clock for the whole game: a new badge goes on from where the last one stopped.
    void step_badge_colour(double dt_sec, const Camera& cam);

    void emit_draw(FrameDrawList& out, const Camera& cam) const;

private:
    bool badge_on_screen(const Instance& inst, const Camera& cam) const;

    int count_uncollected_in_pair(int pair_id) const;

    std::vector<Instance> items_;
    bool visible_ = true;
    int active_blink_pair_ = -1;
    int completed_pairs_ = 0;
    static double badge_colour_sec_;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_ITEM_SYSTEM_HPP
