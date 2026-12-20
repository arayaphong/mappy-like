#include "app/game_session.hpp"

#include "app/attract_sequence.hpp"
#include "scenes/starring_scene.hpp"
#include "scenes/title_scene.hpp"
#include "world/cat_side_script.hpp"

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

void GameSession::set_start_round(int round_number) {
    start_round_ = std::clamp(round_number, 1, 99);
    play_scene_.set_start_round(start_round_);
}

void GameSession::push_top5() {
    if (auto* top5 = dynamic_cast<Top5Scene*>(attract_.find_scene("top5"))) {
        top5->set_entries(top5_);
        top5->set_high_score(high_score_);
    }
}

void GameSession::push_attract_score() {
    if (auto* title = dynamic_cast<TitleScene*>(attract_.find_scene("title"))) {
        title->set_last_score(last_game_score_);
    }
    if (auto* starring = dynamic_cast<StarringScene*>(attract_.find_scene("starring"))) {
        starring->set_last_score(last_game_score_);
    }
}

void GameSession::test_set_top5_row(int row, int score, int round) {
    if (row < 0 || row >= 5) {
        return;
    }
    top5_[static_cast<std::size_t>(row)].score = score;
    top5_[static_cast<std::size_t>(row)].round = round;
    play_scene_.set_high_score_cutoff(top5_[4].score);
    push_top5();
}

void GameSession::sync_top5() {
    high_score_ = std::max(high_score_, top5_[0].score);
    play_scene_.set_high_score_cutoff(top5_[4].score);
    push_top5();
}

void GameSession::leave_game(double rem_sec) {
    const HudState& hud = play_scene_.final_hud();
    last_game_score_ = std::max(0, hud.score_1up);
    push_attract_score();
    if (credits_ > 0) {
        credit_scene_.enter_from_game_end(credits_, high_score_, hud.score_1up, hud.round_number);
        mode_ = Mode::Credit;
        if (rem_sec > 1e-12) {
            credit_scene_.advance(rem_sec);
        }
    } else {
        // Game over: the attract mode starts again from its title.
        mode_ = Mode::Attract;
        attract_.seek_scene("title");
        if (rem_sec > 1e-12) {
            attract_.advance(rem_sec);
        }
    }
}

void GameSession::reset() {
    last_game_score_ = 0;
    push_attract_score();
    sync_top5();
    mode_ = Mode::Attract;
    credits_ = 0;
    attract_.reset();
    credit_scene_.reset();
    story_intro_scene_.reset();
    play_scene_.set_start_round(start_round_);
    play_scene_.reset();
    play_scene_.reset_timers();
    pending_sfx_.clear();
}

bool GameSession::seek_scene(const std::string& scene_name) {
    pending_sfx_.clear();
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
    if (scene_name == "play") {
        mode_ = Mode::Play;
        play_scene_.start_new_game(credits_, high_score_, start_round_);
        return true;
    }
    if (scene_name == "bonus") {
        mode_ = Mode::Play;
        const int bonus_round = (start_round_ >= 3 && ((start_round_ - 3) % 4) == 0) ? start_round_ : 3;
        play_scene_.start_new_game(credits_, high_score_, bonus_round);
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
            mode_ = Mode::Play;
            play_scene_.start_new_game(credits_, high_score_, start_round_);
            break;

        case Mode::Play:
        case Mode::NameEntry:
            pending_sfx_.emplace_back("stop_all");
            high_score_ = std::max(high_score_, play_scene_.high_score());
            push_top5();
            credits_ = play_scene_.credits();
            mode_ = Mode::Attract;
            attract_.seek_scene("top5");
            break;
    }
}

bool GameSession::can_interrupt_attract() const {
    const std::string cur = attract_.current_scene_name();
    return cur != "boot-sprite-test" && cur != "boot-self-test";
}

