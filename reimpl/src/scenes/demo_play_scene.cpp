#include "scenes/demo_play_scene.hpp"

#include "core/constants.hpp"
#include "core/hud.hpp"
#include "core/input.hpp"
#include "world/mansion_layout.hpp"

#include <algorithm>
#include <cmath>
#include <fstream>
#include <sstream>

namespace mappy {

namespace {

constexpr double kShowHouseSec = 9.0 * kSimStepSec;
constexpr double kFlashStartSec = 10.0 * kSimStepSec;
constexpr double kCatsSpawnSec = 72.0 * kSimStepSec;
constexpr double kMappySpawnSec = 104.0 * kSimStepSec;
constexpr double kMappyPose1Sec = 105.0 * kSimStepSec;
constexpr double kIntroEndSec = 134.0 * kSimStepSec;
// Mappy follows the demo script from a step after the cats start.
constexpr double kScriptDelaySec = 1.0 * kSimStepSec;
constexpr double kMaxDemoSec = 2600.0 * kSimStepSec;
constexpr double kCaughtSeqTotalSec = 267.0 * kSimStepSec;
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
            dur_sec,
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

    // Closed power doors start at gold (color index 3) when Round 1 appears.
    for (Door& door : world_.doors()) {
        if (door.is_power()) {
            door.set_closed_color_idx(3);
        }
    }

