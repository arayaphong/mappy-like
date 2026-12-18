#include "world/mansion_world.hpp"

#include "core/constants.hpp"

#include <algorithm>
#include <cmath>

namespace mappy {

namespace {
// A cat knocked by a door that Mappy pushed and that is still moving.
constexpr int kDoorKnockPoints = 50;
constexpr int kGoroSurprisePoints = 1000;
// A falling bell stuns a cat: Goro is worth 1000, a Meowky 300; the sign shows 30 steps.
constexpr int kGoroBellPoints = 1000;
constexpr int kMeowkyBellPoints = 300;
constexpr int kStunSignSteps = 30;
constexpr double kStunSignOffset = 16.0;
constexpr double kStunSignSideWx = 129.0;
constexpr int kMeowkyTrapPoints = 300;
// Mappy lands on a trampoline: 10 points (states.yaml mappy.state 5 -> 6, the score table entry for it).
constexpr int kTrampolineLandPoints = 10;
constexpr double kTrapDropPx = 32.0;   // a trap floor drops a walker onto the floor under it

// The tile column under a walker's front foot (8 px columns from the world's left edge).
// The foot is ahead of the actor's x by an amount that depends on the way it walks.
int foot_column(double x, int dir, double right_foot, double left_foot) {
    return static_cast<int>(std::floor((x + (dir > 0 ? right_foot : left_foot)) / 8.0));
}
// Front-foot offsets from each actor's world x.
constexpr double kMappyFootRight = 4.0;
constexpr double kMappyFootLeft = 13.0;
constexpr double kCatFootRight = 2.0;
constexpr double kCatFootLeft = 11.0;
constexpr double kCoinFootRight = 3.0;
constexpr double kCoinFootLeft = 12.0;
}  // namespace

void MansionWorld::load(const MansionLayout& layout) {
    layout_ = layout;
    difficulty_ = make_round_difficulty(1);
    camera_.reset(layout_.max_scroll_px);
    mappy_.reset();
    cats_.clear();
    gosenzo_.reset();
    doors_.clear();
    trampolines_.clear();
    microwave_.reset();
    hud_ = HudState{};
    rng_.seed(0x4D415050u);
    mappy_caught_ = false;
    catch_trap_tail_pending_ = false;
    catch_grace_steps_ = 0;
    catch_recheck_ = false;
    mappy_only_sprites_ = false;
    entry_doorway_open_ = false;
    frozen_ = false;
    mappy_moves_while_frozen_ = false;
    mappy_holds_one_step_ = false;
    pending_sfx_.clear();

    for (const DoorDef& d : layout_.doors) {
        doors_.emplace_back(d.wx, d.uy, d.is_power, d.opens_right);
    }
    for (const TrampolineShaftDef& s : layout_.shafts) {
        trampolines_.emplace_back(s.tramp_wx, s.tramp_uy, s.tramp_w);
    }
    items_.load(layout_.items);
    bells_.clear();
    for (const BellDef& b : layout_.bells) {
        bells_.emplace_back(b);
    }
    stun_signs_.clear();
    bell_step_sec_ = 0.0;
    trap_floors_.clear();
    for (const TrapFloorDef& d : layout_.trap_floors) {
        trap_floors_.emplace_back(d);
    }
    trap_step_sec_ = 0.0;
}

void MansionWorld::reset_for_respawn() {
    camera_.reset(layout_.max_scroll_px);
    pending_cat_knock_bonus_ = 0;
    mappy_.reset();
    cats_.clear();
    gosenzo_.reset();
    // The game keeps its door table over a miss: a power door that fired stays a normal door
    // (states.yaml door.power is cleared when it fires).
    std::vector<bool> power_spent;
    for (const Door& door : doors_) {
        power_spent.push_back(door.power_spent());
    }
    doors_.clear();
    trampolines_.clear();
    microwave_.reset();
    apply_difficulty(difficulty_);
    mappy_caught_ = false;
    catch_trap_tail_pending_ = false;
    catch_grace_steps_ = 0;
    catch_recheck_ = false;
    mappy_only_sprites_ = false;
    entry_doorway_open_ = false;
    frozen_ = false;
    mappy_moves_while_frozen_ = false;
    mappy_holds_one_step_ = false;
    pending_sfx_.clear();

    for (std::size_t i = 0; i < layout_.doors.size(); ++i) {
        DoorDef& d = layout_.doors[i];
        if (d.is_power && i < power_spent.size() && power_spent[i]) {
            // The redrawn house gives it the plain notch in the beam above its hinge.
            d.is_power = false;
            const double hinge_wx = d.opens_right ? d.wx : (d.wx + 16.0);
            for (BeamSpan& b : layout_.beams) {
                auto it = std::find_if(b.power_notches.begin(), b.power_notches.end(),
                                       [&](double x) { return std::abs(x - hinge_wx) < 0.5; });
                if (std::abs(b.uy - (d.uy - 8.0)) < 0.5 && it != b.power_notches.end()) {
                    b.power_notches.erase(it);
                    b.notches.push_back(hinge_wx);
                    std::sort(b.notches.begin(), b.notches.end());
                }
            }
        }
        doors_.emplace_back(d.wx, d.uy, d.is_power, d.opens_right);
    }
    for (const TrampolineShaftDef& s : layout_.shafts) {
        trampolines_.emplace_back(s.tramp_wx, s.tramp_uy, s.tramp_w);
    }
    // A bell that fell stays gone for the rest of the round, and the trap floors keep their state.
    for (TrapFloor& tf : trap_floors_) {
        tf.redraw();
    }
    stun_signs_.clear();
    items_.clear_popups_for_respawn();
    items_.set_visible(true);
}

void MansionWorld::apply_difficulty(const RoundDifficulty& difficulty) {
    difficulty_ = difficulty;
    mappy_.set_speeds(difficulty_.mappy_walk_speed_px_per_sec,
                      difficulty_.mappy_shaft_speed_px_per_sec);
    microwave_.set_speed(difficulty_.microwave_speed_px_per_sec);
}

void MansionWorld::reset_trampolines() {
    for (Trampoline& tr : trampolines_) {
        tr.reset_round();
    }
}

void MansionWorld::spawn_hurry_reinforcements() {
    for (CatActor& cat : cats_) {
        if (!cat.is_goro()) {
            cat.boost_walk_speed(difficulty_.meowky_hurry_boost_px_per_sec);
        }
    }
    const double boosted_walk =
        difficulty_.meowky_walk_speed_px_per_sec + difficulty_.meowky_hurry_boost_px_per_sec;
    // Two more Meowkies wait above the chimney, one more wait tick each; they
    // take the next free slots, so neither is the first (chasing) slot.
    int next_slot = 0;
    for (const CatActor& cat : cats_) {
        if (!cat.is_goro()) {
            ++next_slot;
        }
    }
    for (int slot = 0; slot < 2; ++slot) {
        CatActor cat;
        cat.spawn_live(CatActor::Kind::Meowky, CatActor::AiRole::Roamer, 221.0, 16.0, -1, +1);
        cat.configure_tuning(boosted_walk,
                             difficulty_.meowky_shaft_speed_px_per_sec,
                             difficulty_.stun_and_hide_sec);
        cat.enter_chimney_wait(slot, false);
        cat.set_ai_slot(next_slot + slot);
        cats_.push_back(cat);
    }
}

void MansionWorld::spawn_gosenzo() {
    gosenzo_.spawn(220.0,
                   16.0,
                   difficulty_.gosenzo_walk_speed_px_per_sec,
                   difficulty_.gosenzo_shaft_speed_px_per_sec);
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

std::size_t MansionWorld::spawn_live_cat(CatActor::Kind kind,
                                         CatActor::AiRole role,
                                         double wx,
                                         double uy,
                                         int initial_hdir,
                                         int initial_vdir) {
    CatActor cat;
    cat.spawn_live(kind, role, wx, uy, initial_hdir, initial_vdir);
    if (kind == CatActor::Kind::Goro) {
        cat.configure_tuning(difficulty_.goro_walk_speed_px_per_sec,
                             difficulty_.goro_shaft_speed_px_per_sec,
                             difficulty_.stun_and_hide_sec);
    } else {
        cat.configure_tuning(difficulty_.meowky_walk_speed_px_per_sec,
                             difficulty_.meowky_shaft_speed_px_per_sec,
                             difficulty_.stun_and_hide_sec);
    }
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
    door.set_mappy_request();
    // Normal door slams immediately onto any nearby cat in the swing direction.
    // The game has no sound for a door (no sound command is written).
    if (!door.is_power()) {
        const int swing_dir = door.opens_right() ? 1 : -1;
        knock_cats_at_door(door, swing_dir);
        if (gosenzo_.is_active()) {
            const bool same_floor = std::abs(gosenzo_.uy() - (door.uy() + 8.0)) < 6.0;
            const bool in_swing = (swing_dir > 0)
                                ? (gosenzo_.wx() >= door.wx() - 4.0 && gosenzo_.wx() <= door.wx() + 24.0)
                                : (gosenzo_.wx() <= door.wx() + 28.0 && gosenzo_.wx() >= door.wx() - 16.0);
            if (same_floor && in_swing) {
                gosenzo_.on_door_slammed();
            }
        }
    }
}

void MansionWorld::press_door(std::size_t door_index) {
    if (door_index >= doors_.size()) {
        return;
    }
    for (Door& other : doors_) {
        other.set_last_mappy_press(false);
    }
    Door& door = doors_[door_index];
    door.set_last_mappy_press(true);
    if (door.is_closed()) {
        open_door(door_index);
        if (door.mappy_request_pending()) {
            door.take_last_beat();
        }
    } else if (door.is_open() && door.close()) {
        // Shutting knocks only the cats that walk into it (CatActor::step_live_physics).
        door.set_mappy_request();
        door.take_last_beat();
        int knocked = 0;
        for (CatActor& cat : cats_) {
            const int k = cat.knock_by_shut_press(door);
            if (k == 1) {
                ++knocked;
            } else if (k == 2) {
                ++pending_cat_knock_bonus_;
            }
        }
        add_door_knock_bonus(knocked);
    }
}

std::size_t MansionWorld::door_for_press(bool pressed_facing_right) const {
    // The nearest door in front of Mappy on the current floor whose hinge column is on the
    // screen, open or closed: a closed door opens, an open door closes, a swinging door
    // ignores the press. The game takes the screen's edges in whole columns, from the
    // column one pixel left of the view: looking left from that column, looking right up
    // to the column before the one 223 pixels on.
    const double edge = camera_.scroll_px() - 1.0;
    const double left_col = std::floor(edge / 8.0 + 1e-6) * 8.0;
    const double right_col = std::floor((edge + 223.0) / 8.0 + 1e-6) * 8.0 - 8.0;
    std::size_t best_idx = doors_.size();
    double best_hinge = 0.0;
    for (std::size_t i = 0; i < doors_.size(); ++i) {
        if (std::abs(doors_[i].floor_uy() - mappy_.uy()) >= 6.0) {
            continue;
        }
        const double h_wx = doors_[i].hinge_wx();
        if (pressed_facing_right ? h_wx > right_col + 1e-6 : h_wx < left_col - 1e-6) {
            continue;
        }
        if (!pressed_facing_right) {
            if (h_wx <= mappy_.wx() + 4.0 && (best_idx == doors_.size() || h_wx > best_hinge)) {
                best_idx = i;
                best_hinge = h_wx;
            }
        } else {
            if (h_wx >= mappy_.wx() + 10.0 && (best_idx == doors_.size() || h_wx < best_hinge)) {
                best_idx = i;
                best_hinge = h_wx;
            }
        }
    }
    return best_idx;
}

void MansionWorld::knock_cats_at_door(const Door& door, int swing_dir) {
    int knocked = 0;
    for (CatActor& cat : cats_) {
        if (!cat.is_active() || cat.is_swept()) {
            continue;
        }
        const bool same_floor = std::abs(cat.uy() - (door.uy() + 8.0)) < 6.0;
        // A live cat walking into the leaf against its swing is met by its own walk check.
        if (cat.is_live_ai() && cat.is_walking() && cat.move_dir() == -swing_dir) {
            continue;
        }
        const bool in_swing = (swing_dir > 0)
                            ? (cat.wx() >= door.wx() - 4.0 && cat.wx() <= door.wx() + 24.0)
                            : (cat.wx() <= door.wx() + 28.0 && cat.wx() >= door.wx() - 2.0);
        // A live cat that is already thrown or stunned is not hit again (the door check is the walk's).
        if (same_floor && in_swing && (cat.is_knockable() || !cat.is_live_ai())) {
            if (cat.is_knockable()) {
                ++knocked;
            }
            cat.hit_by_door(swing_dir);
        }
    }
    add_door_knock_bonus(knocked);
}

void MansionWorld::add_door_knock_bonus(int cats) {
    if (cats > 0) {
        award_points(kDoorKnockPoints * cats);
    }
}

void MansionWorld::award_points(int points) {
    if (add_score(hud_, points)) {
        pending_sfx_.emplace_back("sfx_extra_life");
    }
}

void MansionWorld::step_bells(double dt_sec, bool swing_only) {
    bell_step_sec_ += dt_sec;
    while (bell_step_sec_ + 1e-9 >= kSimStepSec) {
        bell_step_sec_ -= kSimStepSec;
        for (StunSign& sign : stun_signs_) {
            ++sign.age_steps;
        }
        stun_signs_.erase(std::remove_if(stun_signs_.begin(), stun_signs_.end(),
                                         [](const StunSign& s) { return s.age_steps > kStunSignSteps; }),
                          stun_signs_.end());
        for (Bell& bell : bells_) {
            // Before play starts Mappy cannot reach it: it only swings.
            bell.step(swing_only ? -1000.0 : mappy_.wx(), swing_only ? 1000.0 : mappy_.uy());
            if (swing_only || bell.state() != Bell::State::Falling) {
                continue;
            }
            // Goro is tested first, then the Meowkies.
            for (int pass = 0; pass < 2; ++pass) {
                for (CatActor& cat : cats_) {
                    if (cat.is_goro() != (pass == 0) || !bell.hits(cat.wx(), cat.uy()) || !cat.hit_by_bell()) {
                        continue;
                    }
                    StunSign sign;
                    sign.goro = cat.is_goro();
                    sign.wx = cat.wx() + ((cat.wx() <= kStunSignSideWx) ? kStunSignOffset : -kStunSignOffset);
                    sign.uy = cat.uy();
                    stun_signs_.push_back(sign);
                    if (hud_.score_enabled) {
                        award_points(sign.goro ? kGoroBellPoints : kMeowkyBellPoints);
                        pending_sfx_.emplace_back("sfx_door");
                    }
                }
            }
        }
    }
}

const TrapFloor* MansionWorld::trap_hole_at(int foot_col, double floor_uy) const {
    for (const TrapFloor& tf : trap_floors_) {
        if (tf.is_hole_at(foot_col, floor_uy)) {
            return &tf;
        }
    }
    return nullptr;
}

void MansionWorld::check_mappy_on_trap_floors() {
    if (trap_floors_.empty() || mappy_.walk_dir() == 0) {
        return;
    }
    const int col = foot_column(mappy_.wx(), mappy_.walk_dir(), kMappyFootRight, kMappyFootLeft);
    if (const TrapFloor* hole = trap_hole_at(col, mappy_.uy())) {
        mappy_.begin_trap_fall(std::min(layout_.bottom_floor_uy, hole->floor_uy() + kTrapDropPx));
        return;
    }
    // His foot on an armed floor's tile marks it; off them, a floor with both tiles marked opens.
    for (TrapFloor& tf : trap_floors_) {
        const int bit = tf.tile_bit(col, mappy_.uy());
        if (bit != 0) {
            tf.add_mark(bit);
            return;
        }
    }
    if (trap_floors_[0].marks() == 3) {
        trap_floors_[0].open();
    } else if (trap_floors_.size() > 1 && trap_floors_[1].marks() == 3) {
        trap_floors_[1].open();
    } else if (trap_floors_.size() > 1) {
        trap_floors_[1].clear_marks();  // only the second floor forgets a half walk
    }
}

void MansionWorld::check_walkers_on_trap_floors() {
    if (trap_floors_.empty()) {
        return;
    }
    for (CatActor& cat : cats_) {
        if (cat.is_walking()) {
            const int col = foot_column(cat.wx(), cat.move_dir(), kCatFootRight, kCatFootLeft);
            if (const TrapFloor* hole = trap_hole_at(col, cat.uy())) {
                cat.begin_trap_fall(std::min(layout_.bottom_floor_uy, hole->floor_uy() + kTrapDropPx));
            }
        }
        if (cat.take_trap_landing()) {
            // A Meowky landed under the trap: 300 points and its sign for a while.
            StunSign sign;
            sign.goro = false;
            sign.wx = cat.wx() + ((cat.wx() <= kStunSignSideWx) ? kStunSignOffset : -kStunSignOffset);
            sign.uy = cat.uy();
            sign.age_steps = 1;
            stun_signs_.push_back(sign);
            if (hud_.score_enabled) {
                award_points(kMeowkyTrapPoints);
                pending_sfx_.emplace_back("sfx_door");
            }
        }
    }
    if (gosenzo_.is_walking()) {
        const int col = foot_column(gosenzo_.wx(), gosenzo_.move_dir(), kCoinFootRight, kCoinFootLeft);
        if (const TrapFloor* hole = trap_hole_at(col, gosenzo_.uy())) {
            gosenzo_.begin_trap_fall(std::min(layout_.bottom_floor_uy, hole->floor_uy() + kTrapDropPx));
        }
    }
}

void MansionWorld::step_trap_floor_timers(double dt_sec) {
    if (trap_floors_.empty()) {
        return;
    }
    trap_step_sec_ += dt_sec;
    while (trap_step_sec_ + 1e-9 >= kSimStepSec) {
        trap_step_sec_ -= kSimStepSec;
        for (TrapFloor& tf : trap_floors_) {
            tf.step();
        }
    }
}

void MansionWorld::catch_up_shown() {
    for (CatActor& cat : cats_) {
        cat.capture_shown();
    }
    // The cats find Mappy a step ahead of the game, which still counts its trap floors once
    // and, after the cats in that frame, draws one more frame of every trampoline's bounce
    // (the first, for a cat that took it then).
    const bool catch_tail = catch_trap_tail_pending_;
    for (Trampoline& tr : trampolines_) {
        if (tr.capture_shown() || catch_tail) {
            tr.task_step();
        }
    }
    if (catch_trap_tail_pending_) {
        catch_trap_tail_pending_ = false;
        for (TrapFloor& tf : trap_floors_) {
            tf.step();
        }
    }
}

void MansionWorld::step_item_popups_only(double dt_sec) {
    items_.step(dt_sec, mappy_.wx(), mappy_.uy(), false, hud_, pending_sfx_);
    items_.step_badge_colour(dt_sec, camera_);
}

void MansionWorld::step_game_over(double dt_sec) {
    int door_knock_bonus = 0;
    int goro_surprise_bonus = 0;
    CatActor::LiveUpdateContext cat_ctx{
        layout_,
        doors_,
        trampolines_,
        items_.items(),
        rng_,
        mappy_.wx(),
        mappy_.uy(),
        mappy_.in_shaft_for_cats(),
        mappy_.shaft_lead_uy(dt_sec, layout_, trampolines_),
        mappy_caught_,
        door_knock_bonus,
        goro_surprise_bonus,
        mappy_.thrown_dir(),
        mappy_.thrown_lead_wx(),
        mappy_.wx(),
    };
    // The trampoline task is off: a cat's claim still takes the trampoline, whose frame then
    // stays where it is.
    for (Trampoline& tr : trampolines_) {
        tr.capture_shown();
    }
    for (CatActor& cat : cats_) {
        cat.capture_shown();
        cat.update_game_over(dt_sec, cat_ctx);
    }
}

void MansionWorld::emit_cats(FrameDrawList& out, const Camera& view) const {
    for (const CatActor& cat : cats_) {
        if (cat.is_goro()) {
            continue;  // Goro's task is stopped: his sprite is not drawn
        }
        cat.emit_draw(out, view);
    }
}

void MansionWorld::step(double dt_sec, const PlayerInput& input) {
    if (dt_sec <= 0.0) {
        return;
    }
    if (deferred_wave_points_ > 0) {
        award_points(deferred_wave_points_);
        deferred_wave_points_ = 0;
    }
    for (CatActor& cat : cats_) {
        cat.capture_shown();
    }
    for (Trampoline& tr : trampolines_) {
        tr.capture_shown();
    }

    const bool in_catch_grace = mappy_caught_ && catch_grace_steps_ > 0;
    if (in_catch_grace) {
        --catch_grace_steps_;
    }
    const bool halted = mappy_caught_ && !in_catch_grace;
    // With a wave still out when the catch is found, the game parks Goro and every cat before
    // they move again, so its last step moves only Mappy (who runs a step behind).

    // Power door flashing cycles independently of intro pause, halting on the catch step
    // (and on the step Mappy falls out through a torn trampoline).
    const auto step_door_flash = [&]() {
        if (!mappy_caught_ && !mappy_.fell_through()) {
            for (Door& door : doors_) {
                door.update_flash(dt_sec);
            }
        }
    };

    if (frozen_ && mappy_moves_while_frozen_ && !mappy_caught_) {
        // Mappy's step is the game's last one before the house stopped.
        mappy_moves_while_frozen_ = false;
        mappy_.update(dt_sec, input, layout_, doors_, trampolines_, pending_sfx_);
    }
    if (frozen_ || halted) {
        step_door_flash();
        if (frozen_ && !mappy_caught_) {
            step_bells(dt_sec, true);
            if (trampoline_task_on_) {
                for (Trampoline& tr : trampolines_) {
                    if (tr.task_step()) {
                        pending_sfx_.emplace_back("sfx_trampoline");
                    }
                }
            }
            follow_mappy();
        }
        return;
    }

    // The press reads the way Mappy faced before this step's turn.
    const bool pressed_facing_right = mappy_.facing_right();
    const double mappy_wx_before = mappy_.wx();
    const bool mappy_walked_on_floor = mappy_.is_on_floor();
    if (mappy_holds_one_step_) {
        mappy_holds_one_step_ = false;  // his step is the game's last one of the stop
    } else {
        mappy_.update(dt_sec, input, layout_, doors_, trampolines_, pending_sfx_);
    }
    if (mappy_.landed_on_trampoline()) {
        award_points(kTrampolineLandPoints);
    }
    check_mappy_on_trap_floors();
    // The game takes Mappy's press before the cats look for him: a press that throws him
    // (this step's, which he acts on below) meets a cat that reaches him as a thrown Mappy.
    int pressed_thrown_dir = 0;
    double pressed_thrown_wx = mappy_.wx();
    if (input.action_door && mappy_.is_visible() && mappy_.is_on_floor() && mappy_.thrown_dir() == 0) {
        const std::size_t idx = door_for_press(pressed_facing_right);
        if (idx < doors_.size()) {
            std::vector<Door> doors_after = doors_;
            Door& door = doors_after[idx];
            if (door.is_closed()) {
                if (door.open()) {
                    door.set_mappy_request();
                    if (door.mappy_request_pending()) {
                        door.take_last_beat();
                    }
                }
            } else if (door.is_open() && door.close()) {
                door.set_mappy_request();
                door.take_last_beat();
            }
            MappyActor mappy_after = mappy_;
            mappy_after.knock_after_door_press(doors_after);
            pressed_thrown_dir = mappy_after.thrown_dir();
            pressed_thrown_wx = mappy_after.wx();
        }
    }

    // A catch found by a cat last step, before Mappy's step of that moment was known (he runs
    // a step behind): now that it is, the game's check is made again. A press that throws him
    // comes first (the cat is thrown instead, below), and a Mappy who did not take the step
    // he was expected to may be out of its reach.
    if (in_catch_grace && catch_recheck_) {
        catch_recheck_ = false;
        const bool stands = pressed_thrown_dir == 0
            && std::floor(mappy_.uy() + 1e-6) == catch_cat_uy_
            && std::abs(catch_cat_wx_ - std::floor(mappy_.wx() + 1e-6)) <= 4.0;
        if (!stands) {
            mappy_caught_ = false;
            catch_grace_steps_ = 0;
            catch_trap_tail_pending_ = false;
        }
    }
    const bool caught_before_cats = mappy_caught_;
    // With a wave still out when the catch is found, the game parks Goro and every cat before
    // they move again.
    const bool cats_parked = mappy_caught_ && in_catch_grace && microwave_busy();
    step_door_flash();
    // Out through a broken trampoline it is a miss like being caught (states.yaml
    // trampoline.bounces any -> 0); the rest of the house still takes this step (Mappy runs a
    // step behind the game's).
    const bool fell_out = mappy_.fell_through();
    // The wave sees the playfield already scrolled by Mappy's walk this step.
    const MicrowaveBeam::StepResult mw_res = microwave_.update(dt_sec, scroll_after_mappy_px());

    int door_knock_bonus = 0;
    int goro_surprise_bonus = 0;
    CatActor::LiveUpdateContext cat_ctx{
        layout_,
        doors_,
        trampolines_,
        items_.items(),
        rng_,
        mappy_.wx(),
        mappy_.uy(),
        mappy_.in_shaft_for_cats(),
        mappy_.shaft_lead_uy(dt_sec, layout_, trampolines_),
        mappy_caught_,
        door_knock_bonus,
        goro_surprise_bonus,
        pressed_thrown_dir != 0 ? pressed_thrown_dir : mappy_.thrown_dir(),
        pressed_thrown_dir != 0 ? pressed_thrown_wx : mappy_.thrown_lead_wx(),
        (catch_grace_enabled_ && mappy_walked_on_floor && mappy_.is_on_floor())
            ? 2.0 * mappy_.wx() - mappy_wx_before : mappy_.wx(),
    };
    cat_ctx.mappy_took_rise_aim = mappy_.took_rise_aim_now();
    cat_ctx.demo_cat_script = demo_cat_script_;
    auto update_cat = [&](CatActor& cat) {
        if (cat.is_live_ai()) {
            cat.update_live(dt_sec, cat_ctx);
        } else {
            cat.update_scripted(dt_sec);
        }
    };
    for (CatActor& cat : cats_) {
        if (!cat.is_goro() && !cats_parked) {
            update_cat(cat);
        }
    }
    for (CatActor& cat : cats_) {
        if (cat.is_goro() && !cats_parked) {
            update_cat(cat);
        }
    }
    step_bells(dt_sec, false);
    // The cats run a step ahead of the game's: a cat's knock scores with the next step.
    add_door_knock_bonus(pending_cat_knock_bonus_);
    pending_cat_knock_bonus_ = door_knock_bonus;
    if (goro_surprise_bonus > 0) {
        award_points(kGoroSurprisePoints * goro_surprise_bonus);
    }
    gosenzo_.update(dt_sec,
                    layout_,
                    doors_,
                    trampolines_,
                    mappy_.wx(),
                    mappy_.uy(),
                    !mappy_.is_on_floor(),
                    mappy_caught_);
    if (!caught_before_cats && mappy_caught_ && catch_grace_enabled_) {
        catch_grace_steps_ = 1;
        catch_recheck_ = cat_ctx.caught_by_cat;
        catch_cat_wx_ = cat_ctx.caught_cat_wx;
        catch_cat_uy_ = cat_ctx.caught_cat_uy;
    }
    if (!caught_before_cats && mappy_caught_) {
        catch_trap_tail_pending_ = true;
    }
    check_walkers_on_trap_floors();
    step_trap_floor_timers(dt_sec);

    for (Trampoline& tr : trampolines_) {
        if (trampoline_task_on_) {
            if (tr.task_step()) {  // after every actor of the step
                pending_sfx_.emplace_back("sfx_trampoline");
            }
        }
    }

    // Mappy's press comes before the door work of the step, so the door can take this step's beat.
    if (input.action_door && mappy_.is_visible() && mappy_.is_on_floor()) {
        const std::size_t best_idx = door_for_press(pressed_facing_right);
        if (best_idx < doors_.size()) {
            press_door(best_idx);
            mappy_.knock_after_door_press(doors_);
        }
    }

    for (Door& door : doors_) {
        const Door::UpdateEvents ev = door.update(dt_sec);
        if (ev.fire_microwave) {
            const int wave_dir = door.opens_right() ? 1 : -1;
            const double wave_wx = door.opens_right() ? (door.wx() + 1.0) : door.wx();
            microwave_.fire(wave_wx, door.uy() - 8.0, wave_dir);
        }
        if (ev.microwave_sfx) {
            pending_sfx_.emplace_back("sfx_microwave");
        }
    }

    resolve_microwave(mw_res);

    items_.step(dt_sec, mappy_.wx(), mappy_.uy(), mappy_.is_on_floor(), hud_, pending_sfx_);
    items_.step_badge_colour(dt_sec, camera_);
    follow_mappy();
    if (fell_out) {
        mappy_caught_ = true;
    }
}

double MansionWorld::scroll_after_mappy_px() const {
    Camera next = camera_;
    if (mappy_.is_visible()) {
        next.follow(mappy_.wx());
    }
    return next.scroll_px();
}

void MansionWorld::follow_mappy() {
    if (mappy_.is_visible()) {
        camera_.follow(mappy_.wx());
    } else {
        camera_.forget_target();
    }
}

void MansionWorld::resolve_microwave(const MicrowaveBeam::StepResult& mw_res) {
    for (CatActor& cat : cats_) {
        if (cat.is_active() && !cat.is_swept() &&
            microwave_.hits_cat(cat.wx(), cat.uy(), camera_.scroll_px(), cat.is_live_ai())) {
            cat.sweep_by_microwave(microwave_.dir());
        }
    }
    if (mw_res.beam_finished) {
        // The beam's sound is held while it runs and cut when it ends.
        pending_sfx_.emplace_back("stop:sfx_microwave");
        int swept_count = 0;
        bool goro_swept = false;
        int slot_idx = 0;
        for (CatActor& cat : cats_) {
            if (cat.is_live_ai() && !cat.is_goro() && cat.is_wave_carried()) {
                ++swept_count;
                cat.enter_chimney_wait(slot_idx++);
            }
        }
        for (CatActor& cat : cats_) {
            if (cat.is_live_ai() && cat.is_goro() && cat.is_wave_carried()) {
                ++swept_count;
                goro_swept = true;
                cat.enter_chimney_wait(slot_idx++);
            }
        }
        if (swept_count > 0) {
            deferred_wave_points_ += microwave_.start_score_popup(swept_count, goro_swept, camera_.scroll_px());
        }
    }
}

void MansionWorld::step_microwave_only(double dt_sec) {
    if (dt_sec <= 0.0) {
        return;
    }
    if (deferred_wave_points_ > 0) {
        award_points(deferred_wave_points_);
        deferred_wave_points_ = 0;
    }
    const MicrowaveBeam::StepResult mw_res = microwave_.update(dt_sec, camera_.scroll_px());
    int door_knock_bonus = 0;
    int goro_surprise_bonus = 0;
    CatActor::LiveUpdateContext cat_ctx{
        layout_,
        doors_,
        trampolines_,
        items_.items(),
        rng_,
        mappy_.wx(),
        mappy_.uy(),
        mappy_.in_shaft_for_cats(),
        mappy_.shaft_lead_uy(dt_sec, layout_, trampolines_),
        mappy_caught_,
        door_knock_bonus,
        goro_surprise_bonus,
        mappy_.thrown_dir(),
        mappy_.thrown_lead_wx(),
    };
    // Every other cat is parked; the ones the wave carries keep moving with it, and the ones it
    // has put above the chimney keep waiting there.
    for (CatActor& cat : cats_) {
        if (cat.is_live_ai() && (cat.is_wave_carried() || cat.is_chimney_waiting())) {
            cat.capture_shown();
            cat.update_live(dt_sec, cat_ctx);
        }
    }
    resolve_microwave(mw_res);
    // The item scores and the pair badge go on (nothing more is picked up).
    items_.step(dt_sec, mappy_.wx(), mappy_.uy(), false, hud_, pending_sfx_);
    items_.step_badge_colour(dt_sec, camera_);
    // The trampolines' work goes on: a parked cat's bounce runs out under it.
    for (Trampoline& tr : trampolines_) {
        tr.capture_shown();
        if (trampoline_task_on_ && tr.task_step()) {
            pending_sfx_.emplace_back("sfx_trampoline");
        }
    }
}

void MansionWorld::emit_draw(FrameDrawList& out, bool include_hud, const HouseBuild& build) const {
    Camera cam = camera_;
    if (build.scroll_px >= 0.0) {
        cam.lock_unclamped(build.scroll_px);  // the game builds this part at another scroll
    }
    const double scroll_rel_x = cam.scroll_rel_x();

    auto emit_piece = [&](const std::string& image,
                          int frame_idx,
                          int frame_w,
                          double wx,
                          double uy,
                          double draw_w) {
        const double sx = cam.world_to_screen_x(wx);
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
    // While the game is still building the house (build), only what it has drawn is shown.
    const bool rest = build.rest;
    std::vector<double> row_uys;
    for (const BeamSpan& beam : layout_.beams) {
        if (std::none_of(row_uys.begin(), row_uys.end(), [&](double u) { return std::abs(u - beam.uy) < 0.5; })) {
            row_uys.push_back(beam.uy);
        }
    }
    std::sort(row_uys.begin(), row_uys.end());
    const int all_rows = static_cast<int>(row_uys.size());
    const int rows_drawn = (build.floor_rows < 0) ? std::max(0, all_rows + 1 + build.floor_rows)
                                                  : std::min(build.floor_rows, all_rows);
    // From which x a floor row at uy is drawn (the game draws a row from its right end); none: +inf.
    const auto row_from = [&](double uy) {
        for (int i = 0; i < rows_drawn; ++i) {
            if (std::abs(row_uys[static_cast<std::size_t>(i)] - uy) < 0.5) {
                return (i == rows_drawn - 1) ? build.row_from_wx : -1.0e9;
            }
        }
        return 1.0e9;
    };
    const auto plain_beam_trampoline = [&](std::size_t index) {
        return index < layout_.shafts.size() && layout_.shafts[index].plain_beam_during_build;
    };
    constexpr int kWallFoundationSrcY = 192;  // the wall picture's last two rows: the ground floor
    constexpr int kWallFoundationH = 16;
    // A wall piece of the top floor row (a plain wall where the picture has a joint) takes the
    // place of the picture's top tile: the joint is not drawn under it.
    const auto top_tile_replaced = [&](double wall_wx) {
        for (const TileOverlay& o : layout_.overlays) {
            if (!o.trampoline_post && o.frame >= 4 && o.frame <= 6 && std::abs(o.wx - wall_wx) < 0.5 &&
                std::abs(o.uy - layout_.walls_uy) < 0.5) {
                return true;
            }
        }
        return false;
    };
    constexpr int kWallTopH = 8;
    if (!layout_.walls_image.empty() && !rest) {
        // The wall joints at the ends of the top floor row come with that row; the walls after.
        for (const double wall_wx : {layout_.left_wall_wx, layout_.right_wall_wx}) {
            const double sx = cam.world_to_screen_x(wall_wx);
            if (sx + 8.0 <= 0.0 || sx >= kRefW || wall_wx < row_from(layout_.walls_uy)) {
                continue;
            }
            if (top_tile_replaced(wall_wx)) {
                for (const TileOverlay& o : layout_.overlays) {
                    if (!o.trampoline_post && o.frame >= 4 && o.frame <= 6 && std::abs(o.wx - wall_wx) < 0.5 &&
                        std::abs(o.uy - layout_.walls_uy) < 0.5) {
                        emit_piece(layout_.extra_tiles_image, o.frame, 8, o.wx, o.uy, 8.0);
                    }
                }
                continue;
            }
            ImageDrawCmd joint;
            joint.image = layout_.walls_image;
            joint.frame_index = (wall_wx == layout_.left_wall_wx) ? 0 : 1;
            joint.frame_w = 8;
            joint.src_h = 8;
            joint.rel_x = sx / kRefW;
            joint.rel_y = Camera::to_rel_y(layout_.walls_uy);
            joint.rel_w = 8.0 / kRefW;
            joint.rel_h = 8.0 / kRefH;
            out.bg_images.push_back(std::move(joint));
        }
    }
    if (!layout_.walls_image.empty() && rest) {
        const double lw_sx = cam.world_to_screen_x(layout_.left_wall_wx);
        if (top_tile_replaced(layout_.left_wall_wx) && lw_sx + 8.0 > 0.0 && lw_sx < kRefW) {
            ImageDrawCmd lwall;
            lwall.image = layout_.walls_image;
            lwall.frame_index = 0;
            lwall.frame_w = 8;
            lwall.src_y = kWallTopH;
            lwall.src_h = kWallFoundationSrcY + kWallFoundationH - kWallTopH;
            lwall.rel_x = lw_sx / kRefW;
            lwall.rel_y = Camera::to_rel_y(layout_.walls_uy + kWallTopH);
            lwall.rel_w = 8.0 / kRefW;
            lwall.rel_h = static_cast<double>(lwall.src_h) / kRefH;
            out.bg_images.push_back(std::move(lwall));
        } else {
            emit_piece(layout_.walls_image, 0, 8, layout_.left_wall_wx, layout_.walls_uy, 8.0);
        }
        const double rw_sx = cam.world_to_screen_x(layout_.right_wall_wx);
        if (rw_sx + 8.0 > 0.0 && rw_sx < kRefW) {
            ImageDrawCmd rwall;
            rwall.image = layout_.walls_image;
            rwall.frame_index = 1;
            rwall.frame_w = 8;
            const int top = top_tile_replaced(layout_.right_wall_wx) ? kWallTopH : 0;
            const int full_h = entry_doorway_open_ ? 168 : kWallFoundationSrcY + kWallFoundationH;
            if (entry_doorway_open_ || top > 0) {
                rwall.src_y = top;
                rwall.src_h = full_h - top;
                rwall.rel_h = static_cast<double>(full_h - top) / kRefH;
            }
            rwall.rel_x = rw_sx / kRefW;
            rwall.rel_y = Camera::to_rel_y(layout_.walls_uy + top);
            rwall.rel_w = 8.0 / kRefW;
            out.bg_images.push_back(std::move(rwall));
            if (entry_doorway_open_) {
                // The doorway opens the wall above the ground floor only: its foundation tile stays.
                ImageDrawCmd base;
                base.image = layout_.walls_image;
                base.frame_index = 1;
                base.frame_w = 8;
                base.src_y = kWallFoundationSrcY;
                base.src_h = kWallFoundationH;
                base.rel_x = rw_sx / kRefW;
                base.rel_y = Camera::to_rel_y(layout_.walls_uy + kWallFoundationSrcY);
                base.rel_w = 8.0 / kRefW;
                base.rel_h = static_cast<double>(kWallFoundationH) / kRefH;
                out.bg_images.push_back(std::move(base));
            }
        }
    }
    if (!layout_.beam_image.empty()) {
        for (const BeamSpan& beam : layout_.beams) {
            const double from = row_from(beam.uy);
            if (from > 1.0e8) {
                continue;
            }
            const double body_x0 = std::max(beam.x_left + (beam.has_left_cap ? 8.0 : 0.0), from);
            const double body_x1 = beam.x_right - (beam.has_right_cap ? 8.0 : 0.0);
            // An attic hatch takes the place of its beam tile: the body is not drawn under it.
            std::vector<double> hatches;
            for (const TileOverlay& o : layout_.overlays) {
                if (o.frame == 7 && !o.trampoline_post && std::abs(o.uy - beam.uy) < 0.5 &&
                    o.wx + 8.0 > body_x0 && o.wx < body_x1) {
                    hatches.push_back(o.wx);
                }
            }
            std::sort(hatches.begin(), hatches.end());
            double seg_x0 = body_x0;
            for (double hx : hatches) {
                if (hx > seg_x0) {
                    emit_piece(layout_.beam_image, 1, 8, seg_x0, beam.uy, hx - seg_x0);
                }
                seg_x0 = std::max(seg_x0, hx + 8.0);
            }
            if (body_x1 > seg_x0) {
                emit_piece(layout_.beam_image, 1, 8, seg_x0, beam.uy, body_x1 - seg_x0);
            }
            if (beam.has_left_cap && beam.x_left >= from) {
                emit_piece(layout_.beam_image, 0, 8, beam.x_left, beam.uy, 8.0);
            }
            if (beam.has_right_cap && beam.x_right - 8.0 >= from) {
                emit_piece(layout_.beam_image, 3, 8, beam.x_right - 8.0, beam.uy, 8.0);
            }
            for (double nx : beam.notches) {
                if (nx < from) {
                    continue;
                }
                emit_piece(layout_.beam_image, 2, 8, nx, beam.uy, 8.0);
            }
            for (double px : beam.power_notches) {
                if (px < from) {
                    continue;
                }
                // The door pass puts the power bracket over the plain notch.
                emit_piece(layout_.beam_image, rest ? 4 : 2, 8, px, beam.uy, 8.0);
            }
        }
    }
    if (!rest) {
        // A free-standing trampoline whose original map row was continuous floor is installed
        // after that floor: its place is still plain beam, without posts or a green line. Real
        // gaps in the original map stay open, and wall-mounted pictures retain their grouping.
        for (std::size_t i = 0; i < trampolines_.size(); ++i) {
            if (!plain_beam_trampoline(i)) {
                continue;
            }
            const Trampoline& tramp = trampolines_[i];
            const double floor_uy = tramp.uy() - 5.0;
            const double from = row_from(floor_uy);
            if (from > 1.0e8) {
                continue;
            }
            const double left = tramp.wx() - 6.0;
            const double right = left + 40.0;
            const double draw_left = std::max(left, from);
            if (right > draw_left) {
                emit_piece(layout_.beam_image, 1, 8, draw_left, floor_uy, right - draw_left);
            }
        }
    }
    if (!layout_.foundation_image.empty() && !layout_.foundation_caps_image.empty() && rest) {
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
    for (const TileOverlay& o : layout_.overlays) {
        if (!rest && o.trampoline_post) {
            bool plain_beam_post = false;
            for (std::size_t i = 0; i < trampolines_.size(); ++i) {
                const Trampoline& tramp = trampolines_[i];
                const double left_post = tramp.wx() - 6.0;
                const double right_post = left_post + 32.0;
                if (plain_beam_trampoline(i) && std::abs(o.uy - (tramp.uy() - 5.0)) < 0.5
                    && (std::abs(o.wx - left_post) < 0.5 || std::abs(o.wx - right_post) < 0.5)) {
                    plain_beam_post = true;
                    break;
                }
            }
            if (plain_beam_post) {
                continue;
            }
        }
        // Wall pieces and their trampoline posts normally come with the walls. A joint in a
        // middle floor that runs all the way to the wall comes with that floor row instead.
        const bool on_wall = std::abs(o.wx - layout_.left_wall_wx) < 0.5 || std::abs(o.wx - layout_.right_wall_wx) < 0.5;
        bool with_walls = o.trampoline_post ? on_wall : (o.frame >= 4 && o.frame <= 6);
        if (with_walls && !o.trampoline_post && on_wall && std::abs(o.uy - layout_.walls_uy) >= 0.5) {
            for (const BeamSpan& beam : layout_.beams) {
                const bool left_floor = std::abs(o.wx - layout_.left_wall_wx) < 0.5
                    && std::abs(beam.x_left - layout_.left_wall_wx) < 0.5;
                const bool right_floor = std::abs(o.wx - layout_.right_wall_wx) < 0.5
                    && std::abs(beam.x_right - layout_.right_wall_wx) < 0.5;
                if (std::abs(beam.uy - o.uy) < 0.5 && (left_floor || right_floor)) {
                    with_walls = false;
                    break;
                }
            }
        }
        if (!rest && (with_walls || o.wx < row_from(o.uy))) {
            continue;
        }
        emit_piece(layout_.extra_tiles_image, o.frame, 8, o.wx, o.uy, 8.0);
    }
    if (!layout_.roof_image.empty()) {
        ImageDrawCmd roof;
        roof.image = layout_.roof_image;
        roof.rel_x = -scroll_rel_x;
        roof.rel_y = Camera::to_rel_y(layout_.roof_uy);
        out.fg_images.push_back(std::move(roof));
    }
    if (!layout_.roof_top_image.empty()) {
        ImageDrawCmd top;
        top.image = layout_.roof_top_image;
        top.rel_x = -scroll_rel_x;
        top.rel_y = Camera::to_rel_y(layout_.roof_uy - 8.0);
        out.fg_images.push_back(std::move(top));
    }

    for (const TrapFloor& tf : trap_floors_) {
        if (!rest) {
            break;
        }
        tf.emit_draw(out, cam);
    }

    // 2. Doors & procedural trampolines in background layer.
    for (const Door& door : doors_) {
        if (!rest) {
            break;
        }
        door.emit_draw(out, cam);
    }
    for (const Trampoline& tramp : trampolines_) {
        if (!rest) {
            break;
        }
        tramp.emit_draw(out, cam);
    }

    // 3. Playfield sprites: behind-item cats -> items/popups -> Mappy -> normal cats -> Microwave beam.
    if (mappy_only_sprites_) {
        mappy_.emit_draw(out, cam);
    } else {
        for (const CatActor& cat : cats_) {
            if (cat.draws_behind_items()) {
                cat.emit_draw(out, cam);
            }
        }
        if (items_shown_) {
            items_.emit_draw(out, cam);
        }
        for (const CatActor& cat : cats_) {
            if (!cat.draws_behind_items() && cat.is_surprised()) {
                cat.emit_draw(out, cam);
            }
        }
        mappy_.emit_draw(out, cam);
        for (const CatActor& cat : cats_) {
            if (!cat.draws_behind_items() && !cat.is_surprised()) {
                cat.emit_draw(out, cam);
            }
        }
        gosenzo_.emit_draw(out, cam);
        microwave_.emit_draw(out, cam);
        // The bells come up with the items.
        for (const Bell& bell : bells_) {
            if (items_shown_) {
                bell.emit_draw(out, cam);
            }
        }
        for (const StunSign& sign : stun_signs_) {
            if (sign.age_steps < 1) {
                continue;
            }
            const double sx = cam.sprite_to_screen_x(sign.wx);
            if (sx + 16.0 <= 0.0 || sx >= kRefW) {
                continue;
            }
            ImageDrawCmd cmd;
            cmd.image = sign.goro ? "sprites/bell" : "sprites/item_scores";
            cmd.frame_index = 2;
            cmd.frame_w = 16;
            cmd.rel_x = sx / kRefW;
            cmd.rel_y = Camera::to_rel_y(sign.uy);
            out.sprites.push_back(std::move(cmd));
        }
    }

    // 4. Persistent score & credit HUD.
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
