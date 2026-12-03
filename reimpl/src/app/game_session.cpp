#include "app/game_session.hpp"

#include "app/attract_sequence.hpp"

#include <algorithm>
#include <string>

namespace mappy {

bool GameSession::init(const std::filesystem::path& assets_dir, std::string& error) {
    if (!build_attract_sequence(assets_dir, attract_, error)) {
        return false;
    }
    reset();
    return true;
}

void GameSession::reset() {
    mode_ = Mode::Attract;
    credits_ = 0;
    attract_.reset();
    credit_scene_.reset();
    story_intro_scene_.reset();
}

bool GameSession::seek_scene(const std::string& scene_name) {
    if (scene_name == "credit") {
        mode_ = Mode::Credit;
        credits_ = std::max(1, credits_);
        credit_scene_.set_high_score(high_score_);
        credit_scene_.set_credits(credits_);
        credit_scene_.reset();
        return true;
    }
    if (scene_name == "story-intro") {
        mode_ = Mode::StoryIntro;
        story_intro_scene_.set_high_score(high_score_);
        story_intro_scene_.reset();
        return true;
    }
    mode_ = Mode::Attract;
    credits_ = 0;
    return attract_.seek_scene(scene_name);
}

void GameSession::skip_to_next_scene() {
    switch (mode_) {
        case Mode::Attract:
            attract_.skip_to_next_scene();
            break;

        case Mode::Credit:
            mode_ = Mode::StoryIntro;
            story_intro_scene_.set_high_score(high_score_);
            story_intro_scene_.reset();
            break;

        case Mode::StoryIntro:
            mode_ = Mode::Attract;
            attract_.seek_scene("title");
            break;
    }
}

bool GameSession::can_interrupt_attract() const {
    const std::string cur = attract_.current_scene_name();
    return cur != "boot-sprite-test" && cur != "boot-self-test";
}

void GameSession::step(double dt_sec, const ControlStepEvents& ev) {
    switch (mode_) {
        case Mode::Attract:
            if (ev.coins_inserted > 0 && can_interrupt_attract()) {
                const int prev = credits_;
                credits_ = std::clamp(credits_ + ev.coins_inserted, 0, 99);
                credit_scene_.set_high_score(high_score_);
                credit_scene_.enter_from_coin(prev, credits_);
                mode_ = Mode::Credit;
                return;
            }
            attract_.advance(dt_sec);
            break;

        case Mode::Credit: {
            if (ev.coins_inserted > 0) {
                credit_scene_.add_coins(ev.coins_inserted);
                credits_ = credit_scene_.credits();
            }
            if (ev.start1_pressed && credit_scene_.try_begin_start_1p(credits_)) {
                return;
            }
            const double rem = credit_scene_.advance(dt_sec);
            if (credit_scene_.is_finished()) {
                story_intro_scene_.set_high_score(high_score_);
                story_intro_scene_.reset();
                mode_ = Mode::StoryIntro;
                if (rem > 1e-12) {
                    story_intro_scene_.advance(rem);
                }
            }
            break;
        }

        case Mode::StoryIntro: {
            const double rem = story_intro_scene_.advance(dt_sec);
            if (story_intro_scene_.is_finished()) {
                mode_ = Mode::Attract;
                attract_.seek_scene("demo-play");
                if (rem > 1e-12) {
                    attract_.advance(rem);
                }
            }
            break;
        }
    }
}

void GameSession::collect_draw_commands(FrameDrawList& out) const {
    switch (mode_) {
        case Mode::Attract:
            attract_.collect_draw_commands(out);
            break;

        case Mode::Credit:
            credit_scene_.collect_draw_commands(out);
            break;

        case Mode::StoryIntro:
            story_intro_scene_.collect_draw_commands(out);
            break;
    }
}

void GameSession::drain_sfx(std::vector<std::string>& out) {
    attract_.drain_sfx(out);
    credit_scene_.drain_sfx(out);
    story_intro_scene_.drain_sfx(out);
}

bool GameSession::is_attract_cycle_finished() const {
    return mode_ == Mode::Attract && attract_.is_finished();
}

}  // namespace mappy
