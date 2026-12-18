#include "scenes/play_scene.hpp"

#include "core/constants.hpp"
#include "core/hud.hpp"
#include "world/door.hpp"
#include "world/mansion_layout.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace mappy {

namespace {

constexpr double kBlackIntroSec = 1.0 * kSimStepSec;
constexpr double kWaitOutsideSec = 33.0 * kSimStepSec;
constexpr double kStoryItemsSec = 1.0 * kSimStepSec;
constexpr double kStoryBlinkLagSec = 10.0 * kSimStepSec;  // the label's first blank, from the black step  // first colour change, from the end of the black step
constexpr double kWalkLeftInputSec = 50.0 * kSimStepSec;
constexpr double kQuestionDelaySec = 21.0 * kSimStepSec;
constexpr double kDoorFlashDelaySec = 31.0 * kSimStepSec;
constexpr double kTrampolineResetDelaySec = 31.0 * kSimStepSec;
constexpr double kPrePlayPauseSec = 62.0 * kSimStepSec;

constexpr double kReadyBlankSec = 2.0 * kSimStepSec;
constexpr double kReadyOnlySec = 63.0 * kSimStepSec;
constexpr double kReadyTotalSec = 124.0 * kSimStepSec;
constexpr double kRoundOnlySec = 62.0 * kSimStepSec;
// From a cleared house: the house stays a step, is wiped over the next, a black step, then the card.
constexpr int kClearWipeStep = 1;
constexpr double kClearWipeEdgePx = 16.0;
constexpr int kClearCardStep = 3;

constexpr double kRespawnSpawnSec = 64.0 * kSimStepSec;
// The house is redrawn for a new life: dark for a step, the house, then its items.
constexpr double kRespawnHouseSec = 1.0 * kSimStepSec;
// What the game has drawn of the house on the first frame it shows while building it: after a
// life or a cleared round the top row of the roof from column 22 on (the view still at 1 px),
// at the round start the whole roof and the top floor row from column 13 on.
constexpr int kRebuildRoofFromCol = 22;
constexpr double kRebuildScrollPx = 1.0;
constexpr int kHouseCols = 60;
constexpr double kFirstBuildRowFromWx = 13.0 * 8.0;
constexpr double kDemoBuildRowFromWx = 40.0 * 8.0;
constexpr double kRespawnItemsSec = 3.0 * kSimStepSec;
// The power doors stay one steady color until this long into play, then flash from red.
constexpr double kRespawnDoorFlashSec = 0.0;
constexpr double kRespawnPrePlayTotalSec = 126.0 * kSimStepSec;

constexpr double kBlink1UpIntervalSec = 16.0 * kSimStepSec;
// The blink clock restarts the step after play begins:
// blank for 16 steps from there, then on and off every 16.
constexpr double kPlayBlinkBaseSec = -1.0 * kSimStepSec;

bool one_up_blink_on(double t) {
    return t >= 0.0 && (static_cast<int>(std::floor(t / kBlink1UpIntervalSec + 1e-6)) & 1) != 0;
}

constexpr int kDeathShockStep = 103;
constexpr double kDeathFreezeSec = kDeathShockStep * kSimStepSec;
// A reserve life comes off the counter two steps before the house goes dark.
constexpr double kDeathLifeTakenSec = 294.0 * kSimStepSec;
constexpr double kDeathTotalSec = 296.0 * kSimStepSec;

constexpr double kClearHideCatsSec = 93.0 * kSimStepSec;
constexpr double kClearFanfareSec = 103.0 * kSimStepSec;
constexpr double kClearTotalSec = 253.0 * kSimStepSec;
// Before a bonus round the house stays a step more, then the screen is cleared (Mappy's sprite
// still shows a step) and stays blank a step before the bonus round's card.
constexpr int kClearBonusBlankStep = 254;
constexpr double kClearBonusTotalSec = 256.0 * kSimStepSec;

// Game over, counted in steps from the end of the death sequence: with no life left the
// sequence ends three steps sooner than for a respawn (no new life is set up). Step 0 shows the
// house cleared; 1 the PLAYER / GAME OVER text drawn before the view moved; from 2 the text and
// the cats in the moved view (the cats walk from 1); 422 everything cleared; 455 the CREDIT line
// of the attract mode, whose title follows at 468.
constexpr double kDeathGameOverSec = 293.0 * kSimStepSec;
constexpr int kGameOverCatsStep = 0;
constexpr int kGameOverViewStep = 2;
constexpr int kGameOverClearStep = 422;
constexpr int kGameOverCreditStep = 455;
constexpr int kGameOverCreditEndSteps = 456;
constexpr double kGameOverCreditEndSec = kGameOverCreditEndSteps * kSimStepSec;
constexpr int kGameOverTotalSteps = 468;
constexpr double kGameOverTotalSec = kGameOverTotalSteps * kSimStepSec;
// With a score for the TOP 5, the name entry follows the cleared screen instead of CREDIT.
constexpr int kGameOverEntrySteps = 454;
constexpr double kGameOverEntrySec = kGameOverEntrySteps * kSimStepSec;
// The view during game over: 116 px left of the play view.
constexpr double kGameOverViewShiftPx = 116.0;
// The PLAYER / GAME OVER text: x of its first cell in the moved view, text rows 16 and 18.
constexpr double kGameOverTextX = 84.0;
constexpr double kHurrySfxDurationSec = 121.0 * kSimStepSec;
constexpr double kHurryEndWaitSec = 1.0 * kSimStepSec;
constexpr double kHurryBannerSpeedPxPerSec = 2.0 / kSimStepSec;
constexpr double kHurryBannerAnimStepSec = 4.0 * kSimStepSec;


// The attract demo, in steps from its start: the house (and the world clock) from 9, the power
// doors flash and GAME OVER is shown from 10, the cats come out at 72, Mappy at 104 in his
// walking pose and a step later standing; play from 134, the script a step after that.
constexpr int kDemoHouseStep = 9;
constexpr int kDemoFlashStep = 10;
constexpr int kDemoCatsStep = 72;
constexpr int kDemoMappyStep = 104;
constexpr int kDemoMappyStandStep = 105;
constexpr int kDemoPlayStep = 134;
constexpr double kDemoScriptDelaySec = 1.0 * kSimStepSec;
// Caught in the demo: shocked among the stopped cats until 102 steps, then the same spin as in
// a game, with no tune and no life taken. 268 steps after the catch the house is cleared; Mappy's
// last pose stays one more step over the empty screen, then the demo ends.
constexpr int kDemoDeathShockStep = 102;
constexpr int kDemoClearStep = 268;
constexpr double kDemoDeathTotalSec = (kDemoClearStep + 1) * kSimStepSec;
// The GAME OVER sign over the demo.
constexpr double kDemoGameOverX = 97.0;
constexpr double kDemoGameOverY = 171.0;

}  // namespace

void PlayScene::set_start_round(int round_number) {
    start_round_ = std::clamp(round_number, 1, 99);
}

void PlayScene::start_new_game(int credits, int high_score, int start_round) {
    world_.set_demo_cat_script(nullptr);
    demo_ = false;
    death_shock_step_ = kDeathShockStep;
    set_start_round(start_round);
    phase_sec_ = 0.0;
    play_elapsed_sec_ = 0.0;
    scene_clock_sec_ = 0.0;
    pan_scroll_px_ = 256.0;
    show_question_mark_ = false;
    is_respawn_ = false;
    round_from_clear_ = false;
    round_from_bonus_ = false;
    respawn_actors_spawned_ = false;
    respawn_door_flash_pending_ = false;
    respawn_mappy_stage_ = 0;
    death_sfx_played_ = false;
    death_life_taken_ = false;
    death_wave_wait_steps_ = 0;
    death_tasks_steps_ = 0;
    clear_cats_hidden_ = false;
    clear_fanfare_played_ = false;
    finished_ = false;
    live_move_x_ = 0;
    door_pulse_pending_ = false;

    if (is_bonus_round(start_round_)) {
        setup_round_layout(start_round_, 0, high_score, credits, 2);
        story_entry_ = false;  // the game starts in the bonus round, not after the story
        phase_ = Phase::BonusRound;
        bonus_scene_.start_bonus(start_round_, 0, high_score, credits, 2, 0);
        return;
    }

    setup_round_layout(start_round_, 0, high_score, credits, 2);
    phase_ = Phase::FirstRoundEntry;
    entry_stage_ = EntryStage::Black;
    world_.set_trampoline_task(false);  // off through the intro
    // After the story the power doors start in their drawn colour and flash from the door task's
    // first run, while Mappy still waits outside.
    story_entry_ = true;
    story_clock_sec_ = 0.0;
    world_.items().set_visible(false);  // the items' sprites come one step after the house
    for (Door& door : world_.doors()) {
        if (door.is_power()) {
            door.set_closed_color_idx(0);
        }
    }
}