    scene_sec_ = 0.0;
    finished_ = false;
    flash_started_ = false;
    show_game_over_ = false;
    cats_spawned_ = false;
    mappy_spawned_ = false;
    mappy_pose1_ = false;
    play_started_ = false;
    script_idx_ = 0;
    script_step_sec_ = 0.0;
    script_delay_sec_ = 0.0;
    script_door_pulsed_ = false;
    caught_seq_started_ = false;
    caught_sec_ = 0.0;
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

void DemoPlayScene::apply_intro_milestones() {
    if (!flash_started_ && scene_sec_ + kTimeEpsilon >= kFlashStartSec) {
        flash_started_ = true;
        show_game_over_ = true;
        for (Door& door : world_.doors()) {
            if (door.is_power()) {
                door.enable_flashing(true, 0);
            }
        }
    }
    if (!cats_spawned_ && scene_sec_ + kTimeEpsilon >= kCatsSpawnSec) {
        cats_spawned_ = true;
        world_.spawn_live_cat(CatActor::Kind::Goro, CatActor::AiRole::Patrol, 385.0, 80.0, -1, +1);
        // The Meowkies stand with no direction: the chaser takes Mappy's side, the others pick one.
        world_.cats()[world_.spawn_live_cat(CatActor::Kind::Meowky, CatActor::AiRole::Chaser, 385.0, 80.0, 0)]
            .set_ai_slot(0);
        world_.cats()[world_.spawn_live_cat(CatActor::Kind::Meowky, CatActor::AiRole::Roamer, 193.0, 176.0, 0)]
            .set_ai_slot(1);
        world_.cats()[world_.spawn_live_cat(CatActor::Kind::Meowky, CatActor::AiRole::Roamer, 246.0, 144.0, 0)]
            .set_ai_slot(2);
    }
    if (!mappy_spawned_ && scene_sec_ + kTimeEpsilon >= kMappySpawnSec) {
        mappy_spawned_ = true;
        world_.mappy().spawn(411.0, 240.0, false, 0);
        world_.mappy().set_pose_override(0);
    }
    if (!mappy_pose1_ && scene_sec_ + kTimeEpsilon >= kMappyPose1Sec) {
        mappy_pose1_ = true;
        world_.mappy().set_pose_override(1);
    }
}

void DemoPlayScene::update_caught_pose() {
    const int d = static_cast<int>(std::floor(caught_sec_ / kSimStepSec + 1e-6));
    if (d <= 100) {
        world_.mappy().set_pose_override(9);
        return;
    }
    show_game_over_ = false;
    world_.set_mappy_only_sprites(true);
    if (d == 101) {
        world_.mappy().set_pose_override(9);
    } else if (d <= 173) {
        const int cnt = d - 101;
        world_.mappy().set_pose_override(12 + ((cnt >> 1) & 7));
    } else if (d == 174) {
        world_.mappy().set_pose_override(16);
    } else if (d <= 205) {
        const int cnt = d - 101;
        world_.mappy().set_pose_override((cnt & 2) ? 10 : 11);
    } else {
        world_.mappy().set_pose_override(11);
    }
}

double DemoPlayScene::advance(double dt_sec) {
    if (finished_ || dt_sec <= 0.0) {
        return std::max(0.0, dt_sec);
    }

    double remaining = dt_sec;
    while (remaining > kTimeEpsilon && !finished_) {
        if (world_.is_mappy_caught()) {
            const double step = std::min(remaining, std::max(0.0, kCaughtSeqTotalSec - caught_sec_));
            if (step <= kTimeEpsilon) {
                finished_ = true;
                break;
            }
            caught_sec_ += step;
            scene_sec_ += step;
            remaining -= step;
            if (caught_sec_ + kTimeEpsilon >= kCaughtSeqTotalSec) {
                finished_ = true;
                break;
            }
            update_caught_pose();
            continue;
        }

        if (!play_started_ && scene_sec_ + kTimeEpsilon >= kIntroEndSec) {
            play_started_ = true;
            world_.set_frozen(false);
            world_.camera().unlock();
            world_.mappy().clear_pose_override();
            world_.mappy().set_walk_anim(0, 1);  // round start: counter cleared, standing pose
            script_delay_sec_ = kScriptDelaySec;
        }
        const bool script_waiting = play_started_ && script_delay_sec_ > kTimeEpsilon;

        double step_dt = std::min(remaining, std::max(0.0, kMaxDemoSec - scene_sec_));
        if (!play_started_) {
            const double intro_boundaries[] = {
                kShowHouseSec,
                kFlashStartSec,
                kCatsSpawnSec,
                kMappySpawnSec,
                kMappyPose1Sec,
                kIntroEndSec,
            };
            for (double b : intro_boundaries) {
                if (scene_sec_ + kTimeEpsilon < b) {
                    step_dt = std::min(step_dt, b - scene_sec_);
                    break;
                }
            }
        } else if (script_waiting) {
            step_dt = std::min(step_dt, script_delay_sec_);
        } else if (script_idx_ < steps_.size()) {
            const double to_script_end = steps_[script_idx_].dur_sec - script_step_sec_;
            if (to_script_end > kTimeEpsilon) {
                step_dt = std::min(step_dt, to_script_end);
            }
        }

        if (step_dt <= kTimeEpsilon) {
            if (scene_sec_ + kTimeEpsilon >= kMaxDemoSec) {
                finished_ = true;
            }
            break;
        }

        const PlayerInput input =
            (play_started_ && !script_waiting) ? current_script_input() : PlayerInput{0, false};
        if (scene_sec_ + kTimeEpsilon >= kShowHouseSec) {
            world_.step(step_dt, input);
        }
        if (world_.is_mappy_caught() && !caught_seq_started_) {
            caught_seq_started_ = true;
            caught_sec_ = 0.0;
            world_.mappy().set_pose_override(9);
        }

        scene_sec_ += step_dt;
        remaining -= step_dt;

        if (script_waiting) {
            script_delay_sec_ = std::max(0.0, script_delay_sec_ - step_dt);
        } else if (play_started_ && !world_.is_mappy_caught() && script_idx_ < steps_.size()) {
            script_step_sec_ += step_dt;
            while (script_idx_ < steps_.size()
                   && script_step_sec_ + kTimeEpsilon >= steps_[script_idx_].dur_sec) {
                script_step_sec_ = std::max(0.0, script_step_sec_ - steps_[script_idx_].dur_sec);
                ++script_idx_;
                script_door_pulsed_ = false;
            }
        }

        apply_intro_milestones();

        if (!world_.is_mappy_caught() && scene_sec_ + kTimeEpsilon >= kMaxDemoSec) {
            finished_ = true;
        }
    }

    return finished_ ? std::max(0.0, remaining) : 0.0;
}

void DemoPlayScene::drain_sfx(std::vector<std::string>& out) {
    world_.drain_sfx(out);
}

void DemoPlayScene::collect_draw_commands(FrameDrawList& out) const {
    out.clear();

    const int k = static_cast<int>(std::floor(scene_sec_ / kSimStepSec + 1e-6));
    if (k == 0) {
        // Step 0: clear playfield while leaving logo + Mappy pose 3 for one step over HUD.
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
        // Steps 1..8: black playfield + persistent HUD (no round rose yet).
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
