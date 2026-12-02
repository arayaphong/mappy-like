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
// 121-frame score popups, 120-frame x2/x3/x4 multiplier badges, and item SFX.
class ItemSystem {
public:
    struct Instance {
        ItemDef def;
        bool collected = false;
        double blink_frames = 0.0;
        double popup_frames = 0.0;
        int mult_badge = -1;  // -1 = none, 0 = x2, 1 = x3, 2 = x4
    };

    void load(const std::vector<ItemDef>& defs);
    void set_visible(bool visible) { visible_ = visible; }
    bool is_visible() const { return visible_; }
    const std::vector<Instance>& items() const { return items_; }

    void step(double dt_frames,
              double mappy_wx,
              double mappy_uy,
              bool mappy_can_pickup,
              HudState& hud,
              std::vector<std::string>& sfx_out);

    void emit_draw(FrameDrawList& out, const Camera& cam) const;

private:
    int count_uncollected_in_pair(int pair_id) const;

    std::vector<Instance> items_;
    bool visible_ = true;
    int active_blink_pair_ = -1;
    int completed_pairs_ = 0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_ITEM_SYSTEM_HPP