void PlayScene::reset() {
    if (demo_) {
        restart_demo();
        return;
    }
    start_new_game(0, 20000, start_round_);
}

void PlayScene::start_demo(const DemoScript& script, const DemoCatScript& cat_script) {
    demo_script_ = script;
    demo_cat_script_ = cat_script;
    restart_demo();
    world_.set_demo_cat_script(&demo_cat_script_);
}

void PlayScene::restart_demo() {
    start_new_game(0, 20000, 1);
    demo_cat_script_.reset();
    world_.set_demo_cat_script(&demo_cat_script_);
    demo_ = true;
    death_shock_step_ = kDemoDeathShockStep;
    demo_player_.start(&demo_script_);
    demo_script_delay_sec_ = 0.0;
    demo_game_over_shown_ = false;
    story_entry_ = false;
    phase_ = Phase::DemoEntry;
    phase_sec_ = 0.0;

    world_.set_catch_grace(false);
    world_.set_entry_doorway_open(false);
    world_.camera().lock_at(232.0);
    world_.items().set_visible(true);
    for (Door& door : world_.doors()) {
        if (door.is_power()) {
            door.set_closed_color_idx(3);
        }
    }
    HudState& hud = world_.hud();
    hud = HudState{};
    hud.score_enabled = false;
    hud.round_number = 1;
}

void PlayScene::step_demo_entry(double& remaining) {
    const double before = phase_sec_;
    double step_dt = remaining;
    for (int b : {kDemoHouseStep, kDemoFlashStep, kDemoCatsStep, kDemoMappyStep, kDemoMappyStandStep, kDemoPlayStep}) {
        const double at = b * kSimStepSec;
        if (before + kTimeEpsilon < at) {
            step_dt = std::min(step_dt, at - before);
            break;
        }
    }
    if (before + kTimeEpsilon >= kDemoHouseStep * kSimStepSec) {
        world_.step(step_dt, PlayerInput{0, false});
    }
    phase_sec_ += step_dt;
    remaining -= step_dt;

    auto reached = [&](int b) {
        const double at = b * kSimStepSec;
        return before + kTimeEpsilon < at && phase_sec_ + kTimeEpsilon >= at;
    };
    if (reached(kDemoHouseStep)) {
        // The doors kept running from the how-to: the redrawn power doors take the next beat's colour.
        for (Door& door : world_.doors()) {
            if (door.is_power()) {
                door.enable_flashing(true);
            }
        }
        DoorClock::set_running(true);
    }
    if (reached(kDemoFlashStep)) {
        demo_game_over_shown_ = true;
    }
    if (reached(kDemoCatsStep)) {
        spawn_round_cats();
    }
    if (reached(kDemoMappyStep)) {
        world_.mappy().spawn(411.0, 240.0, false, 0);
        world_.mappy().set_pose_override(0);
    }
    if (reached(kDemoMappyStandStep)) {
        world_.mappy().set_pose_override(1);
    }
    if (phase_sec_ + kTimeEpsilon >= kDemoPlayStep * kSimStepSec) {
        enter_active_play();
        demo_script_delay_sec_ = kDemoScriptDelaySec;
    }
}

void PlayScene::setup_round_layout(int round_number,
                                   int score_1up,
                                   int high_score,
                                   int credits,
                                   int reserve_lives,
                                   int bonus_lives_given) {
    world_.load(make_round_layout(round_number));
    difficulty_ = make_round_difficulty(round_number);
    world_.apply_difficulty(difficulty_);
    hurry_stage_ = 0;
    hurry_timer_sec_ = difficulty_.hurry_first_sec;
    hurry_banner_wx_ = 0.0;
    hurry_banner_uy_ = 120.0;
    hurry_banner_sec_ = 0.0;

    world_.set_frozen(true);
    world_.set_catch_grace(true);
    world_.camera().lock_unclamped(256.0);
    world_.set_entry_doorway_open(true);
    world_.items().set_visible(true);
    for (Door& door : world_.doors()) {
        if (door.is_power()) {
            door.set_closed_color_idx(3);
        }
    }

    HudState& hud = world_.hud();
    hud.score_1up = score_1up;
    hud.high_score = std::max(high_score, score_1up);
    hud.credits = std::clamp(credits, 0, 99);
    hud.round_number = round_number;
    hud.reserve_lives = reserve_lives;
    hud.bonus_lives_given = bonus_lives_given;
    hud.stale_score = -1;
    hud.stale_badges = -1;
    hud.show_lives = true;
    hud.show_1up_label = true;
    hud.score_enabled = true;
}

void PlayScene::spawn_round_cats() {
    world_.spawn_live_cat(CatActor::Kind::Goro, CatActor::AiRole::Patrol, 385.0, 80.0, -1, +1);
    const int n = std::clamp(difficulty_.initial_meowky_count, 1, 7);
    for (int i = 0; i < n; ++i) {
        const MeowkySpawnSpec& sp = difficulty_.meowky_spawns[static_cast<std::size_t>(i)];
        const CatActor::AiRole role = (i == 0) ? CatActor::AiRole::Chaser : CatActor::AiRole::Roamer;
        const std::size_t idx = world_.spawn_live_cat(CatActor::Kind::Meowky, role, sp.wx, sp.uy, sp.initial_hdir);
        world_.cats()[idx].set_ai_slot(i);
    }
}

void PlayScene::queue_sfx_after(int steps, const char* name) {
    delayed_sfx_.push_back({static_cast<double>(steps) * kSimStepSec, name});
}

void PlayScene::release_delayed_sfx(double dt_sec) {
    for (std::size_t i = 0; i < delayed_sfx_.size();) {
        delayed_sfx_[i].sec_left -= dt_sec;
        if (delayed_sfx_[i].sec_left <= kTimeEpsilon) {
            world_.queue_sfx(delayed_sfx_[i].name);
            delayed_sfx_.erase(delayed_sfx_.begin() + static_cast<std::ptrdiff_t>(i));
        } else {
            ++i;
        }
    }
}

void PlayScene::stop_all_bgm() {
    // The tune stops the step after (the game's mode routine clears it on its next run); a tune
    // still waiting to start is dropped.
    for (std::size_t i = 0; i < delayed_sfx_.size();) {
        if (delayed_sfx_[i].name.rfind("loop:", 0) == 0) {
            delayed_sfx_.erase(delayed_sfx_.begin() + static_cast<std::ptrdiff_t>(i));
        } else {
            ++i;
        }
    }
    queue_sfx_after(1, "stop:bgm_main");
    queue_sfx_after(1, "stop:bgm_main_hurry");
    world_.queue_sfx("stop:bgm_bonus_intro");
    world_.queue_sfx("stop:bgm_bonus_play");
    world_.queue_sfx("stop:bgm_bonus_end");
}

bool PlayScene::bonus_round_next() const {
    const int round = test_clear_round_ > 0 ? test_clear_round_ : world_.hud().round_number;
    return is_bonus_round(round + 1);
}

void PlayScene::begin_round_clear() {
    stop_all_bgm();
    // The doors stop with the house.
    DoorClock::set_running(false);
    world_.set_frozen(true);
    phase_ = Phase::RoundClear;
    phase_sec_ = 0.0;
    clear_cats_hidden_ = false;
    clear_fanfare_played_ = false;
    // With a wave in flight the game parks the cats before their next move; otherwise they make
    // it (they show where the clearing step left them).
    clear_parked_ = world_.microwave_busy();
}

