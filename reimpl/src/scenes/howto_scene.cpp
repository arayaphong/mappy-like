#include "scenes/howto_scene.hpp"

#include "core/arcade_constants.hpp"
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

int HowtoScene::stage_duration_frames(Stage s) {
    switch (s) {
        case Stage::IntroHold:          return 63;
        case Stage::WalkToLeftShaft:    return 65;
        case Stage::TrampolineTextHold: return 47;
        case Stage::LeftTrampBounce:    return 29;
        case Stage::LandScoreHold:      return 91;
        case Stage::PostTrampGap:       return 31;
        case Stage::DoorIntro:          return 32;
        case Stage::MeowkyApproach:     return 58;
        case Stage::DoorSlamHold:       return 102;
        case Stage::PostDoorWalk:       return 76;
        case Stage::WalkToPowerDoor:    return 38;
        case Stage::MicrowaveDemo:      return 267;
        case Stage::Floor1Collect:      return 271;
        case Stage::RightShaftBounce:   return 70;
        case Stage::Floor2Collect:      return 237;
        case Stage::CopyrightHold:      return 181;
    }
    return 0;
}

void HowtoScene::reset() {
    world_.load(make_howto_layout());
    world_.hud().score_enabled = false;
    world_.items().set_visible(false);
    world_.camera().lock_at(1.0);

    stage_ = Stage::IntroHold;
    stage_frames_ = 0.0;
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
            world_.mappy().set_walk_phase(5.0);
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
            world_.mappy().set_walk_phase(6.0);  // begins with 2 frames of sp=1 then sp=0
            world_.mappy().set_pose_override(1);
            break;

        case Stage::WalkToPowerDoor:
            world_.camera().unlock();
            world_.mappy().clear_pose_override();
            world_.mappy().set_moving_visual(true);
            world_.mappy().nudge_x(1.0);  // align camera scroll handoff at f=2568 (105 -> 106)
            world_.camera().follow(world_.mappy().wx());
            world_.mappy().set_walk_phase(2.0);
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
            world_.mappy().set_walk_phase(0.0);
            break;

        case Stage::RightShaftBounce:
            break;

        case Stage::Floor2Collect:
            world_.mappy().set_pose_override(0);  // touchdown frame sp=0 at f=3214
            world_.mappy().set_walk_phase(6.0);
            break;

        case Stage::CopyrightHold:
            world_.mappy().clear_pose_override();
            break;
    }
}

PlayerInput HowtoScene::current_input() const {
    const int k = static_cast<int>(std::floor(stage_frames_ + 1e-6));
    switch (stage_) {
        case Stage::WalkToLeftShaft:
            return PlayerInput{(k < 13) ? -1 : 0, false};

        case Stage::LeftTrampBounce:
            return PlayerInput{(k >= 9) ? +1 : 0, false};

        case Stage::PostDoorWalk:
            return PlayerInput{(k < 74) ? +1 : 0, false};

        case Stage::WalkToPowerDoor:
            return PlayerInput{(k < 36) ? +1 : 0, false};

        case Stage::Floor1Collect:
            return PlayerInput{+1, false};

        case Stage::RightShaftBounce:
            // Hold neutral past Floor 0, press left at top of right-shaft bounce (f=3192+).
            return PlayerInput{(k >= 48) ? -1 : 0, false};

        case Stage::Floor2Collect:
            return PlayerInput{(k < 206) ? -1 : 0, false};

        default:
            return PlayerInput{0, false};
    }
}

