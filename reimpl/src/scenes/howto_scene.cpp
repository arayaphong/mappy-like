#include "scenes/howto_scene.hpp"

#include "core/constants.hpp"
#include "core/hud.hpp"
#include "world/mansion_layout.hpp"

#include <algorithm>
#include <cmath>

namespace mappy {

namespace {

constexpr double kLogoUx = 25.0;
constexpr double kLogoUy = 80.0;

void emit_tutorial_text(FrameDrawList& out,
                        const Camera& cam,
                        const char* title_text,
                        int title_col,
                        const char* score_num,
                        const char* green_subtext,
                        int green_col,
                        bool show_copyright) {
    const double sx_rel = cam.scroll_rel_x();
    if (title_text) {
        out.bg_texts.push_back(TextDrawCmd{
            title_text,
            static_cast<double>(title_col) / kGridCols - sx_rel,
            19.0 / kGridRows,
            colors::kIceWhite,
        });
    }
    if (score_num) {
        out.bg_texts.push_back(TextDrawCmd{
            score_num, 10.0 / kGridCols - sx_rel, 21.0 / kGridRows, colors::kYellow});
        out.bg_texts.push_back(TextDrawCmd{
            "PTS.", 13.0 / kGridCols - sx_rel, 21.0 / kGridRows, colors::kGreen});
    }
    if (green_subtext) {
        out.bg_texts.push_back(TextDrawCmd{
            green_subtext,
            static_cast<double>(green_col) / kGridCols - sx_rel,
            21.0 / kGridRows,
            colors::kGreen,
        });
    }
    if (show_copyright) {
        out.bg_texts.push_back(TextDrawCmd{
            "\xC2\xA9 1983 NAMCO", 20.0 / kGridCols - sx_rel, 18.0 / kGridRows, colors::kIceWhite});
        out.bg_texts.push_back(TextDrawCmd{
            "ALL RIGHTS RESERVED", 17.0 / kGridCols - sx_rel, 20.0 / kGridRows, colors::kIceWhite});
        ImageDrawCmd namco;
        namco.image = "ui/namco_logo";
        namco.rel_x = 23.0 / kGridCols - sx_rel;
        namco.rel_y = 22.0 / kGridRows;
        out.bg_images.push_back(std::move(namco));
    }
}

}  // namespace

double HowtoScene::stage_duration_sec(Stage s) {
    switch (s) {
        case Stage::IntroHold:          return 63.0 * kSimStepSec;
        case Stage::WalkToLeftShaft:    return 65.0 * kSimStepSec;
        case Stage::TrampolineTextHold: return 47.0 * kSimStepSec;
        case Stage::LeftTrampBounce:    return 29.0 * kSimStepSec;
        case Stage::LandScoreHold:      return 91.0 * kSimStepSec;
        case Stage::PostTrampGap:       return 31.0 * kSimStepSec;
        case Stage::DoorIntro:          return 32.0 * kSimStepSec;
        case Stage::MeowkyApproach:     return 58.0 * kSimStepSec;
        case Stage::DoorSlamHold:       return 102.0 * kSimStepSec;
        case Stage::PostDoorWalk:       return 76.0 * kSimStepSec;
        case Stage::WalkToPowerDoor:    return 38.0 * kSimStepSec;
        case Stage::MicrowaveDemo:      return 267.0 * kSimStepSec;
        case Stage::Floor1Collect:      return 271.0 * kSimStepSec;
        case Stage::RightShaftBounce:   return 70.0 * kSimStepSec;
        case Stage::Floor2Collect:      return 237.0 * kSimStepSec;
        case Stage::CopyrightHold:      return 181.0 * kSimStepSec;
    }
    return 0.0;
}

void HowtoScene::reset() {
    world_.load(make_howto_layout());
    world_.hud().score_enabled = false;
    world_.items().set_visible(false);
    world_.camera().lock_at(1.0);

    stage_ = Stage::IntroHold;
    stage_sec_ = 0.0;
    finished_ = false;
    power_flash_started_ = false;
    microwave_stepped_back_ = false;
    floor1_pause_applied_ = false;
    items_revealed_ = false;
    meowky_idx_ = 0;
}

void HowtoScene::on_enter_stage(Stage s) {
    switch (s) {
        case Stage::IntroHold:
            break;

        case Stage::WalkToLeftShaft:
            world_.mappy().spawn(41.0, 176.0, false, 2);
            world_.mappy().set_moving_visual(true);
            world_.mappy().set_walk_phase_sec(5.0 * kSimStepSec);
            world_.mappy().set_pose_override(0);
            break;

        case Stage::TrampolineTextHold:
            world_.set_frozen(true);
            break;

        case Stage::LeftTrampBounce:
            world_.set_frozen(false);
            break;

        case Stage::LandScoreHold:
            world_.mappy().set_pose_override(0);
            break;

        case Stage::PostTrampGap:
            world_.mappy().clear_pose_override();
            break;

        case Stage::DoorIntro:
            break;

        case Stage::MeowkyApproach:
            meowky_idx_ = world_.spawn_cat(CatActor::Kind::Meowky, 144.0, 240.0, false);
            break;

        case Stage::DoorSlamHold:
            world_.open_door(0);
            break;

        case Stage::PostDoorWalk:
            world_.mappy().set_walk_phase_sec(6.0 * kSimStepSec);  // begins with 2 steps of sp=1 then sp=0
            world_.mappy().set_pose_override(1);
            break;

        case Stage::WalkToPowerDoor:
            world_.camera().unlock();
            world_.mappy().clear_pose_override();
            world_.mappy().set_moving_visual(true);
            world_.mappy().nudge_x(1.0);
            world_.camera().follow(world_.mappy().wx());
            world_.mappy().set_walk_phase_sec(2.0 * kSimStepSec);
            if (meowky_idx_ < world_.cats().size()) {
                world_.cats()[meowky_idx_].nudge_x(1.0);
            }
            break;

        case Stage::MicrowaveDemo:
            world_.mappy().set_pose_override(1);
            world_.open_door(1);
            break;

        case Stage::Floor1Collect:
            world_.mappy().spawn(142.0, 240.0, true, 0);
            world_.mappy().set_moving_visual(true);
            world_.camera().follow(142.0);
            world_.mappy().set_walk_phase_sec(0.0);
            break;

        case Stage::RightShaftBounce:
            break;

        case Stage::Floor2Collect:
            world_.mappy().set_pose_override(0);
            world_.mappy().set_walk_phase_sec(6.0 * kSimStepSec);
            break;

        case Stage::CopyrightHold:
            world_.mappy().clear_pose_override();
            break;
    }
}

PlayerInput HowtoScene::current_input() const {
    switch (stage_) {
        case Stage::WalkToLeftShaft:
            return PlayerInput{(stage_sec_ + kTimeEpsilon < 13.0 * kSimStepSec) ? -1 : 0, false};

        case Stage::LeftTrampBounce:
            return PlayerInput{(stage_sec_ + kTimeEpsilon >= 5.0 * kSimStepSec) ? +1 : 0, false};

        case Stage::PostDoorWalk:
            return PlayerInput{(stage_sec_ + kTimeEpsilon < 74.0 * kSimStepSec) ? +1 : 0, false};

        case Stage::WalkToPowerDoor:
            return PlayerInput{(stage_sec_ + kTimeEpsilon < 36.0 * kSimStepSec) ? +1 : 0, false};

        case Stage::Floor1Collect:
            return PlayerInput{+1, false};

        case Stage::RightShaftBounce:
            // Hold neutral past Floor 0, press left at top of right-shaft bounce.
            return PlayerInput{(stage_sec_ + kTimeEpsilon >= 48.0 * kSimStepSec) ? -1 : 0, false};

        case Stage::Floor2Collect:
            return PlayerInput{(stage_sec_ + kTimeEpsilon < 206.0 * kSimStepSec) ? -1 : 0, false};

        default:
            return PlayerInput{0, false};
    }
}

void HowtoScene::advance_step(double step_sec) {
    // Handle sub-stage tutorial timings before stepping MansionWorld.
    const double next_sec = stage_sec_ + step_sec;
    if (stage_ == Stage::WalkToLeftShaft) {
        if (next_sec + kTimeEpsilon >= 3.0 * kSimStepSec) {
            world_.mappy().clear_pose_override();
        } else if (next_sec + kTimeEpsilon >= 2.0 * kSimStepSec) {
            world_.mappy().set_pose_override(1);
        }
    } else if (stage_ == Stage::TrampolineTextHold) {
        if (next_sec + kTimeEpsilon >= stage_duration_sec(stage_)) {
            world_.set_frozen(false);
        }
    } else if (stage_ == Stage::LandScoreHold) {
        if (next_sec + kTimeEpsilon >= 1.0 * kSimStepSec) {
            world_.mappy().clear_pose_override();
        }
    } else if (stage_ == Stage::DoorIntro) {
        if (!power_flash_started_ && next_sec + kTimeEpsilon >= 1.0 * kSimStepSec) {
            power_flash_started_ = true;
            world_.doors()[1].enable_flashing(true);
        }
    } else if (stage_ == Stage::PostDoorWalk) {
        if (next_sec + kTimeEpsilon >= 75.0 * kSimStepSec) {
            world_.mappy().set_pose_override(0);
        } else if (next_sec + kTimeEpsilon >= 2.0 * kSimStepSec) {
            world_.mappy().clear_pose_override();
        }
    } else if (stage_ == Stage::MicrowaveDemo) {
        if (!microwave_stepped_back_ && next_sec + kTimeEpsilon >= 1.0 * kSimStepSec) {
            microwave_stepped_back_ = true;
            // Turn Mappy left 1 px back toward the open power door.
            world_.mappy().spawn(141.0, 240.0, false, 0);
            world_.mappy().set_pose_override(1);
        }
        // Reveal collectible items mid-stage after microwave wave passes.
        if (!items_revealed_ && next_sec + kTimeEpsilon >= 246.0 * kSimStepSec) {
            items_revealed_ = true;
            world_.items().set_visible(true);
        }
    } else if (stage_ == Stage::Floor1Collect) {
        if (next_sec + kTimeEpsilon >= 195.0 * kSimStepSec && !floor1_pause_applied_) {
            floor1_pause_applied_ = true;
            // Brief stop hold at wx=336 without breaking walk animation cadence.
            world_.mappy().nudge_x(-1.0);
        }
    } else if (stage_ == Stage::Floor2Collect) {
        if (next_sec + kTimeEpsilon >= 206.0 * kSimStepSec) {
            world_.mappy().clear_pose_override();
        } else if (next_sec + kTimeEpsilon >= 2.0 * kSimStepSec) {
            world_.mappy().clear_pose_override();
        } else if (next_sec + kTimeEpsilon >= 1.0 * kSimStepSec) {
            world_.mappy().set_pose_override(1);
        }
    }

    const PlayerInput in = current_input();
    world_.step(step_sec, in);

    // Keep power door closed-color flash aligned with start of DoorIntro phase.
    if (stage_ == Stage::DoorIntro && power_flash_started_ && stage_sec_ + kTimeEpsilon < 1.0 * kSimStepSec) {
        world_.doors()[1].enable_flashing(false);
        world_.doors()[1].enable_flashing(true);
    }

    stage_sec_ += step_sec;
}

double HowtoScene::advance(double dt_sec) {
    if (finished_ || dt_sec <= 0.0) {
        return std::max(0.0, dt_sec);
    }

    constexpr double kMilestones[] = {
        1.0 * kSimStepSec,
        2.0 * kSimStepSec,
        3.0 * kSimStepSec,
        5.0 * kSimStepSec,
        13.0 * kSimStepSec,
        36.0 * kSimStepSec,
        48.0 * kSimStepSec,
        74.0 * kSimStepSec,
        75.0 * kSimStepSec,
        195.0 * kSimStepSec,
        206.0 * kSimStepSec,
        246.0 * kSimStepSec,
    };

    double remaining = dt_sec;
    while (remaining > kTimeEpsilon && !finished_) {
        const double dur_sec = stage_duration_sec(stage_);
        const double need_sec = std::max(0.0, dur_sec - stage_sec_);
        double step_sec = std::min({remaining, need_sec, kSimStepSec});
        for (double b : kMilestones) {
            if (b > stage_sec_ + kTimeEpsilon) {
                step_sec = std::min(step_sec, b - stage_sec_);
                break;
            }
        }
        if (step_sec <= kTimeEpsilon) {
            break;
        }

        advance_step(step_sec);
        remaining = std::max(0.0, remaining - step_sec);

        if (stage_sec_ + kTimeEpsilon >= dur_sec) {
            stage_sec_ = 0.0;
            if (stage_ == Stage::CopyrightHold) {
                finished_ = true;
                break;
            }
            stage_ = static_cast<Stage>(static_cast<int>(stage_) + 1);
            on_enter_stage(stage_);
        }
    }

    return finished_ ? remaining : 0.0;
}

void HowtoScene::drain_sfx(std::vector<std::string>& out) {
    world_.drain_sfx(out);
}

void HowtoScene::collect_draw_commands(FrameDrawList& out) const {
    out.clear();

    // Persistent MAPPY logo above the house playfield:
    {
        ImageDrawCmd logo;
        logo.image = "ui/mappy_logo";
        logo.rel_x = kLogoUx / kRefW;
        logo.rel_y = kLogoUy / kRefH;
        out.sprites.push_back(std::move(logo));
    }

    // Core world rendering (house bg, doors, trampolines, items, actors, wave, roof fg, HUD):
    world_.emit_draw(out, true);

    // Tutorial & copyright overlays inside the scrolled playfield:
    const char* title_text = nullptr;
    int title_col = 5;
    const char* score_num = nullptr;
    const char* green_sub = nullptr;
    int green_col = 12;
    bool show_copyright = false;

    switch (stage_) {
        case Stage::TrampolineTextHold:
        case Stage::LeftTrampBounce:
            title_text = "JUMP ON TRAMPOLINE";
            break;

        case Stage::LandScoreHold:
            title_text = "JUMP ON TRAMPOLINE";
            score_num = "10";
            break;

        case Stage::DoorIntro:
        case Stage::MeowkyApproach:
            title_text = "WHEN HIT BY DOOR";
            break;

        case Stage::DoorSlamHold:
            title_text = "WHEN HIT BY DOOR";
            if (stage_sec_ + kTimeEpsilon >= 11.0 * kSimStepSec) {
                score_num = "50";
            }
            break;

        case Stage::MicrowaveDemo:
            if (stage_sec_ + kTimeEpsilon < 214.0 * kSimStepSec) {
                title_text = "MICROWAVE";
                title_col = 14;
            }
            if (stage_sec_ + kTimeEpsilon >= 122.0 * kSimStepSec
                && stage_sec_ + kTimeEpsilon < 214.0 * kSimStepSec) {
                green_sub = "MYSTERY SCORE";
            }
            break;

        case Stage::CopyrightHold:
            show_copyright = true;
            break;

        default:
            break;
    }

    emit_tutorial_text(out, world_.camera(), title_text, title_col, score_num,
                       green_sub, green_col, show_copyright);
}

}  // namespace mappy