void GameSession::step(double dt_sec, const ControlStepEvents& ev) {
    play_scene_.advance_timers(dt_sec);
    cat_side_script::advance_step();
    switch (mode_) {
        case Mode::Attract:
            if (ev.coins_inserted > 0 && can_interrupt_attract()) {
                const int prev = credits_;
                credits_ = std::clamp(credits_ + ev.coins_inserted, 0, 99);
                credit_scene_.set_high_score(high_score_);
                credit_scene_.enter_from_coin(prev, credits_, last_game_score_);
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
            if (ev.coins_inserted > 0) {
                credits_ = std::clamp(credits_ + ev.coins_inserted, 0, 99);
                pending_sfx_.emplace_back("sfx_coin");
            }
            const double rem = story_intro_scene_.advance(dt_sec);
            if (story_intro_scene_.is_finished()) {
                play_scene_.start_new_game(credits_, high_score_, start_round_);
                mode_ = Mode::Play;
                if (rem > 1e-12) {
                    play_scene_.advance(rem);
                }
            }
            break;
        }

        case Mode::Play: {
            if (ev.coins_inserted > 0) {
                play_scene_.add_coins(ev.coins_inserted);
                credits_ = play_scene_.credits();
            }
            play_scene_.set_player_controls(ev.p1_input, ev.p1_door_pressed);
            play_scene_.note_buttons(ev.p1_door_pressed, ev.start1_pressed, ev.start2_pressed);
            const double rem = play_scene_.advance(dt_sec);
            high_score_ = std::max(high_score_, play_scene_.high_score());
            credits_ = play_scene_.credits();
            if (play_scene_.is_finished()) {
                const HudState& hud = play_scene_.final_hud();
                const int rank = play_scene_.name_entry_due()
                    ? insert_high_score(top5_, hud.score_1up, std::max(1, hud.round_number))
                    : -1;
                if (rank >= 0) {
                    name_entry_scene_.begin(top5_, rank, hud);
                    name_entry_scene_.set_has_credits(credits_ > 0);
                    mode_ = Mode::NameEntry;
                    if (rem > 1e-12) {
                        name_entry_scene_.advance(rem);
                    }
                    break;
                }
                pending_sfx_.emplace_back("stop_all");
                leave_game(rem);
            }
            break;
        }

        case Mode::NameEntry: {
            if (ev.coins_inserted > 0) {
                credits_ = std::clamp(credits_ + ev.coins_inserted, 0, 99);
                name_entry_scene_.set_has_credits(credits_ > 0);
                pending_sfx_.emplace_back("sfx_coin");
            }
            name_entry_scene_.set_controls(ev.p1_input, ev.p1_door_pressed);
            const double rem = name_entry_scene_.advance(dt_sec);
            if (name_entry_scene_.is_finished()) {
                top5_ = name_entry_scene_.entries();
                sync_top5();
                pending_sfx_.emplace_back("stop_all");
                leave_game(rem);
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

        case Mode::Play:
            play_scene_.collect_draw_commands(out);
            break;

        case Mode::NameEntry:
            name_entry_scene_.collect_draw_commands(out);
            break;
    }
}

void GameSession::drain_sfx(std::vector<std::string>& out) {
    attract_.drain_sfx(out);
    credit_scene_.drain_sfx(out);
    story_intro_scene_.drain_sfx(out);
    play_scene_.drain_sfx(out);
    name_entry_scene_.drain_sfx(out);
    for (std::string& sfx : pending_sfx_) {
        out.push_back(std::move(sfx));
    }
    pending_sfx_.clear();
}

void GameSession::drain_rumble(std::vector<RumbleEvent>& out) {
    if (mode_ == Mode::Play) {
        play_scene_.drain_rumble(out);
        return;
    }
    std::vector<RumbleEvent> discarded;
    play_scene_.drain_rumble(discarded);
}

bool GameSession::is_attract_cycle_finished() const {
    return mode_ == Mode::Attract && attract_.is_finished();
}

const MansionWorld* GameSession::demo_world() const {
    if (mode_ != Mode::Attract) {
        return nullptr;
    }
    const auto* demo = dynamic_cast<const PlayScene*>(attract_.current_scene());
    return (demo != nullptr && demo->is_demo()) ? &demo->world() : nullptr;
}

int GameSession::demo_cat_unused_decisions() const {
    if (mode_ != Mode::Attract) {
        return -1;
    }
    const auto* demo = dynamic_cast<const PlayScene*>(attract_.current_scene());
    return (demo != nullptr && demo->is_demo())
        ? static_cast<int>(demo->demo_cat_unused_decisions()) : -1;
}

const char* GameSession::mode_name() const {
    switch (mode_) {
        case Mode::Attract: return "attract";
        case Mode::Credit: return "credit";
        case Mode::StoryIntro: return "story_intro";
        case Mode::Play: return "play";
        case Mode::NameEntry: return "name_entry";
    }
    return "unknown";
}

int GameSession::credits() const {
    return (mode_ == Mode::Play) ? play_scene_.credits() : credits_;
}

int GameSession::high_score() const {
    return (mode_ == Mode::Play) ? std::max(high_score_, play_scene_.high_score()) : high_score_;
}

}  // namespace mappy