void PlayScene::test_force_clear(int round_number) {
    if (phase_ != Phase::ActivePlay) {
        return;
    }
    test_clear_round_ = round_number;
    begin_round_clear();
    // A beat the doors took in the step just played is taken back with its colour.
    for (Door& door : world_.doors()) {
        door.refresh_flash_color();
    }
}

void PlayScene::test_set_hurry_steps(int steps, int frame_count) {
    if (phase_ != Phase::ActivePlay || (hurry_stage_ != 0 && hurry_stage_ != 2) || steps < 1) {
        return;
    }
    hurry_timer_sec_ = static_cast<double>(steps) * kSimStepSec;
    if (frame_count >= 0) {
        blink_base_sec_ = static_cast<double>(frame_count - 1) * kSimStepSec - play_elapsed_sec_;  // this step adds one
    }
}

void PlayScene::set_player_controls(const PlayerInput& raw_input, bool door_pressed_edge) {
    live_move_x_ = raw_input.move_x;
    if (door_pressed_edge) {
        door_pulse_pending_ = true;
    }
    if (phase_ == Phase::BonusRound) {
        bonus_scene_.set_player_controls(raw_input);
    }
}

void PlayScene::note_buttons(bool door, bool start1, bool start2) {
    if (phase_ == Phase::BonusRound) {
        bonus_scene_.note_buttons(door, start1, start2);
    }
}

void PlayScene::add_coins(int count) {
    if (count <= 0) {
        return;
    }
    if (phase_ == Phase::BonusRound) {
        bonus_scene_.add_coins(count);
        return;
    }
    HudState& hud = world_.hud();
    hud.credits = std::clamp(hud.credits + count, 0, 99);
    world_.queue_sfx("sfx_coin");
}

void PlayScene::enter_active_play() {
    round_from_clear_ = false;
    // The 1UP blink restarts with play (blank first), after the story as after a respawn.
    blink_base_sec_ = kPlayBlinkBaseSec;
    // The game's play routine turns the tune on two steps after play starts (three after the story).
    const int tune_after_steps = story_entry_ ? 3 : 2;
    round_from_bonus_ = false;
    story_entry_ = false;
    world_.set_trampoline_task(true);  // on by the time play starts (the demo has no question delay)
    phase_ = Phase::ActivePlay;
    phase_sec_ = 0.0;
    play_elapsed_sec_ = 0.0;
    // The routine that turns the tune on draws the score too (the badges stay as they are), in
    // the picture of that same step: the step before it as this world draws.
    score_redraw_sec_ = static_cast<double>(tune_after_steps - 1) * kSimStepSec;
    hurry_stage_ = 0;
    hurry_timer_sec_ = difficulty_.hurry_first_sec;
    hurry_banner_wx_ = 0.0;
    hurry_banner_sec_ = 0.0;
    door_pulse_pending_ = false;
    world_.set_frozen(false);
    world_.set_entry_doorway_open(false);
    world_.camera().unlock();
    world_.mappy().clear_pose_override();
    if (demo_) {
        // The demo has no tune, and its 1UP label stays as drawn.
        world_.mappy().set_walk_anim(0, 1);
        return;
    }
    world_.mappy().set_walk_anim(1, 0);  // round setup clears the counter (the first step in here counts once more)
    world_.hud().show_1up_label = false;
    queue_sfx_after(tune_after_steps, "loop:bgm_main");
}

int PlayScene::caught_step() const {
    return static_cast<int>(std::floor(phase_sec_ / kSimStepSec + 1e-6));
}

void PlayScene::update_caught_pose() {
    // Mappy stays shocked among the stopped cats, then alone as the death tune
    // starts, spins, and flips between two poses.
    const int d = static_cast<int>(std::floor(phase_sec_ / kSimStepSec + 1e-6)) - death_shock_step_;
    if (d < 0) {
        if (phase_sec_ > kTimeEpsilon) {
            world_.mappy().set_pose_override(9);
        }
        return;
    }
    world_.set_mappy_only_sprites(true);
    if (d == 0) {
        world_.mappy().set_pose_override(9);
    } else if (d <= 72) {
        world_.mappy().set_pose_override(12 + ((d >> 1) & 7));
    } else if (d == 73) {
        world_.mappy().set_pose_override(16);
    } else if (d <= 104) {
        world_.mappy().set_pose_override((d & 2) ? 10 : 11);
    } else {
        world_.mappy().set_pose_override(11);
    }
}

