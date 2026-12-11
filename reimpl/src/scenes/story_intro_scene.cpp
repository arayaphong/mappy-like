#include "scenes/story_intro_scene.hpp"

#include "core/constants.hpp"
#include "core/hud.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <utility>

namespace mappy {

namespace {

constexpr double kTotalSec = 259.0 * kSimStepSec;
constexpr double kMusicTriggerSec = 1.0 * kSimStepSec;  // the game starts the tune a step into the story
constexpr double kWalkStartSec = 3.0 * kSimStepSec;

constexpr double kFastSpeedPxPerSec = 1.0 / kSimStepSec;
constexpr double kSlowSpeedPxPerSec = 0.875 / kSimStepSec;

constexpr std::array<int, 16> kWalkCycle = {
    0, 0, 0, 2, 3, 3, 3, 1, 2, 2, 2, 0, 1, 1, 1, 3,
};

}  // namespace

void StoryIntroScene::reset() {
    elapsed_sec_ = 0.0;
    music_triggered_ = false;
    finished_ = false;
    pending_sfx_.clear();
}

double StoryIntroScene::advance(double dt_sec) {
    if (dt_sec <= 0.0 || finished_) {
        return std::max(0.0, dt_sec);
    }

    elapsed_sec_ += dt_sec;
    if (!music_triggered_ && elapsed_sec_ + kTimeEpsilon >= kMusicTriggerSec) {
        pending_sfx_.emplace_back("bgm_story_intro");
        music_triggered_ = true;
    }

    if (elapsed_sec_ + kTimeEpsilon >= kTotalSec) {
        const double rem = std::max(0.0, elapsed_sec_ - kTotalSec);
        finished_ = true;
        return rem;
    }
    return 0.0;
}

void StoryIntroScene::collect_draw_commands(FrameDrawList& out) const {
    out.clear();

    HudState hud;
    hud.high_score = high_score_;
    hud.show_lives = true;
    hud.reserve_lives = 2;
    hud.round_number = 1;
    emit_hud(out, hud);

    const int step = static_cast<int>(std::floor(elapsed_sec_ / kSimStepSec + 1e-6));
    if (step == 0 || step >= 257) {
        return;
    }

    {
        ImageDrawCmd floor_strip;
        floor_strip.image = "house/foundation";
        floor_strip.frame_index = 0;
        floor_strip.frame_w = 224;
        floor_strip.rel_x = -1.0 / kRefW;
        floor_strip.rel_y = 256.0 / kRefH;
        out.bg_images.push_back(std::move(floor_strip));
    }

    put_stage_text(out.bg_texts, 4, 13, colors::kYellow, "NOW ON TO THE STORY");
    put_stage_text(out.bg_texts, 6, 17, colors::kGreen, "PLAYER 1  READY!");

    if (step >= 3) {
        const double walk_sec = elapsed_sec_ - kWalkStartSec;
        const int n = step - 3;
        const int anim_idx = (n < 2) ? 0 : kWalkCycle[static_cast<std::size_t>((n + 5) % 16)];

        auto emit_walker = [&](const char* sheet, double ux) {
            if (std::lround(ux) <= -16) {
                return;
            }
            ImageDrawCmd cmd;
            cmd.image = sheet;
            cmd.frame_index = anim_idx;
            cmd.frame_w = 16;
            cmd.rel_x = ux / kRefW;
            cmd.rel_y = 240.0 / kRefH;
            out.sprites.push_back(std::move(cmd));
        };

        emit_walker("sprites/mappy", 201.0 - walk_sec * kFastSpeedPxPerSec);
        emit_walker("sprites/goro", 167.0 - walk_sec * kFastSpeedPxPerSec);
        emit_walker("sprites/meowky", (111.0 - 0.376) - walk_sec * kSlowSpeedPxPerSec);
        emit_walker("sprites/meowky", (87.0 - 0.376) - walk_sec * kSlowSpeedPxPerSec);
        emit_walker("sprites/meowky", (63.0 - 0.376) - walk_sec * kSlowSpeedPxPerSec);
    }
}

void StoryIntroScene::drain_sfx(std::vector<std::string>& out) {
    for (std::string& s : pending_sfx_) {
        out.push_back(std::move(s));
    }
    pending_sfx_.clear();
}

}  // namespace mappy
