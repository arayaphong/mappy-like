#include "world/mansion_world.hpp"

#include "core/arcade_constants.hpp"

#include <cmath>

namespace mappy {

void MansionWorld::load(const MansionLayout& layout) {
    layout_ = layout;
    camera_.reset(layout_.max_scroll_px);
    camera_.set_arcade_hysteresis(layout_.arcade_physics);
    mappy_.reset();
    cats_.clear();
    doors_.clear();
    trampolines_.clear();
    microwave_.reset();
    hud_ = HudState{};
    frozen_ = false;
    pending_sfx_.clear();

    for (const DoorDef& d : layout_.doors) {
        doors_.emplace_back(d.wx, d.uy, d.is_power, d.opens_right);
    }
    for (const TrampolineShaftDef& s : layout_.shafts) {
        trampolines_.emplace_back(s.tramp_wx, s.tramp_uy, s.tramp_w);
    }
    items_.load(layout_.items);
}

std::size_t MansionWorld::spawn_cat(CatActor::Kind kind,
                                    double wx,
                                    double uy,
                                    bool facing_right) {
    CatActor cat;
    cat.spawn(kind, wx, uy, facing_right);
    cats_.push_back(cat);
    return cats_.size() - 1;
}

std::size_t MansionWorld::spawn_cat_idle(CatActor::Kind kind,
                                         double wx,
                                         double uy,
                                         bool facing_right) {
    CatActor cat;
    cat.spawn_idle(kind, wx, uy, facing_right);
    cats_.push_back(cat);
    return cats_.size() - 1;
}

void MansionWorld::open_door(std::size_t door_index) {
    if (door_index >= doors_.size()) {
        return;
    }
    Door& door = doors_[door_index];
    if (!door.open()) {
        return;
    }
    // Normal door slams immediately onto any nearby cat in the swing direction.
    if (!door.is_power()) {
        const int swing_dir = door.opens_right() ? 1 : -1;
        for (CatActor& cat : cats_) {
            if (!cat.is_active() || cat.is_swept()) {
                continue;
            }
            const bool same_floor = std::abs(cat.uy() - (door.uy() + 8.0)) < 6.0;
            const bool in_swing = (swing_dir > 0)
                                ? (cat.wx() >= door.wx() - 4.0 && cat.wx() <= door.wx() + 24.0)
                                : (cat.wx() <= door.wx() + 28.0 && cat.wx() >= door.wx() - 16.0);
            if (same_floor && in_swing) {
                cat.hit_by_door(swing_dir);
            }
        }
    }
}

void MansionWorld::step(double dt_sec, const PlayerInput& input) {
    if (dt_sec <= 0.0) {
        return;
    }
    const double dt_frames = dt_sec / kVBlankSec;

    // Power door flashing cycles independently of physics pause once enabled.
    for (Door& door : doors_) {
        door.update_flash(dt_frames);
    }

    if (frozen_) {
        return;
    }

    // Advance actors, microwave, and doors (microwave updates before door triggers fire it;
    // cats update before microwave collision checks so newly swept cats start at age 0).
    const double prev_mappy_wx = mappy_.wx();
    mappy_.update(dt_frames, input, layout_, doors_, trampolines_, pending_sfx_);
    microwave_.update(dt_frames, camera_.scroll_px());

    for (Door& door : doors_) {
        const Door::UpdateEvents ev = door.update(dt_frames);
        if (ev.fire_microwave) {
            const int wave_dir = door.opens_right() ? 1 : -1;
            const double wave_wx = door.opens_right() ? (door.wx() + 1.0) : door.wx();
            microwave_.fire(wave_wx, door.uy() - 8.0, wave_dir);
        }
        if (ev.microwave_sfx) {
            pending_sfx_.emplace_back("sfx_microwave");
        }
    }

    // Handle player door-open action after updating already-swinging doors so the trigger
    // frame renders closed impact (progress 0) cleanly before swinging next frame.
    if (input.action_door && mappy_.is_visible() && mappy_.is_on_floor()) {
        if (layout_.arcade_physics) {
            // Directional screen-bounded nearest closed door in front ($EF03-$EFBA).
            const int ram_x = static_cast<int>(std::lround(mappy_.wx())) + 1;
            const double scr = camera_.scroll_px();
            std::size_t best_idx = doors_.size();
            double best_hinge = 0.0;
            for (std::size_t i = 0; i < doors_.size(); ++i) {
                if (!doors_[i].is_closed() || std::abs(doors_[i].floor_uy() - mappy_.uy()) >= 6.0) {
                    continue;
                }
                const double h_wx = doors_[i].hinge_wx();
                if (!mappy_.facing_right()) {
                    const double bound_hi = static_cast<double>((ram_x - 5) & ~7);
                    const double bound_lo = scr - 7.0;
                    if (h_wx <= bound_hi + 0.5 && h_wx >= bound_lo - 0.5) {
                        if (best_idx == doors_.size() || h_wx > best_hinge) {
                            best_idx = i;
                            best_hinge = h_wx;
                        }
                    }
                } else {
                    const double bound_lo = static_cast<double>((ram_x + 11) & ~7);
                    const double bound_hi = scr + 223.0;
                    if (h_wx >= bound_lo - 0.5 && h_wx <= bound_hi + 0.5) {
                        if (best_idx == doors_.size() || h_wx < best_hinge) {
                            best_idx = i;
                            best_hinge = h_wx;
                        }
                    }
                }
            }
            if (best_idx < doors_.size()) {
                open_door(best_idx);
            }
        } else {
            for (std::size_t i = 0; i < doors_.size(); ++i) {
                if (doors_[i].is_closed() && doors_[i].is_near_actor(mappy_.wx(), mappy_.uy())) {
                    open_door(i);
                    break;
                }
            }
        }
    }

    for (CatActor& cat : cats_) {
        cat.update(dt_frames);
        if (cat.is_active() && !cat.is_swept() && microwave_.hits_cat(cat.wx(), cat.uy())) {
            cat.sweep_by_microwave(microwave_.dir());
        }
    }

    items_.step(dt_frames, mappy_.wx(), mappy_.uy(), mappy_.is_on_floor(), hud_, pending_sfx_);

    if (mappy_.is_visible()) {
        camera_.follow_step(prev_mappy_wx, mappy_.wx());
    }
}

void MansionWorld::emit_draw(FrameDrawList& out, bool include_hud) const {
    const double scroll_rel_x = camera_.scroll_rel_x();

    auto emit_piece = [&](const std::string& image,
                          int frame_idx,
                          int frame_w,
                          double wx,
                          double uy,
                          double draw_w) {
        const double sx = camera_.world_to_screen_x(wx);
        if (sx + draw_w <= 0.0 || sx >= kRefW) {
            return;
        }
        ImageDrawCmd cmd;
        cmd.image = image;
        cmd.frame_index = frame_idx;
        cmd.frame_w = frame_w;
        cmd.rel_x = sx / kRefW;
        cmd.rel_y = Camera::to_rel_y(uy);
        cmd.rel_w = draw_w / kRefW;
        out.bg_images.push_back(std::move(cmd));
    };

    // 1. Reusable outer walls, horizontal beams, brick foundations & foreground roof.
    if (!layout_.walls_image.empty()) {
        emit_piece(layout_.walls_image, 0, 8, layout_.left_wall_wx, layout_.walls_uy, 8.0);
        emit_piece(layout_.walls_image, 1, 8, layout_.right_wall_wx, layout_.walls_uy, 8.0);
    }
    if (!layout_.beam_image.empty()) {
        for (const BeamSpan& beam : layout_.beams) {
            const double body_x0 = beam.x_left + (beam.has_left_cap ? 8.0 : 0.0);
            const double body_x1 = beam.x_right - (beam.has_right_cap ? 8.0 : 0.0);
            if (body_x1 > body_x0) {
                emit_piece(layout_.beam_image, 1, 8, body_x0, beam.uy, body_x1 - body_x0);
            }
            if (beam.has_left_cap) {
                emit_piece(layout_.beam_image, 0, 8, beam.x_left, beam.uy, 8.0);
            }
            if (beam.has_right_cap) {
                emit_piece(layout_.beam_image, 3, 8, beam.x_right - 8.0, beam.uy, 8.0);
            }
            for (double nx : beam.notches) {
                emit_piece(layout_.beam_image, 2, 8, nx, beam.uy, 8.0);
            }
            for (double px : beam.power_notches) {
                emit_piece(layout_.beam_image, 4, 8, px, beam.uy, 8.0);
            }
        }
    }
    if (!layout_.foundation_image.empty() && !layout_.foundation_caps_image.empty()) {
        for (const FoundationSpan& fnd : layout_.foundations) {
            const double body_x0 = fnd.x_left + (fnd.has_left_cap ? 8.0 : 0.0);
            const double body_x1 = fnd.x_right - (fnd.has_right_cap ? 8.0 : 0.0);
            const double body_w = body_x1 - body_x0;
            if (fnd.has_left_cap) {
                emit_piece(layout_.foundation_caps_image, 0, 8, fnd.x_left, fnd.uy, 8.0);
            }
            if (body_w > 0.0) {
                const int crop_w = static_cast<int>(body_w);
                emit_piece(layout_.foundation_image, 0, crop_w, body_x0, fnd.uy, body_w);
            }
            if (fnd.has_right_cap) {
                emit_piece(layout_.foundation_caps_image, 1, 8, fnd.x_right - 8.0, fnd.uy, 8.0);
            }
        }
    }
    if (!layout_.roof_image.empty()) {
        ImageDrawCmd roof;
        roof.image = layout_.roof_image;
        roof.rel_x = -scroll_rel_x;
        roof.rel_y = Camera::to_rel_y(layout_.roof_uy);
        out.fg_images.push_back(std::move(roof));
    }

    // 2. Doors & procedural trampolines in background layer.
    for (const Door& door : doors_) {
        door.emit_draw(out, camera_);
    }
    for (const Trampoline& tramp : trampolines_) {
        tramp.emit_draw(out, camera_);
    }

    // 3. Playfield sprites: items/popups -> Mappy -> Cats -> Microwave beam.
    items_.emit_draw(out, camera_);
    mappy_.emit_draw(out, camera_, layout_.arcade_physics);
    for (const CatActor& cat : cats_) {
        cat.emit_draw(out, camera_);
    }
    microwave_.emit_draw(out, camera_);

    // 4. Persistent arcade HUD.
    if (include_hud) {
        emit_hud(out, hud_);
    }
}

void MansionWorld::drain_sfx(std::vector<std::string>& out) {
    for (std::string& name : pending_sfx_) {
        out.push_back(std::move(name));
    }
    pending_sfx_.clear();
}

}  // namespace mappy