double PlayScene::advance(double dt_sec) {
    if (finished_ || dt_sec <= 0.0) {
        return std::max(0.0, dt_sec);
    }
    scene_clock_sec_ += dt_sec;
    release_delayed_sfx(dt_sec);
    if (score_redraw_sec_ > 0.0) {
        score_redraw_sec_ -= dt_sec;
        if (score_redraw_sec_ <= kTimeEpsilon) {
            score_redraw_sec_ = 0.0;
            world_.hud().stale_score = -1;
        }
    }
    if (phase_ == Phase::FirstRoundEntry && story_entry_) {
        story_clock_sec_ += dt_sec;
    }

    double remaining = dt_sec;
    while (remaining > kTimeEpsilon && !finished_) {
        switch (phase_) {
            case Phase::DemoEntry:
                step_demo_entry(remaining);
                break;

            case Phase::FirstRoundEntry: {
                switch (entry_stage_) {
                    case EntryStage::Black: {
                        const double step_dt = std::min(remaining, std::max(0.0, kBlackIntroSec - phase_sec_));
                        phase_sec_ += step_dt;
                        remaining -= step_dt;
                        if (phase_sec_ + kTimeEpsilon >= kBlackIntroSec) {
                            entry_stage_ = EntryStage::WaitOutside;
                        world_.set_trampoline_task(false);
                            phase_sec_ = 0.0;
                        }
                        break;
                    }

                    case EntryStage::WaitOutside: {
                        const double step_dt = std::min(remaining, std::max(0.0, kWaitOutsideSec - phase_sec_));
                        if (story_entry_ && phase_sec_ <= kTimeEpsilon) {
                            // The doors start running as the round comes up.
                            for (Door& door : world_.doors()) {
                                if (door.is_power()) {
                                    door.enable_flashing(true);
                                }
                            }
                            DoorClock::set_running(true);
                        }
                        if (story_entry_) {
                            for (Door& door : world_.doors()) {
                                door.update_flash(step_dt);
                            }
                        }
                        phase_sec_ += step_dt;
                        remaining -= step_dt;
                        if (story_entry_ && phase_sec_ + kTimeEpsilon >= kStoryItemsSec) {
                            world_.items().set_visible(true);
                        }
                        if (phase_sec_ + kTimeEpsilon >= kWaitOutsideSec) {
                            world_.mappy().spawn(454.0, 240.0, false, 0);
                            world_.mappy().set_walk_anim(1, 0);  // round setup clears the counter (the first step in here counts once more)
                            world_.mappy().set_moving_visual(true);
                            world_.mappy().set_entry_ledge_enabled(true);  // spawn clears it
                            // The frame before, he stood one step further right.
                            world_.mappy().set_entry_shown(455.0, 240.0, 0);
                            world_.set_frozen(false);
                            world_.queue_sfx("bgm_round_start");
                            entry_stage_ = EntryStage::WalkAndBounce;
                            phase_sec_ = 0.0;
                        }
                        break;
                    }

                    case EntryStage::WalkAndBounce: {
                        double step_dt = remaining;
                        if (phase_sec_ + kTimeEpsilon < kWalkLeftInputSec) {
                            step_dt = std::min(step_dt, kWalkLeftInputSec - phase_sec_);
                        }
                        const PlayerInput walk_in{
                            (phase_sec_ + kTimeEpsilon < kWalkLeftInputSec) ? -1 : 0,
                            false,
                        };
                        world_.step(step_dt, walk_in);
                        world_.camera().lock_unclamped(256.0);
                        phase_sec_ += step_dt;
                        remaining -= step_dt;

                        if (phase_sec_ >= 40.0 * kSimStepSec && world_.mappy().is_on_floor()) {
                            world_.mappy().set_position(411.0, 240.0);
                            world_.mappy().set_moving_visual(false);
                            world_.set_frozen(true);
                            // He stands one frame with the doorway still open; the pan
                            // starts from one step beyond the view so it holds that frame.
                            pan_scroll_px_ = 258.0;
                            entry_stage_ = EntryStage::PanCamera;
                            phase_sec_ = 0.0;
                        }
                        break;
                    }

                    case EntryStage::PanCamera: {
                        const double to_target = std::max(0.0, (pan_scroll_px_ - 232.0) * kSimStepSec);
                        const double step_dt = std::min(remaining, to_target);
                        pan_scroll_px_ = std::max(232.0, pan_scroll_px_ - (1.0 / kSimStepSec) * step_dt);
                        world_.camera().lock_unclamped(std::min(256.0, pan_scroll_px_));
                        world_.set_entry_doorway_open(false);
                        world_.mappy().set_entry_ledge_enabled(false);
                        // The held frame still shows the walk's first pose.
                        world_.mappy().set_pose_override(pan_scroll_px_ > 256.5 ? 0 : -1);
                        for (Door& door : world_.doors()) {
                            door.update_flash(step_dt);  // the story's flash keeps going
                        }
                        phase_sec_ += step_dt;
                        remaining -= step_dt;
                        if (pan_scroll_px_ <= 233.0 + 1e-6) {
                            // The sign is up as the view takes its last step (next frame).
                            show_question_mark_ = true;
                            entry_stage_ = EntryStage::QuestionDelay;
                            phase_sec_ = 0.0;
                        }
                        break;
                    }

                    case EntryStage::QuestionDelay: {
                        const double step_dt = std::min(remaining, std::max(0.0, kQuestionDelaySec - phase_sec_));
                        world_.camera().lock_at(232.0);
                        world_.mappy().set_facing_right(true);
                        for (Door& door : world_.doors()) {
                            door.update_flash(step_dt);
                        }
                        phase_sec_ += step_dt;
                        remaining -= step_dt;
                        if (phase_sec_ + kTimeEpsilon >= kQuestionDelaySec) {
                            // Only now the trampoline he came in on gives under the jump.
                            const int entry_shaft = world_.layout().entry_shaft;
                            if (entry_shaft >= 0
                                && static_cast<std::size_t>(entry_shaft) < world_.trampolines().size()) {
                                // His jump in took it while the trampoline task was off: its
                                // bounce plays now, and counts as his when it ends.
                                Trampoline& tr = world_.trampolines()[static_cast<std::size_t>(entry_shaft)];
                                tr.claim(true);
                            }
                            world_.set_trampoline_task(true);
                            for (Door& door : world_.doors()) {
                                if (door.is_power()) {
                                    door.enable_flashing(true);
                                }
                            }
                            DoorClock::set_running(true);
                            entry_stage_ = EntryStage::DoorFlashDelay;
                            phase_sec_ = 0.0;
                        }
                        break;
                    }

                    case EntryStage::DoorFlashDelay: {
                        const double step_dt = std::min(remaining, std::max(0.0, kDoorFlashDelaySec - phase_sec_));
                        world_.step(step_dt, PlayerInput{0, false});
                        phase_sec_ += step_dt;
                        remaining -= step_dt;
                        if (phase_sec_ + kTimeEpsilon >= kDoorFlashDelaySec) {
                            world_.reset_trampolines();
                            entry_stage_ = EntryStage::TrampolineResetDelay;
                            phase_sec_ = 0.0;
                        }
                        break;
                    }

                    case EntryStage::TrampolineResetDelay: {
                        const double step_dt = std::min(remaining, std::max(0.0, kTrampolineResetDelaySec - phase_sec_));
                        world_.step(step_dt, PlayerInput{0, false});
                        phase_sec_ += step_dt;
                        remaining -= step_dt;
                        if (phase_sec_ + kTimeEpsilon >= kTrampolineResetDelaySec) {
                            show_question_mark_ = false;
                            entry_stage_ = EntryStage::PrePlayPause;
                            phase_sec_ = 0.0;
                        }
                        break;
                    }

                    case EntryStage::PrePlayPause: {
                        const double step_dt = std::min(remaining, std::max(0.0, kPrePlayPauseSec - phase_sec_));
                        if (phase_sec_ <= 0.0) {
                            // The frame after the sign goes he turns back, a step to the left,
                            // and the cats come out.
                            world_.mappy().set_position(410.0, 240.0);
                            world_.mappy().set_facing_right(false);
                            spawn_round_cats();
                        }
                        world_.step(step_dt, PlayerInput{0, false});
                        phase_sec_ += step_dt;
                        remaining -= step_dt;
                        if (phase_sec_ + kTimeEpsilon >= kPrePlayPauseSec) {
                            enter_active_play();
                        }
                        break;
                    }
                }
                break;
            }

            case Phase::RespawnReady: {
                const double target_sec = is_respawn_ ? kReadyTotalSec
                    : kRoundOnlySec + (round_from_clear_ ? (kClearCardStep - 1) * kSimStepSec
                                       : round_from_bonus_ ? -kSimStepSec : 0.0);
                const double step_dt = std::min(remaining, std::max(0.0, target_sec - phase_sec_));
                phase_sec_ += step_dt;
                remaining -= step_dt;
                if (round_from_clear_ || round_from_bonus_) {
                    // The 1UP label keeps blinking until the next house is built.
                    play_elapsed_sec_ += step_dt;
                }
                if (phase_sec_ + kTimeEpsilon >= target_sec) {
                    if (!is_respawn_ && (round_from_clear_ || round_from_bonus_)) {
                        // The next house comes up like a new life's: Mappy and the cats start inside.
                        const HudState& h = world_.hud();
                        setup_round_layout(h.round_number, h.score_1up, h.high_score, h.credits, h.reserve_lives,
                                           h.bonus_lives_given);
                        world_.hud().show_1up_label = one_up_blink_on(play_elapsed_sec_ + blink_base_sec_);
                    }
                    if (is_respawn_ || round_from_clear_ || round_from_bonus_) {
                        world_.reset_for_respawn();
                        world_.set_frozen(true);
                        world_.camera().lock_at(232.0);
                        for (Door& door : world_.doors()) {
                            if (door.is_power()) {
                                door.enable_flashing(false);
                                door.set_closed_color_idx(0);
                            }
                        }
                        respawn_door_flash_pending_ = true;
                        respawn_door_beat_color_ = is_respawn_;
                        world_.set_items_shown(false);
                        phase_ = Phase::RespawnPrePlay;
                        phase_sec_ = 0.0;
                        respawn_actors_spawned_ = false;
                    } else {
                        const HudState& h = world_.hud();
                        setup_round_layout(h.round_number, h.score_1up, h.high_score, h.credits, h.reserve_lives,
                                           h.bonus_lives_given);
                        phase_ = Phase::FirstRoundEntry;
                        entry_stage_ = EntryStage::WaitOutside;
                        world_.set_trampoline_task(false);
                        story_entry_ = false;
                        phase_sec_ = 0.0;
                        pan_scroll_px_ = 256.0;
                        show_question_mark_ = false;
                    }
                }
                break;
            }

            case Phase::RespawnPrePlay: {
                double step_dt = std::min(remaining, std::max(0.0, kRespawnPrePlayTotalSec - phase_sec_));
                if (!respawn_actors_spawned_ && phase_sec_ + kTimeEpsilon < kRespawnSpawnSec) {
                    step_dt = std::min(step_dt, kRespawnSpawnSec - phase_sec_);
                }
                if (phase_sec_ + kTimeEpsilon < kRespawnItemsSec) {
                    step_dt = std::min(step_dt, kRespawnItemsSec - phase_sec_);
                }
                world_.step(step_dt, PlayerInput{0, false});
                phase_sec_ += step_dt;
                remaining -= step_dt;
                if (round_from_clear_ || round_from_bonus_) {
                    play_elapsed_sec_ += step_dt;
                }
                if (phase_sec_ + kTimeEpsilon >= kRespawnItemsSec) {
                    world_.set_items_shown(true);
                }

                if (!respawn_actors_spawned_ && phase_sec_ + kTimeEpsilon >= kRespawnSpawnSec) {
                    respawn_actors_spawned_ = true;
                    spawn_round_cats();
                }
                if (phase_sec_ + kTimeEpsilon >= kRespawnPrePlayTotalSec) {
                    // He is not shown yet, but the cats already go by where he will stand.
                    world_.mappy().set_position(383.0, 240.0);
                    if (respawn_door_beat_color_) {
                        // After a miss the door clock has run on through the house redraw: the
                        // power doors keep the redraw colour until its first beat in play, which
                        // can fall on the first frame of play.
                        respawn_door_flash_pending_ = false;
                        for (Door& door : world_.doors()) {
                            if (door.is_power()) {
                                door.enable_flashing(true);
                            }
                        }
                        if (DoorClock::start_with_this_step()) {
                            for (Door& door : world_.doors()) {
                                door.show_beat_color();
                            }
                        }
                    }
                    enter_active_play();
                    // After a new life the blink clock restarts on the first step of play itself.
                    blink_base_sec_ = 0.0;
                    respawn_mappy_stage_ = 1;
                }
                break;
            }

            case Phase::ActivePlay: {
                if (hurry_stage_ == 1) {
                    door_pulse_pending_ = false;
                    // The 1UP label keeps blinking on the play clock while the world waits.
                    world_.hud().show_1up_label =
                        one_up_blink_on(play_elapsed_sec_ + blink_base_sec_);
                    const double until_done = std::max(0.0, hurry_end_sec_ - hurry_banner_sec_);
                    // The doors start again once the banner has gone, a step before the house.
                    if (!DoorClock::running()
                        && hurry_banner_sec_ + kTimeEpsilon >= hurry_end_sec_ - kHurryEndWaitSec) {
                        DoorClock::set_running(true);
                    }
                    if (until_done <= kTimeEpsilon) {
                        world_.unfreeze_before_mappy_step();
                        world_.spawn_hurry_reinforcements();
                        queue_sfx_after(2, "loop:bgm_main_hurry");
                        hurry_stage_ = 2;
                        // The slow clock never stopped: the coin comes the second
                        // count after Hurry started, the banner wait included.
                        hurry_timer_sec_ = std::max(kSimStepSec, difficulty_.hurry_second_sec - hurry_banner_sec_);
                        break;
                    }
                    const double next_blink_stop =
                        (std::floor((play_elapsed_sec_ + blink_base_sec_) / kBlink1UpIntervalSec + 1e-6) + 1.0) * kBlink1UpIntervalSec
                        - blink_base_sec_;
                    const double step_dt = std::min({remaining, until_done,
                                                     std::max(kSimStepSec * 0.1, next_blink_stop - play_elapsed_sec_)});
                    play_elapsed_sec_ += step_dt;
                    hurry_banner_sec_ += step_dt;
                    hurry_banner_wx_ -= kHurryBannerSpeedPxPerSec * step_dt;
                    remaining -= step_dt;

                    break;
                }

                if (!demo_) {
                    world_.hud().show_1up_label = one_up_blink_on(play_elapsed_sec_ + blink_base_sec_);
                }

                const double next_blink =
                    (std::floor((play_elapsed_sec_ + blink_base_sec_) / kBlink1UpIntervalSec + 1e-6) + 1.0) * kBlink1UpIntervalSec
                        - blink_base_sec_;
                double step_dt = std::min(remaining, std::max(kSimStepSec * 0.1, next_blink - play_elapsed_sec_));
                if ((hurry_stage_ == 0 || hurry_stage_ == 2) && hurry_timer_sec_ > kTimeEpsilon) {
                    step_dt = std::min(step_dt, hurry_timer_sec_);
                }
                if (respawn_door_flash_pending_ && play_elapsed_sec_ + kTimeEpsilon < kRespawnDoorFlashSec) {
                    step_dt = std::min(step_dt, kRespawnDoorFlashSec - play_elapsed_sec_);
                }
                PlayerInput controls{live_move_x_, door_pulse_pending_};
                door_pulse_pending_ = false;
                const bool demo_waiting = demo_ && demo_script_delay_sec_ > kTimeEpsilon;
                if (demo_) {
                    // The script holds the lever until its next change.
                    if (demo_waiting) {
                        step_dt = std::min(step_dt, demo_script_delay_sec_);
                        controls = PlayerInput{0, false};
                    } else {
                        const double to_change = demo_player_.time_to_next_change();
                        if (to_change > kTimeEpsilon) {
                            step_dt = std::min(step_dt, to_change);
                        }
                        controls = demo_player_.current();
                    }
                }

                // The step the slow count runs out already stops the house for the HURRY.
                if (hurry_stage_ == 0 && hurry_timer_sec_ <= step_dt + kTimeEpsilon
                    && !world_.is_mappy_caught()) {
                    world_.freeze_after_mappy_step();
                    DoorClock::set_running(false);  // the doors stop with the house
                }
                world_.step(step_dt, controls);
                play_elapsed_sec_ += step_dt;
                remaining -= step_dt;
                if (demo_waiting) {
                    demo_script_delay_sec_ = std::max(0.0, demo_script_delay_sec_ - step_dt);
                } else if (demo_ && !world_.is_mappy_caught()) {
                    demo_player_.advance(step_dt);
                }
                if (respawn_mappy_stage_ == 1) {
                    // Mappy comes back a step into play, in his walking pose for a step.
                    world_.mappy().spawn(383.0, 240.0, false, 0);
                    world_.mappy().set_pose_override(0);
                    respawn_mappy_stage_ = 2;
                } else if (respawn_mappy_stage_ == 2) {
                    world_.mappy().clear_pose_override();
                    respawn_mappy_stage_ = 0;
                }
                if (respawn_door_flash_pending_ && play_elapsed_sec_ + kTimeEpsilon >= kRespawnDoorFlashSec) {
                    respawn_door_flash_pending_ = false;
                    for (Door& door : world_.doors()) {
                        if (door.is_power()) {
                            door.enable_flashing(true);
                        }
                    }
                    DoorClock::set_running(true);
                }

                HudState& hud = world_.hud();
                if (world_.is_catch_settled()) {
                    // The game stops the doors before their task runs in the frame it finds
                    // Mappy caught, so that frame has no beat.
                    DoorClock::set_running(false);
                }
                if (demo_ && world_.is_catch_settled()) {
                    phase_ = Phase::CaughtAndDeath;
                    phase_sec_ = 0.0;
                } else if (world_.is_catch_settled()) {
                    stop_all_bgm();
                    // The label keeps blinking through this step and stays lit from the next.
                    hud.show_1up_label = one_up_blink_on(play_elapsed_sec_ + blink_base_sec_);
                    phase_ = Phase::CaughtAndDeath;
                    phase_sec_ = 0.0;
                    death_sfx_played_ = false;
                    death_life_taken_ = false;
                    death_wave_wait_steps_ = 0;
                    death_tasks_steps_ = 0;
                } else if (world_.items().all_collected()) {
                    begin_round_clear();
                } else if (hurry_stage_ == 0 || hurry_stage_ == 2) {
                    hurry_timer_sec_ -= step_dt;
                    if (hurry_timer_sec_ <= kTimeEpsilon) {
                        if (hurry_stage_ == 0) {
                            hurry_stage_ = 1;
                            hurry_banner_sec_ = 0.0;
                            hurry_banner_wx_ = world_.camera().scroll_px() + kRefW - 4.0;
                            hurry_banner_uy_ = std::clamp(world_.mappy().uy() - 10.0, 32.0, 248.0);
                            // The house waits for the banner to leave the view and the warning
                            // to end, then a step more (the game clears the banner first), and
                            // moves on in the next step.
                            hurry_end_sec_ = std::max(
                                (hurry_banner_wx_ + 32.0 - world_.camera().scroll_px()) / kHurryBannerSpeedPxPerSec,
                                kHurrySfxDurationSec) + kHurryEndWaitSec;
                            world_.set_frozen(true);
                            queue_sfx_after(1, "stop:bgm_main");
                            queue_sfx_after(1, "sfx_hurry");
                        } else {
                            hurry_stage_ = 3;
                            world_.queue_sfx("sfx_gosenzo");
                            world_.spawn_gosenzo();
                        }
                    }
                }
                break;
            }

            case Phase::CaughtAndDeath: {
                if (demo_) {
                    const double step_dt = std::min(remaining, std::max(0.0, kDemoDeathTotalSec - phase_sec_));
                    phase_sec_ += step_dt;
                    remaining -= step_dt;
                    if (phase_sec_ + kTimeEpsilon >= kDemoDeathTotalSec) {
                        finished_ = true;
                        DoorClock::set_running(false);
                        break;
                    }
                    if (caught_step() < kDemoClearStep) {
                        update_caught_pose();
                    }
                    break;
                }
                world_.catch_up_shown();
                if (death_tasks_steps_ > 0) {
                    // The game's other tasks (the items' blink among them) run a step more.
                    --death_tasks_steps_;
                    world_.step_microwave_only(std::min(remaining, kSimStepSec));
                }
                if (phase_sec_ <= kTimeEpsilon && (world_.microwave_busy() || death_wave_wait_steps_ > 0)) {
                    // The end sequence waits until the wave and its score popup are gone.
                    const bool wave_was_out = world_.microwave().is_active();
                    const bool sign_was_out = world_.microwave().is_score_active();
                    const double wait_dt = std::min(remaining, kSimStepSec);
                    world_.step_microwave_only(wait_dt);
                    // The game shows him shocked as soon as it finds the catch, wave or not.
                    world_.mappy().set_pose_override(9);
                    bool waiting = world_.microwave_busy();
                    if (wave_was_out && !sign_was_out && !waiting) {
                        // A wave with no score sign: the game sees it gone a step
                        // later and yields once more before it stops its tasks, so the end
                        // sequence starts two steps on and the tasks run two steps into it.
                        death_wave_wait_steps_ = 2;
                    }
                    if (death_wave_wait_steps_ > 0 && !waiting) {
                        waiting = true;
                        if (--death_wave_wait_steps_ == 0) {
                            death_tasks_steps_ = 2;  // the first two steps of the end sequence
                        }
                    }
                    if (waiting) {
                        remaining -= wait_dt;
                        // The 1UP label blinks on through the wait (as after a round clear).
                        play_elapsed_sec_ += wait_dt;
                        world_.hud().show_1up_label = one_up_blink_on(play_elapsed_sec_ + blink_base_sec_);
                        break;
                    }
                    // The end sequence goes on in the step the score sign ends.
                }
                double step_dt = std::min(remaining, std::max(0.0, kDeathTotalSec - phase_sec_));
                if (!death_sfx_played_ && phase_sec_ + kTimeEpsilon < kDeathFreezeSec) {
                    step_dt = std::min(step_dt, kDeathFreezeSec - phase_sec_);
                }
                if (!death_life_taken_ && phase_sec_ + kTimeEpsilon < kDeathLifeTakenSec) {
                    step_dt = std::min(step_dt, kDeathLifeTakenSec - phase_sec_);
                }
                const bool last_life = !death_life_taken_ && world_.hud().reserve_lives <= 0;
                if (last_life) {
                    step_dt = std::min(step_dt, std::max(0.0, kDeathGameOverSec - phase_sec_));
                }
                phase_sec_ += step_dt;
                remaining -= step_dt;
                world_.hud().show_1up_label = true;

                if (!death_sfx_played_ && phase_sec_ + kTimeEpsilon >= kDeathFreezeSec) {
                    death_sfx_played_ = true;
                    world_.set_mappy_only_sprites(true);
                    world_.queue_sfx("sfx_death");
                }
                update_caught_pose();

                if (!death_life_taken_ && phase_sec_ + kTimeEpsilon >= kDeathLifeTakenSec) {
                    HudState& hud = world_.hud();
                    if (hud.reserve_lives > 0) {
                        --hud.reserve_lives;
                        hud.stale_badges = -1;
                        death_life_taken_ = true;
                    }
                }
                if (last_life && phase_sec_ + kTimeEpsilon >= kDeathGameOverSec) {
                    phase_ = Phase::GameOver;
                    phase_sec_ = 0.0;
                    queue_sfx_after(2, "bgm_game_over");
                } else if (phase_sec_ + kTimeEpsilon >= kDeathTotalSec) {
                    if (death_life_taken_) {
                        is_respawn_ = true;
                        phase_ = Phase::RespawnReady;
                        phase_sec_ = 0.0;
                    } else {
                        phase_ = Phase::GameOver;
                        phase_sec_ = 0.0;
                        queue_sfx_after(2, "bgm_game_over");
                    }
                }
                break;
            }

            case Phase::RoundClear: {
                if (phase_sec_ <= kTimeEpsilon && world_.microwave_busy()) {
                    const double wait_dt = std::min(remaining, kSimStepSec);
                    world_.step_microwave_only(wait_dt);
                    if (world_.microwave_busy()) {
                        remaining -= wait_dt;
                        play_elapsed_sec_ += wait_dt;  // the 1UP label blinks on
                        break;
                    }
                    // The clear goes on in the step the score sign ends.
                }
                const double clear_total_sec = bonus_round_next() ? kClearBonusTotalSec : kClearTotalSec;
                double step_dt = std::min(remaining, std::max(0.0, clear_total_sec - phase_sec_));
                if (!clear_cats_hidden_ && phase_sec_ + kTimeEpsilon < kClearHideCatsSec) {
                    step_dt = std::min(step_dt, kClearHideCatsSec - phase_sec_);
                } else if (!clear_fanfare_played_ && phase_sec_ + kTimeEpsilon < kClearFanfareSec) {
                    step_dt = std::min(step_dt, kClearFanfareSec - phase_sec_);
                }
                if (phase_sec_ <= kTimeEpsilon && step_dt > kTimeEpsilon && !clear_parked_) {
                    // The cats and active item popups finish the clearing step before freezing.
                    world_.catch_up_shown();
                    world_.step_item_popups_only(kSimStepSec);
                }
                phase_sec_ += step_dt;
                remaining -= step_dt;
                // The 1UP label keeps blinking while the house waits.
                play_elapsed_sec_ += step_dt;

                if (!clear_cats_hidden_ && phase_sec_ + kTimeEpsilon >= kClearHideCatsSec) {
                    clear_cats_hidden_ = true;
                    world_.set_mappy_only_sprites(true);
                }
                if (!clear_fanfare_played_ && phase_sec_ + kTimeEpsilon >= kClearFanfareSec) {
                    clear_fanfare_played_ = true;
                    queue_sfx_after(1, "bgm_round_clear");
                }
                if (phase_sec_ + kTimeEpsilon >= clear_total_sec) {
                    HudState& hud = world_.hud();
                    if (test_clear_round_ > 0) {
                        hud.round_number = test_clear_round_;
                        test_clear_round_ = 0;
                    }
                    ++hud.round_number;
                    if (is_bonus_round(hud.round_number)) {
                        phase_ = Phase::BonusRound;
                        phase_sec_ = 0.0;
                        bonus_scene_.start_bonus(hud.round_number,
                                                 hud.score_1up,
                                                 hud.high_score,
                                                 hud.credits,
                                                 hud.reserve_lives,
                                                 hud.bonus_lives_given);
                    } else {
                        is_respawn_ = false;
                        round_from_clear_ = true;
                        phase_ = Phase::RespawnReady;
                        phase_sec_ = 0.0;
                    }
                }
                break;
            }

            case Phase::BonusRound: {
                bonus_scene_.set_player_controls(PlayerInput{live_move_x_, false});
                const double rem = bonus_scene_.advance(remaining);
                remaining = rem;
                if (bonus_scene_.is_finished()) {
                    HudState& hud = world_.hud();
                    hud.score_1up = bonus_scene_.score_1up();
                    hud.high_score = bonus_scene_.high_score();
                    hud.credits = bonus_scene_.credits();
                    hud.reserve_lives = bonus_scene_.reserve_lives();
                    hud.bonus_lives_given = bonus_scene_.bonus_lives_given();
                    hud.round_number = bonus_scene_.round_number() + 1;
                    is_respawn_ = false;
                    round_from_clear_ = false;
                    round_from_bonus_ = true;
                    // The 1UP label keeps the bonus round's blink (on for 16 steps from its 3rd step).
                    play_elapsed_sec_ = bonus_scene_.elapsed_sec() + 14.0 * kSimStepSec;
                    blink_base_sec_ = 0.0;
                    phase_ = Phase::RespawnReady;
                    phase_sec_ = 0.0;
                }
                break;
            }

            case Phase::GameOver: {
                const bool credit_next = !name_entry_due() && world_.hud().credits > 0;
                const double total_sec = name_entry_due()
                    ? kGameOverEntrySec
                    : (credit_next ? kGameOverCreditEndSec : kGameOverTotalSec);
                const double step_dt =
                    std::min({remaining, kSimStepSec, std::max(0.0, total_sec - phase_sec_)});
                const int g = static_cast<int>(std::floor(phase_sec_ / kSimStepSec + 1e-6));
                if (g >= kGameOverCatsStep && g < kGameOverClearStep) {
                    world_.step_game_over(step_dt);
                }
                phase_sec_ += step_dt;
                remaining -= step_dt;
                if (phase_sec_ + kTimeEpsilon >= total_sec) {
                    finished_ = true;
                }
                break;
            }
        }
    }

    if (phase_ == Phase::FirstRoundEntry && story_entry_ && entry_stage_ != EntryStage::Black) {
        // After the story the 1UP label blinks from the house on, and play keeps that rhythm.
        const double t = story_clock_sec_ - kStoryBlinkLagSec;
        world_.hud().show_1up_label =
            t < 0.0 || (static_cast<int>(std::floor(t / kBlink1UpIntervalSec + 1e-6)) & 1) != 0;
    } else if ((phase_ == Phase::ActivePlay || phase_ == Phase::RoundClear
                || ((phase_ == Phase::RespawnReady || phase_ == Phase::RespawnPrePlay)
                    && (round_from_clear_ || round_from_bonus_))) && !demo_) {
        // The label shows the time after this step.
        world_.hud().show_1up_label = one_up_blink_on(play_elapsed_sec_ + blink_base_sec_);
    }

    return finished_ ? std::max(0.0, remaining) : 0.0;
}

