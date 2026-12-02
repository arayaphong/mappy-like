#include "scenes/demo_play_scene.hpp"

#include "core/arcade_constants.hpp"
#include "core/hud.hpp"
#include "core/input.hpp"
#include "world/mansion_layout.hpp"

#include <algorithm>
#include <cmath>
#include <fstream>
#include <sstream>

namespace mappy {

namespace {

constexpr double kIntroEndFrame = 135.0;       // last frozen intro raster frame (3767)
constexpr double kMaxDemoFrames = 2200.0;      // safety ceiling past master 5532 (1901 frames)
constexpr double kCaughtSeqTotalFrames = 267.0; // master 5266..5532 (101 caught + 105 spin + 61 hold)
constexpr double kGameOverUx = 97.0;
constexpr double kGameOverUy = 171.0;

}  // namespace

bool DemoPlayScene::load(const std::filesystem::path& inputs_tsv, std::string& error) {
    std::ifstream in(inputs_tsv);
    if (!in) {
        error = "Failed to open demo play script: " + inputs_tsv.string();
        return false;
    }

    steps_.clear();
    std::string line;
    while (std::getline(in, line)) {
        if (line.empty() || line[0] == '#') {
            continue;
        }
        std::istringstream ss(line);
        std::string tag;
        double dur_sec = 0.0;
        int move_x = 0;
        int action_door = 0;
        if (!(ss >> tag >> dur_sec >> move_x >> action_door) || tag != "STEP") {
            error = "Malformed line in " + inputs_tsv.string() + ": " + line;
            return false;
        }
        steps_.push_back(ScriptStep{
            dur_sec / kVBlankSec,
            move_x,
            action_door != 0,
        });
    }
    if (steps_.empty()) {
        error = "No STEP entries loaded from " + inputs_tsv.string();
        return false;
    }
    return true;
}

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
    play_started_ = false;
    script_idx_ = 0;
    script_step_frames_ = 0.0;
    script_door_pulsed_ = false;
    caught_seq_started_ = false;
    caught_frames_ = 0.0;
}

PlayerInput DemoPlayScene::current_script_input() {
    if (script_idx_ >= steps_.size()) {
        return PlayerInput{0, false};
    }
    const ScriptStep& st = steps_[script_idx_];
    bool door_pulse = false;
    if (st.action_door && !script_door_pulsed_) {
        script_door_pulsed_ = true;
        door_pulse = true;
    }
    return PlayerInput{st.move_x, door_pulse};
}

double DemoPlayScene::advance(double dt_sec) {
    if (finished_ || dt_sec <= 0.0) {
        return std::max(0.0, dt_sec);
    }

    double rem_frames = dt_sec / kVBlankSec;
    while (rem_frames > 1e-6 && !finished_) {
        const double need = kMaxDemoFrames - scene_frames_;
        double step = std::min(rem_frames, need);
        const double next_int = std::floor(scene_frames_ + 1e-6) + 1.0;
        if (scene_frames_ + step > next_int + 1e-6) {
            step = next_int - scene_frames_;
        }
        if (play_started_ && !world_.is_mappy_caught() && script_idx_ < steps_.size()) {
            const double script_rem = steps_[script_idx_].dur_frames - script_step_frames_;
            if (script_rem > 1e-6 && script_rem < step) {
                step = script_rem;
            }
        }
        if (step <= 0.0) {
            step = std::min(rem_frames, need);
        }

        // Phase 4: Caught freeze (5266..5366), sprite-cleared death spin (5367..5471), hold (5472..5532).
        if (world_.is_mappy_caught()) {
            if (!caught_seq_started_) {
                caught_seq_started_ = true;
                caught_frames_ = 0.0;
            } else {
                caught_frames_ += step;
            }
            const int d = static_cast<int>(std::floor(caught_frames_ + 1e-6));
            if (d >= static_cast<int>(kCaughtSeqTotalFrames)) {
                scene_frames_ += step;
                rem_frames = std::max(0.0, rem_frames - step);
                finished_ = true;
                break;
            }
            if (d <= 100) {
                world_.mappy().set_pose_override(9);   // $19 caught freeze (5266..5366)
            } else if (d == 101) {
                show_game_over_ = false;
                world_.set_mappy_only_sprites(true);   // $F383 clears non-Mappy sprites at 5367
                world_.mappy().set_pose_override(9);
            } else if (d <= 173) {
                const int cnt = d - 101;               // cnt = 1..72 (5368..5439)
                world_.mappy().set_pose_override(12 + ((cnt >> 1) & 7));
            } else if (d == 174) {
                world_.mappy().set_pose_override(16);  // $A86C hold 1 frame at 5440
            } else if (d <= 205) {
                const int cnt = d - 101;               // cnt = 74..104 (5441..5471)
                world_.mappy().set_pose_override((cnt & 2) ? 10 : 11);
            } else {
                world_.mappy().set_pose_override(11);  // $1B collapse hold (5472..5532)
            }
            scene_frames_ += step;
            rem_frames = std::max(0.0, rem_frames - step);
            continue;
        }

        if (!play_started_ && scene_frames_ + 1e-6 >= kIntroEndFrame) {
            play_started_ = true;
            world_.set_frozen(false);
            world_.camera().unlock();
            world_.mappy().clear_pose_override();
            world_.mappy().set_walk_phase(5.0);
        }

        PlayerInput input{0, false};
        if (play_started_) {
            input = current_script_input();
        }

        if (scene_frames_ + 1e-6 >= 9.0) {
            world_.step(step * kVBlankSec, input);
        }

        if (play_started_ && script_idx_ < steps_.size()) {
            script_step_frames_ += step;
            while (script_idx_ < steps_.size()
                   && script_step_frames_ + 1e-6 >= steps_[script_idx_].dur_frames) {
                script_step_frames_ -= steps_[script_idx_].dur_frames;
                if (script_step_frames_ < 0.0) {
                    script_step_frames_ = 0.0;
                }
                ++script_idx_;
                script_door_pulsed_ = false;
            }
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
            world_.spawn_cat_arcade(CatActor::Kind::Goro, -1, 384, 64, 0x0C);
            world_.spawn_cat_arcade(CatActor::Kind::Meowky, 0, 384, 64, 0x02);
            world_.spawn_cat_arcade(CatActor::Kind::Meowky, 1, 192, 160, 0x08);
            world_.spawn_cat_arcade(CatActor::Kind::Meowky, 2, 245, 128, 0x08);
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
        if (scene_frames_ + 1e-6 >= kMaxDemoFrames) {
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