void HowtoScene::advance_single_step(double step_frames) {
    // Handle sub-stage hardware attract timings before stepping MansionWorld.
    if (stage_ == Stage::WalkToLeftShaft) {
        const double next_f = stage_frames_ + step_frames;
        if (next_f + 1e-6 >= 3.0) {
            world_.mappy().clear_pose_override();
        } else if (next_f + 1e-6 >= 2.0) {
            world_.mappy().set_pose_override(1);
        }
    } else if (stage_ == Stage::TrampolineTextHold) {
        if (stage_frames_ + step_frames + 1e-6 >= static_cast<double>(stage_duration_frames(stage_))) {
            world_.set_frozen(false);
        }
    } else if (stage_ == Stage::LandScoreHold) {
        if (stage_frames_ + step_frames + 1e-6 >= 1.0) {
            world_.mappy().clear_pose_override();
        }
    } else if (stage_ == Stage::DoorIntro) {
        if (!power_flash_started_ && stage_frames_ + step_frames + 1e-6 >= 1.0) {
            power_flash_started_ = true;
            world_.doors()[1].enable_flashing(true);
        }
    } else if (stage_ == Stage::PostDoorWalk) {
        const double next_f = stage_frames_ + step_frames;
        if (next_f + 1e-6 >= 75.0) {
            world_.mappy().set_pose_override(0);
        } else if (next_f + 1e-6 >= 2.0) {
            world_.mappy().clear_pose_override();
        }
    } else if (stage_ == Stage::MicrowaveDemo) {
        if (!microwave_stepped_back_ && stage_frames_ + step_frames + 1e-6 >= 1.0) {
            microwave_stepped_back_ = true;
            // Turn Mappy left 1 px back toward the open power door at f=2607:
            world_.mappy().spawn(141.0, 240.0, false, 0);
            world_.mappy().set_pose_override(1);
        }
        // Items appear 246 frames into MicrowaveDemo (master f=2852):
        if (!items_revealed_ && stage_frames_ + step_frames + 1e-6 >= 246.0) {
            items_revealed_ = true;
            world_.items().set_visible(true);
        }
    } else if (stage_ == Stage::Floor1Collect) {
        const double next_f = stage_frames_ + step_frames;
        if (next_f + 1e-6 >= 195.0 && !floor1_pause_applied_) {
            floor1_pause_applied_ = true;
            // One-frame hardware scroll stop hold at wx=336 without breaking walk_frames cadence.
            world_.mappy().nudge_x(-1.0);
        }
    } else if (stage_ == Stage::Floor2Collect) {
        const double next_f = stage_frames_ + step_frames;
        if (next_f + 1e-6 >= 206.0) {
            world_.mappy().clear_pose_override();
        } else if (next_f + 1e-6 >= 2.0) {
            world_.mappy().clear_pose_override();
        } else if (next_f + 1e-6 >= 1.0) {
            world_.mappy().set_pose_override(1);
        }
    }

    const PlayerInput in = current_input();
    world_.step(step_frames * kVBlankSec, in);

    // Keep power door closed-frame flash advancing right after it starts at f=2301.
    if (stage_ == Stage::DoorIntro && power_flash_started_ && stage_frames_ < 1.0) {
        // Subtract the 1 frame before f=2301 so cycle phase starts cleanly at 0 on f=2301.
        world_.doors()[1].enable_flashing(false);
        world_.doors()[1].enable_flashing(true);
    }

    stage_frames_ += step_frames;
}

double HowtoScene::advance(double dt_sec) {
    if (finished_ || dt_sec <= 0.0) {
        return std::max(0.0, dt_sec);
    }

    double rem_frames = dt_sec / kVBlankSec;
    while (rem_frames > 1e-6 && !finished_) {
        const double dur = static_cast<double>(stage_duration_frames(stage_));
        const double need = dur - stage_frames_;

        // Split steps cleanly across key sub-stage event frames (at most 1 frame when near an integer boundary).
        double step = std::min(rem_frames, need);
        const double next_int = std::floor(stage_frames_ + 1e-6) + 1.0;
        if (stage_frames_ + step > next_int + 1e-6) {
            step = next_int - stage_frames_;
        }
        if (step <= 0.0) {
            step = std::min(rem_frames, need);
        }

        advance_single_step(step);
        rem_frames = std::max(0.0, rem_frames - step);

        if (stage_frames_ + 1e-6 >= dur) {
            stage_frames_ = 0.0;
            if (stage_ == Stage::CopyrightHold) {
                finished_ = true;
                break;
            }
            stage_ = static_cast<Stage>(static_cast<int>(stage_) + 1);
            on_enter_stage(stage_);
        }
    }

    return rem_frames * kVBlankSec;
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
    const int k = static_cast<int>(std::floor(stage_frames_ + 1e-6));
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
            if (k >= 11) {
                score_num = "50";
            }
            break;

        case Stage::MicrowaveDemo:
            if (k <= 213) {
                title_text = "MICROWAVE";
                title_col = 14;
            }
            if (k >= 122 && k <= 213) {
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
