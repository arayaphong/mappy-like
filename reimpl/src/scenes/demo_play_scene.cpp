#include "scenes/demo_play_scene.hpp"

#include "core/arcade_constants.hpp"
#include "core/hud.hpp"
#include "core/input.hpp"
#include "world/mansion_layout.hpp"

#include <algorithm>
#include <cmath>

namespace mappy {

namespace {

constexpr double kPhase1EndFrame = 136.0;  // master 3632..3767 (0..135)
constexpr double kGameOverUx = 97.0;
constexpr double kGameOverUy = 171.0;

}  // namespace

void DemoPlayScene::reset() {
    world_.load(make_round1_layout());
    world_.set_frozen(true);
    world_.hud().score_enabled = false;
    world_.hud().round_number = 1;
    world_.camera().lock_at(232.0);
    world_.items().set_visible(true);

    // Closed power doors start at gold (color index 3) on master frame 3641.
    for (Door& door : world_.doors()) {
        if (door.is_power()) {
            door.set_closed_color_idx(3);
        }
    }

    scene_frames_ = 0.0;
    finished_ = false;
    flash_started_ = false;
    show_game_over_ = false;
    cats_spawned_ = false;
    mappy_spawned_ = false;
    mappy_pose1_ = false;
}

double DemoPlayScene::advance(double dt_sec) {
    if (finished_ || dt_sec <= 0.0) {
        return std::max(0.0, dt_sec);
    }

    double rem_frames = dt_sec / kVBlankSec;
    while (rem_frames > 1e-6 && !finished_) {
        const double need = kPhase1EndFrame - scene_frames_;
        double step = std::min(rem_frames, need);
        const double next_int = std::floor(scene_frames_ + 1e-6) + 1.0;
        if (scene_frames_ + step > next_int + 1e-6) {
            step = next_int - scene_frames_;
        }
        if (step <= 0.0) {
            step = std::min(rem_frames, need);
        }

        if (scene_frames_ + 1e-6 >= 9.0) {
            world_.step(step * kVBlankSec, PlayerInput{0, false});
        }

        scene_frames_ += step;
        rem_frames = std::max(0.0, rem_frames - step);

        if (!flash_started_ && scene_frames_ + 1e-6 >= 10.0) {
            flash_started_ = true;
            show_game_over_ = true;
            for (Door& door : world_.doors()) {
                if (door.is_power()) {
                    door.enable_flashing(true, 0);
                }
            }
        }
        if (!cats_spawned_ && scene_frames_ + 1e-6 >= 72.0) {
            cats_spawned_ = true;
            world_.spawn_cat(CatActor::Kind::Goro, 385.0, 80.0, false);
            world_.spawn_cat(CatActor::Kind::Meowky, 385.0, 80.0, false);
            world_.spawn_cat(CatActor::Kind::Meowky, 193.0, 176.0, false);
            world_.spawn_cat(CatActor::Kind::Meowky, 246.0, 144.0, false);
        }
        if (!mappy_spawned_ && scene_frames_ + 1e-6 >= 104.0) {
            mappy_spawned_ = true;
            world_.mappy().spawn(411.0, 240.0, false, 0);
            world_.mappy().set_pose_override(0);
        }
        if (!mappy_pose1_ && scene_frames_ + 1e-6 >= 105.0) {
            mappy_pose1_ = true;
            world_.mappy().set_pose_override(1);
        }
        if (scene_frames_ + 1e-6 >= kPhase1EndFrame) {
            finished_ = true;
        }
    }

    return rem_frames * kVBlankSec;
}

void DemoPlayScene::drain_sfx(std::vector<std::string>& out) {
    world_.drain_sfx(out);
}

void DemoPlayScene::collect_draw_commands(FrameDrawList& out) const {
    out.clear();

    const int k = static_cast<int>(std::floor(scene_frames_ + 1e-6));
    if (k == 0) {
        // Master f=3632: cleared tilemap leaves logo + Mappy pose 3 for 1 VBlank over HUD.
        ImageDrawCmd logo;
        logo.image = "ui/mappy_logo";
        logo.rel_x = 25.0 / kRefW;
        logo.rel_y = 80.0 / kRefH;
        out.sprites.push_back(std::move(logo));

        ImageDrawCmd mappy;
        mappy.image = "sprites/mappy";
        mappy.frame_index = 3;
        mappy.frame_w = 16;
        mappy.rel_x = 104.0 / kRefW;
        mappy.rel_y = 208.0 / kRefH;
        out.sprites.push_back(std::move(mappy));

        emit_hud(out, HudState{});
        return;
    }

    if (k < 9) {
        // Master f=3633..3640: black playfield + persistent HUD (no round rose yet).
        emit_hud(out, HudState{});
        return;
    }

    world_.emit_draw(out, true);
    if (show_game_over_) {
        ImageDrawCmd go;
        go.image = "ui/game_over";
        go.rel_x = kGameOverUx / kRefW;
        go.rel_y = kGameOverUy / kRefH;
        out.sprites.push_back(std::move(go));
    }
}

}  // namespace mappy
