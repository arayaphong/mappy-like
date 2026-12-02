#ifndef MAPPY_REIMPL_WORLD_MANSION_WORLD_HPP
#define MAPPY_REIMPL_WORLD_MANSION_WORLD_HPP

#include "core/draw_commands.hpp"
#include "core/hud.hpp"
#include "core/input.hpp"
#include "world/camera.hpp"
#include "world/cat_actor.hpp"
#include "world/door.hpp"
#include "world/item_system.hpp"
#include "world/mansion_layout.hpp"
#include "world/mappy_actor.hpp"
#include "world/microwave.hpp"
#include "world/trampoline.hpp"

#include <string>
#include <vector>

namespace mappy {

// Shared mansion simulation uniting layout, follow-camera, Mappy, cats, doors,
// trampolines, microwave wave, collectible items, HUD state, and Z-order drawing.
class MansionWorld {
public:
    void load(const MansionLayout& layout);
    void set_frozen(bool frozen) { frozen_ = frozen; }
    bool is_frozen() const { return frozen_; }

    void step(double dt_sec, const PlayerInput& input);

    // Emit the house background, doors, trampolines, actors/items/wave sprites, and roof fg.
    // Note: scenes using custom overlays (logo, tutorial texts, HUD) can draw around or let
    // MansionWorld emit HUD via `emit_hud_layer`.
    void emit_draw(FrameDrawList& out, bool include_hud = true) const;
    void drain_sfx(std::vector<std::string>& out);

    // World object accessors for scene directors / spawn setup:
    Camera& camera() { return camera_; }
    const Camera& camera() const { return camera_; }
    MappyActor& mappy() { return mappy_; }
    const MappyActor& mappy() const { return mappy_; }
    std::vector<CatActor>& cats() { return cats_; }
    std::vector<Door>& doors() { return doors_; }
    ItemSystem& items() { return items_; }
    HudState& hud() { return hud_; }

    // Spawn a cat enemy (walking or stationary idle) and return its index in `cats()`.
    std::size_t spawn_cat(CatActor::Kind kind, double wx, double uy, bool facing_right);
    std::size_t spawn_cat_idle(CatActor::Kind kind, double wx, double uy, bool facing_right);

    // Trigger opening a specific closed door (both from PlayerInput::action_door or director).
    void open_door(std::size_t door_index);

private:
    MansionLayout layout_;
    Camera camera_;
    MappyActor mappy_;
    std::vector<CatActor> cats_;
    std::vector<Door> doors_;
    std::vector<Trampoline> trampolines_;
    MicrowaveBeam microwave_;
    ItemSystem items_;
    HudState hud_;
    bool frozen_ = false;
    std::vector<std::string> pending_sfx_;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_MANSION_WORLD_HPP
