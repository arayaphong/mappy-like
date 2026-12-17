#include "world/item_system.hpp"

#include "core/constants.hpp"

#include <algorithm>
#include <cmath>

namespace mappy {

namespace {
constexpr double kScorePopupSec = 121.0 * kSimStepSec;
constexpr double kMultiplierBadgeSec = 120.0 * kSimStepSec;
constexpr double kBlinkToggleSec = 4.0 * kSimStepSec;
constexpr int kMaxMultiplier = 6;
}  // namespace

void ItemSystem::load(const std::vector<ItemDef>& defs) {
    items_.clear();
    items_.reserve(defs.size());
    for (const ItemDef& def : defs) {
        Instance inst;
        inst.def = def;
        items_.push_back(inst);
    }
    visible_ = true;
    active_blink_pair_ = -1;
    completed_pairs_ = 0;
}

int ItemSystem::count_uncollected_in_pair(int pair_id) const {
    int count = 0;
    for (const Instance& inst : items_) {
        if (!inst.collected && inst.def.pair_id == pair_id) {
            ++count;
        }
    }
    return count;
}

bool ItemSystem::all_collected() const {
    if (items_.empty()) {
        return false;
    }
    for (const Instance& inst : items_) {
        if (!inst.collected) {
            return false;
        }
    }
    return true;
}

void ItemSystem::clear_popups_for_respawn() {
    // A new life ends the pairs: no partner blinks and the next pair scores x2 again.
    for (Instance& inst : items_) {
        if (inst.collected) {
            inst.popup_sec = 999.0;
        }
        inst.blink_sec = 0.0;
        inst.hold_hidden = false;
    }
    active_blink_pair_ = -1;
    completed_pairs_ = 0;
}

// Shown for 4 steps, hidden for 4 (a partner earlier in the list starts a step late).
bool ItemSystem::blink_hidden(const Instance& inst) {
    return inst.blink_sec > -kTimeEpsilon
        && (static_cast<int>(std::floor(inst.blink_sec / kBlinkToggleSec + 1e-6)) & 1) != 0;
}

void ItemSystem::step(double dt_sec,
                      double mappy_wx,
                      double mappy_uy,
                      bool mappy_can_pickup,
                      HudState& hud,
                      std::vector<std::string>& sfx_out) {
    if (dt_sec <= 0.0) {
        return;
    }
    // 1. Advance active blink and popup timers before resolving new pickups on this step.
    for (Instance& inst : items_) {
        inst.hold_hidden = false;
        if (!inst.collected) {
            if (visible_ && active_blink_pair_ == inst.def.pair_id) {
                inst.blink_sec += dt_sec;
            }
        } else {
            inst.popup_sec += dt_sec;
        }
    }

    if (!visible_ || !mappy_can_pickup) {
        return;
    }

    // 2. Check Mappy pickup overlap in slot order.
    for (Instance& inst : items_) {
        if (inst.collected) {
            continue;
        }
        const bool same_floor = std::abs(mappy_uy - inst.def.uy) < 4.0;
        const double whole_wx = std::floor(mappy_wx + 1e-6);
        const bool in_x = (whole_wx + 1e-6 >= inst.def.wx - inst.def.pickup_left_ext)
                       && (whole_wx - 1e-6 <= inst.def.wx + inst.def.pickup_right_ext);
        if (!same_floor || !in_x) {
            continue;
        }

        inst.collected = true;
        inst.popup_sec = 0.0;

        if (active_blink_pair_ == inst.def.pair_id) {
            // Every completed pair raises the multiplier (x2 .. x6); there is one badge on screen
            // at a time, so a pair completed while a badge still shows scores without one.
            bool badge_showing = false;
            for (const Instance& other : items_) {
                if (other.collected && other.mult_badge >= 0
                    && other.popup_sec + kTimeEpsilon < kMultiplierBadgeSec) {
                    badge_showing = true;
                }
            }
            ++completed_pairs_;
            inst.multiplier = std::min(completed_pairs_ + 1, kMaxMultiplier);
            inst.mult_badge = badge_showing ? -1 : inst.multiplier - 2;
            active_blink_pair_ = -1;
        } else {
            // A pair that was blinking stops; one hidden at that moment stays so for this step.
            for (Instance& other : items_) {
                if (!other.collected && active_blink_pair_ >= 0
                    && other.def.pair_id == active_blink_pair_ && blink_hidden(other)) {
                    other.hold_hidden = true;
                }
            }
            if (count_uncollected_in_pair(inst.def.pair_id) > 0) {
                active_blink_pair_ = inst.def.pair_id;
                // The goods are counted in list order: a partner after the taken one has its
                // first blink step counted on this step, one before it only from the next.
                const std::size_t taken = static_cast<std::size_t>(&inst - items_.data());
                for (std::size_t j = 0; j < items_.size(); ++j) {
                    Instance& other = items_[j];
                    if (!other.collected && other.def.pair_id == inst.def.pair_id) {
                        other.blink_sec = (j > taken) ? 0.0 : -kSimStepSec;
                    }
                }
            } else {
                active_blink_pair_ = -1;
            }
        }

        const int base_pts = (inst.def.item_type + 1) * 100;
        if (add_score(hud, base_pts * inst.multiplier)) {
            sfx_out.emplace_back("sfx_extra_life");
        }

        sfx_out.emplace_back("sfx_item");
    }
}

double ItemSystem::badge_colour_sec_ = 0.0;

bool ItemSystem::badge_on_screen(const Instance& inst, const Camera& cam) const {
    if (!visible_ || !inst.collected || inst.mult_badge < 0 || inst.popup_sec + kTimeEpsilon >= kMultiplierBadgeSec) {
        return false;
    }
    // Its colour clock runs while it is on the screen, measured in whole pixels.
    const double mx = std::round(cam.sprite_to_screen_x(inst.def.score_wx + 16.0));
    return mx + 16.0 > 0.0 && mx < kRefW;
}

void ItemSystem::step_badge_colour(double dt_sec, const Camera& cam) {
    for (const Instance& inst : items_) {
        if (badge_on_screen(inst, cam)) {
            badge_colour_sec_ += dt_sec;
            return;
        }
    }
}

void ItemSystem::emit_draw(FrameDrawList& out, const Camera& cam) const {
    if (!visible_) {
        return;
    }

    for (const Instance& inst : items_) {
        if (!inst.collected) {
            if (inst.hold_hidden || (active_blink_pair_ == inst.def.pair_id && blink_hidden(inst))) {
                continue;
            }
            const double sx = cam.sprite_to_screen_x(inst.def.wx);
            if (sx + 16.0 > 0.0 && sx < kRefW) {
                ImageDrawCmd cmd;
                cmd.image = "sprites/items";
                cmd.frame_index = inst.def.item_type;
                cmd.frame_w = 16;
                cmd.rel_x = sx / kRefW;
                cmd.rel_y = Camera::to_rel_y(inst.def.uy);
                out.sprites.push_back(std::move(cmd));
            }
            continue;
        }

        if (inst.popup_sec + kTimeEpsilon < kScorePopupSec) {
            const double sx = cam.sprite_to_screen_x(inst.def.score_wx);
            if (sx + 16.0 > 0.0 && sx < kRefW) {
                ImageDrawCmd cmd;
                cmd.image = "sprites/item_scores";
                cmd.frame_index = inst.def.item_type;
                cmd.frame_w = 16;
                cmd.rel_x = sx / kRefW;
                cmd.rel_y = Camera::to_rel_y(inst.def.score_uy);
                out.sprites.push_back(std::move(cmd));
            }

            if (inst.mult_badge >= 0 && inst.popup_sec + kTimeEpsilon < kMultiplierBadgeSec) {
                const double mx = cam.sprite_to_screen_x(inst.def.score_wx + 16.0);
                if (mx + 16.0 > 0.0 && mx < kRefW) {
                    // Colours 0, 1, 2 for 4 steps each, from the first step the clock ran.
                    const int ticks = static_cast<int>(std::floor(badge_colour_sec_ / kSimStepSec + 1e-6));
                    const int pal = ((((ticks - 1) % 12) + 12) % 12) / 4;
                    ImageDrawCmd mcmd;
                    mcmd.image = "sprites/multipliers";
                    mcmd.frame_index = inst.mult_badge * 3 + pal;
                    mcmd.frame_w = 16;
                    mcmd.rel_x = mx / kRefW;
                    mcmd.rel_y = Camera::to_rel_y(inst.def.score_uy);
                    out.sprites.push_back(std::move(mcmd));
                }
            }
        }
    }
}

}  // namespace mappy