void PlayScene::drain_sfx(std::vector<std::string>& out) {
    world_.drain_sfx(out);
    bonus_scene_.drain_sfx(out);
}

const char* PlayScene::phase_name() const {
    if (phase_ == Phase::BonusRound) {
        return bonus_scene_.phase_name();
    }
    switch (phase_) {
        case Phase::DemoEntry: return "demo_entry";
        case Phase::FirstRoundEntry: return "first_round_entry";
        case Phase::RespawnReady: return "respawn_ready";
        case Phase::RespawnPrePlay: return "respawn_pre_play";
        case Phase::ActivePlay: return "active_play";
        case Phase::CaughtAndDeath: return "caught_and_death";
        case Phase::RoundClear: return "round_clear";
        case Phase::BonusRound: return "bonus_round";
        case Phase::GameOver: return "game_over";
    }
    return "unknown";
}

void PlayScene::collect_draw_commands(FrameDrawList& out) const {
    out.clear();

    if (phase_ == Phase::BonusRound) {
        bonus_scene_.collect_draw_commands(out);
        return;
    }

    if (phase_ == Phase::DemoEntry) {
        const int k = static_cast<int>(std::floor(phase_sec_ / kSimStepSec + 1e-6));
        if (k == 0) {
            // The how-to's last picture stays a step: its logo and Mappy over the cleared house.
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
        if (k < kDemoHouseStep) {
            emit_hud(out, HudState{});
            if (k == kDemoHouseStep - 1) {
                // The game is building the house: the roof, the top floor row and the next one
                // from a column on.
                FrameDrawList house;
                world_.emit_draw(house, false, HouseBuild{2, kDemoBuildRowFromWx, false});
                out.bg_images.insert(out.bg_images.end(), house.bg_images.begin(), house.bg_images.end());
                out.fg_images.insert(out.fg_images.end(), house.fg_images.begin(), house.fg_images.end());
            }
            return;
        }
    }

    if (phase_ == Phase::FirstRoundEntry && entry_stage_ == EntryStage::Black) {
        emit_hud(out, world_.hud());
        // The game is building the house at the left scroll stop: the roof and the top floor
        // row from a column on.
        FrameDrawList house;
        world_.emit_draw(house, false, HouseBuild{1, kFirstBuildRowFromWx, false, kRebuildScrollPx});
        out.bg_images.insert(out.bg_images.end(), house.bg_images.begin(), house.bg_images.end());
        out.fg_images.insert(out.fg_images.end(), house.fg_images.begin(), house.fg_images.end());
        return;
    }

    if (phase_ == Phase::RoundClear && bonus_round_next()) {
        const int k = static_cast<int>(std::floor(phase_sec_ / kSimStepSec + 1e-6));
        if (k >= kClearBonusBlankStep) {
            HudState hud = world_.hud();
            hud.show_1up_label = one_up_blink_on(play_elapsed_sec_ + blink_base_sec_);
            emit_hud(out, hud);
            if (k == kClearBonusBlankStep) {
                world_.mappy().emit_draw(out, world_.camera());
            }
            return;
        }
    }

    if (phase_ == Phase::RespawnReady) {
        emit_hud(out, world_.hud());
        if (is_respawn_) {
            if (phase_sec_ + kTimeEpsilon < kSimStepSec) {
                // The house goes dark a step before Mappy does; its left edge stays for this step.
                FrameDrawList house;
                world_.emit_draw(house, false);
                for (ImageDrawCmd& img : house.bg_images) {
                    if (img.image != "house/beam") {
                        out.bg_images.push_back(std::move(img));
                    }
                }
                out.bg_doors = std::move(house.bg_doors);
                const double edge_px = kClearWipeEdgePx - (world_.camera().scroll_px() - 1.0);
                const int scene_step = static_cast<int>(std::floor(scene_clock_sec_ / kSimStepSec + kTimeEpsilon));
                // The first column is intact. On alternating steps the next column remains only
                // in its two ground rows; on the others that column is already clear too.
                const bool ground_rows_remain = (scene_step & 1) == 0;
                const double first_column_right_px = edge_px - 9.0;
                for (TrampolineDrawCmd tr : house.bg_trampolines) {
                    const double left_px = tr.rel_x * kRefW;
                    double right_px = std::min(left_px + tr.rel_w * kRefW, edge_px - 1.0);
                    if (tr.rel_y * kRefH < 256.0 || !ground_rows_remain) {
                        right_px = std::min(right_px, first_column_right_px);
                    }
                    if (right_px > left_px) {
                        tr.rel_w = (right_px - left_px) / kRefW;
                        out.bg_trampolines.push_back(tr);
                    }
                }
                out.bg_texts = std::move(house.bg_texts);
                for (ImageDrawCmd roof : house.fg_images) {
                    roof.frame_w = 8;
                    roof.frame_index = 0;
                    if (roof.rel_x * kRefW + 8.0 > 0.0) {
                        out.fg_images.push_back(std::move(roof));
                    }
                }
                if (edge_px <= 0.0) {
                    out.bg_images.clear();
                    out.bg_doors.clear();
                    out.bg_trampolines.clear();
                    out.bg_texts.clear();
                    out.bg_clip_w = 0;
                } else {
                    out.bg_clip_w = static_cast<int>(std::ceil(edge_px));
                }
                world_.mappy().emit_draw(out, world_.camera());
            }
            if (phase_sec_ + kTimeEpsilon >= kReadyBlankSec) {
                put_stage_text(out.fg_texts, 7, 13, colors::kGreen, "PLAYER 1  READY!");
            }
            if (phase_sec_ + kTimeEpsilon >= kReadyOnlySec) {
                put_stage_text(out.fg_texts, 11, 17, colors::kCream,
                               "ROUND " + std::to_string(world_.hud().round_number));
            }
        } else {
            const int k = static_cast<int>(std::floor(phase_sec_ / kSimStepSec + 1e-6));
            if (round_from_clear_ && k <= kClearWipeStep) {
                // The cleared house shows the new round's flags, then is wiped but for its first two
                // tile columns (the house's own, so they show only with the view at its left end).
                if (k < kClearWipeStep) {
                    world_.emit_draw(out, true);
                    return;
                }
                FrameDrawList house;
                world_.emit_draw(house, false);
                // (kClearWipeEdgePx is where the wipe ends on the screen with the view at its left end, 1 px.)
                const double edge_px = kClearWipeEdgePx - (world_.camera().scroll_px() - 1.0);
                if (edge_px > 0.0) {
                    // The floor beams start past the outer wall and are already wiped on this step.
                    for (ImageDrawCmd& img : house.bg_images) {
                        if (img.image != "house/beam") {
                            out.bg_images.push_back(std::move(img));
                        }
                    }
                    out.bg_doors = std::move(house.bg_doors);
                }
                // A trampoline cut at the wipe ends one pixel short of it.
                for (TrampolineDrawCmd tr : house.bg_trampolines) {
                    const double left_px = tr.rel_x * kRefW;
                    const double right_px = std::min(left_px + tr.rel_w * kRefW, edge_px - 1.0);
                    if (right_px > left_px) {
                        tr.rel_w = (right_px - left_px) / kRefW;
                        out.bg_trampolines.push_back(tr);
                    }
                }
                out.bg_texts = std::move(house.bg_texts);
                // Of the roof only its first column of tiles is left.
                for (ImageDrawCmd roof : house.fg_images) {
                    roof.frame_w = 8;
                    roof.frame_index = 0;
                    if (roof.rel_x * kRefW + 8.0 > 0.0) {
                        out.fg_images.push_back(std::move(roof));
                    }
                }
                out.sprites = std::move(house.sprites);
                out.bg_clip_w = std::max(1, static_cast<int>(std::ceil(edge_px)));
                return;
            }
            if (!round_from_clear_ || k >= kClearCardStep) {
                put_stage_text(out.fg_texts, 11, 17, colors::kCream,
                               "ROUND " + std::to_string(world_.hud().round_number));
            }
        }
        return;
    }

    if (phase_ == Phase::RespawnPrePlay && phase_sec_ + kTimeEpsilon < kRespawnHouseSec) {
        emit_hud(out, world_.hud());
        // The game is building the house again: of the roof only its top row is drawn yet, from
        // a column on to its right end, and the view is still where the card left it. A roof with
        // a row above it (the twin roof's tower tips) has that row drawn whole already.
        if (!world_.layout().roof_top_image.empty()) {
            ImageDrawCmd top;
            top.image = world_.layout().roof_top_image;
            top.rel_x = -kRebuildScrollPx / kRefW;
            top.rel_y = (world_.layout().roof_uy - 8.0) / kRefH;
            out.bg_images.push_back(std::move(top));
        }
        for (int col = kRebuildRoofFromCol; col < kHouseCols; ++col) {
            const double sx = col * 8.0 - kRebuildScrollPx;
            if (sx >= kRefW) {
                break;
            }
            ImageDrawCmd roof;
            roof.image = world_.layout().roof_image;
            roof.frame_w = 8;
            roof.frame_index = col;
            roof.src_h = 8;
            roof.rel_x = sx / kRefW;
            roof.rel_y = world_.layout().roof_uy / kRefH;
            roof.rel_w = 8.0 / kRefW;
            roof.rel_h = 8.0 / kRefH;
            out.bg_images.push_back(std::move(roof));
        }
        return;
    }

    if (phase_ == Phase::GameOver) {
        const int g = static_cast<int>(std::floor(phase_sec_ / kSimStepSec + 1e-6));
        if (g >= kGameOverCreditStep && world_.hud().credits == 0) {
            HudState hud = world_.hud();
            hud.show_lives = false;
            hud.round_number = 0;
            emit_hud(out, hud);
            return;
        }
        emit_hud(out, world_.hud());
        if (g <= 0) {
            world_.mappy().emit_draw(out, world_.camera());
            return;
        }
        if (g > kGameOverClearStep) {
            return;
        }
        if (g == kGameOverClearStep) {
            // The text is cleared, but the cats (stopped now) show for this frame still: their
            // pictures go a frame after the screen.
            Camera view = world_.camera();
            view.lock_unclamped(view.scroll_px() - kGameOverViewShiftPx);
            world_.emit_cats(out, view);
            return;
        }
        const double shift = (g >= kGameOverViewStep) ? 0.0 : -kGameOverViewShiftPx;
        out.fg_texts.push_back(TextDrawCmd{"PLAYER 1", (kGameOverTextX + shift) / kRefW, 16.0 / kGridRows, colors::kGreen});
        out.fg_texts.push_back(TextDrawCmd{"GAME OVER", (kGameOverTextX + shift) / kRefW, 18.0 / kGridRows, colors::kGreen});
        if (g < kGameOverViewStep) {
            return;
        }
        Camera view = world_.camera();
        view.lock_unclamped(view.scroll_px() - kGameOverViewShiftPx);
        world_.emit_cats(out, view);
        return;
    }

    if (demo_ && phase_ == Phase::CaughtAndDeath && caught_step() >= kDemoClearStep) {
        FrameDrawList last;
        world_.emit_draw(last, true);
        out.sprites = std::move(last.sprites);
        emit_hud(out, world_.hud());
        return;
    }

    HouseBuild build;
    if (phase_ == Phase::RespawnPrePlay && phase_sec_ + kTimeEpsilon < 2.0 * kRespawnHouseSec) {
        // A step later the roof and all floor rows but the last are drawn: no walls yet.
        build.floor_rows = -2;
        build.rest = false;
    }
    world_.emit_draw(out, true, build);
    if (demo_ && demo_game_over_shown_) {
        const bool spinning = phase_ == Phase::CaughtAndDeath
            && static_cast<int>(std::floor(phase_sec_ / kSimStepSec + 1e-6)) >= death_shock_step_;
        if (!spinning) {
            ImageDrawCmd go;
            go.image = "ui/game_over";
            go.rel_x = kDemoGameOverX / kRefW;
            go.rel_y = kDemoGameOverY / kRefH;
            out.sprites.push_back(std::move(go));
        }
    }
    // The banner is first drawn the step after the house stops.
    if (phase_ == Phase::ActivePlay && hurry_stage_ == 1 && hurry_banner_sec_ > kTimeEpsilon) {
        const double sx = world_.camera().world_to_screen_x(hurry_banner_wx_);
        if (sx + 32.0 > 0.0 && sx < kRefW) {
            ImageDrawCmd hurry;
            hurry.image = "ui/hurry";
            hurry.frame_index =
                // Its colours change a step after each fourth step of its flight (a step behind
                // the flight, counted here a whole cycle of three colours less one step ahead).
                static_cast<int>(std::floor((hurry_banner_sec_ + 3.0 * kHurryBannerAnimStepSec - kSimStepSec)
                                            / kHurryBannerAnimStepSec + 1e-6)) % 3;
            hurry.frame_w = 32;
            hurry.rel_x = sx / kRefW;
            hurry.rel_y = Camera::to_rel_y(hurry_banner_uy_);
            out.sprites.push_back(std::move(hurry));
        }
    }
    if (show_question_mark_) {
        put_grid_text(out.fg_texts, 25, 30, colors::kCream, "?");
        // It sits on the mansion, so it moves with the view's last step.
        out.fg_texts.back().rel_x -= (world_.camera().scroll_px() - 232.0) / kRefW;
    }
}

}  // namespace mappy
