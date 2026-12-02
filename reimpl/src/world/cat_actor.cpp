#include "world/cat_actor.hpp"

#include "core/arcade_constants.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdlib>

namespace mappy {

namespace {
// Continuous knockback deceleration offsets from initial impact (relative to impact anchor).
constexpr std::array<double, 15> kDoorKnockbackDx = {
    0.0, 1.0, 8.0, 12.0, 16.0, 20.0, 24.0, 28.0,
    30.0, 32.0, 34.0, 35.0, 36.0, 37.0, 38.0,
};

// Discrete ROM knockback cumulative offsets ($D146, 14 steps: 1..38 px).
constexpr std::array<int, 14> kArcadeDoorKnockbackDx = {
    1, 8, 12, 16, 20, 24, 28, 30, 32, 34, 35, 36, 37, 38,
};

struct Vec2i {
    int x;
    int y;
};

// HopOffLedge ($D0E6): 21 frames cumulative (dx, dy) from ledge onto shaft center.
constexpr std::array<Vec2i, 21> kArcadeHopArc = {{
    {1, 0},   {1, -1},  {1, -2},  {2, -3},  {2, -4},  {3, -5},  {4, -6},
    {5, -6},  {6, -7},  {7, -7},  {8, -7},  {9, -7},  {10, -7}, {11, -6},
    {12, -6}, {13, -5}, {14, -4}, {14, -3}, {15, -2}, {15, -1}, {15, 0},
}};

// BounceToFloor ($D111): 19 airborne frames after 1-frame floor-aim hold; frame 20 lands (+18, +3).
constexpr std::array<Vec2i, 19> kArcadeBounceArc = {{
    {1, -1},  {2, -2},  {3, -2},  {4, -3},  {5, -3},  {6, -4},  {7, -4},
    {8, -4},  {9, -4},  {10, -4}, {11, -4}, {12, -3}, {13, -3}, {14, -3},
    {15, -2}, {16, -1}, {16, 0},  {17, 1},  {17, 2},
}};

// CeilingBounce ($EAE0): 11 frames cumulative dy from ceiling trigger ram_y.
constexpr std::array<int, 11> kCeilingBounceDy = {
    -2, -3, -4, -5, -5, -5, -5, -4, -3, -2, 0,
};

// WallRebound ($D139): 5 frames cumulative (dx toward center, dy).
constexpr std::array<Vec2i, 5> kWallReboundArc = {{
    {1, 1}, {2, 1}, {3, 2}, {4, 3}, {5, 4},
}};

constexpr double kMicrowaveSweepFrames = 83.0;  // HowtoScene sweep duration
constexpr int kStunFrames = 0xB4;               // 180 decrements after final knockback step yield ($ED09)
constexpr int kBlinkFrames = 0x2D;              // 45 decrements after stun-end yield ($ED1C)
constexpr int kGoroItemHideFrames = 0x78;       // 120 frames ($C43F)
constexpr int kGoroFloorSitFrames = 256;        // DEC <$25 wraps 0x00 -> 256 frames ($E913)
constexpr int kChimneyRamX = 220;

const TrampolineShaftDef* find_floor_exit_shaft(const MansionLayout& layout,
                                                int ram_x,
                                                int dir,
                                                int& floor_ram_y_origin_check) {
    (void)floor_ram_y_origin_check;
    for (const TrampolineShaftDef& s : layout.shafts) {
        if (dir < 0 && s.has_right_floors) {
            const int ledge_ram_x = static_cast<int>(std::lround(s.right_ledge_wx)) + 1;
            if (ram_x <= ledge_ram_x) {
                return &s;
            }
        }
        if (dir > 0 && s.has_left_floors) {
            const int ledge_ram_x = static_cast<int>(std::lround(s.left_ledge_wx)) + 1;
            if (ram_x >= ledge_ram_x) {
                return &s;
            }
        }
    }
    return nullptr;
}

bool shaft_has_floor_on_side(const TrampolineShaftDef& sh, int dir) {
    return (dir < 0) ? sh.has_left_floors : sh.has_right_floors;
}

int goro_scan_items(int ram_x,
                    int ram_y,
                    const std::vector<ItemSystem::Instance>& items,
                    int& item_ram_x_out) {
    // $C537: scan items in slot order 0..9 on the exact same floor (ram_y == item_uy - 16).
    for (const ItemSystem::Instance& inst : items) {
        if (inst.collected) {
            continue;
        }
        const int item_ram_y = static_cast<int>(std::lround(inst.def.uy)) - 16;
        if (item_ram_y != ram_y) {
            continue;
        }
        const int item_ram_x = static_cast<int>(std::lround(inst.def.wx)) - 1;
        const int dx = ram_x - item_ram_x;
        if (dx >= -2 && dx <= 2) {
            item_ram_x_out = item_ram_x;
            return 2;
        }
        if (dx >= -16 && dx <= 16) {
            item_ram_x_out = item_ram_x;
            return 1;
        }
    }
    item_ram_x_out = 0;
    return 0;
}

}  // namespace

void CatActor::reset() {
    state_ = State::Inactive;
    wx_ = 0.0;
    uy_ = 240.0;
    facing_right_ = false;
    dir_ = -1;
    state_frames_ = 0.0;
    sweep_start_wx_ = 0.0;

    arcade_mode_ = false;
    meowky_idx_ = -1;
    arcade_state_ = 0;
    ram_x_fp_ = 0;
    ram_y_fp_ = 0;
    vx_fp_ = 224;
    vy_fp_ = 480;
    dir_byte_ = 0;
    saved_dir_23_ = 0;
    collision_flags_1b_ = 0;
    prev_1b_20_ = 0;
    target_ram_y_1f_ = 0;
    sp_ = 0;
    anim_counter_17_ = 0;
    behind_items_ = false;
    cat_blink_pal15_ = false;
    ai_mode_ = AiMode::MeowkyNormal;
    hide_timer_ = 0;
    sit_timer_ = 0;
    waiting_door_idx_ = -1;
    shaft_idx_ = 0;
    arc_origin_ram_x_ = 0;
    arc_origin_ram_y_ = 0;
    arc_dir_ = 1;
    arc_step_ = 0;
    dip_step_ = 0;
    dip_total_steps_ = 4;
    dip_triggered_tramp_ = false;
    dip_from_floor0_ = false;
    rise_aim_dir_ = 0;
    rise_exit_ready_ = false;
    catch_floor_ram_y_ = 224;
    ceil_base_ram_y_ = 0;
    wall_rebound_dir_ = 1;
    sub_phase_ = SubPhase::None;
    knock_dir_ = -1;
    knock_origin_ram_x_ = 0;
    knock_step_ = 0;
    stun_timer_ = 0;
    blink_timer_ = 0;
    wave_dir_ = 1;
    chimney_ticks_ = 0;
}

void CatActor::sync_world_pos() {
    wx_ = static_cast<double>(ram_x_fp_ >> 8) + 1.0;
    uy_ = static_cast<double>(ram_y_fp_ >> 8) + 16.0;
}

void CatActor::spawn(Kind kind, double wx, double uy, bool facing_right) {
    reset();
    kind_ = kind;
    state_ = State::Walk;
    wx_ = wx;
    uy_ = uy;
    facing_right_ = facing_right;
    dir_ = facing_right ? 1 : -1;
}

void CatActor::spawn_idle(Kind kind, double wx, double uy, bool facing_right) {
    spawn(kind, wx, uy, facing_right);
    state_ = State::Idle;
}

void CatActor::spawn_arcade(Kind kind,
                            int meowky_idx,
                            int ram_x,
                            int ram_y,
                            std::uint8_t initial_dir) {
    reset();
    arcade_mode_ = true;
    kind_ = kind;
    state_ = State::Walk;
    meowky_idx_ = meowky_idx;
    vx_fp_ = (kind == Kind::Goro) ? 256 : 224;
    vy_fp_ = (kind == Kind::Goro) ? 512 : 480;
    ram_x_fp_ = ram_x << 8;
    ram_y_fp_ = ram_y << 8;
    dir_byte_ = initial_dir;
    saved_dir_23_ = initial_dir;
    arcade_state_ = 0;
    sp_ = 0;
    facing_right_ = false;
    ai_mode_ = (kind == Kind::Goro) ? AiMode::GoroWalk : AiMode::MeowkyNormal;
    sync_world_pos();
}

void CatActor::step_arcade_ai(std::uint8_t lfsr_hi,
                              int mappy_ram_x,
                              int mappy_ram_y,
                              bool mappy_in_air,
                              const std::vector<ItemSystem::Instance>& items,
                              bool& mappy_caught_out) {
    if (!arcade_mode_ || state_ == State::Inactive || arcade_state_ >= 0x10) {
        return;
    }

    auto check_catch_mappy = [&]() {
        if (ram_y() != mappy_ram_y) {
            return;
        }
        // $C243/$C4B3: only active on floor walk (<=2) or knockback/bounce (>=0x0B)
        if (arcade_state_ > 2 && arcade_state_ < 0x0B) {
            return;
        }
        const int dx = ram_x() - mappy_ram_x;
        if (dx >= -4 && dx <= 4) {
            mappy_caught_out = true;
        }
    };

    if (kind_ == Kind::Meowky) {
        // $C1F4-$C219: handle $1B reset / transition trigger
        if (collision_flags_1b_ == 0xFF) {
            ai_mode_ = AiMode::MeowkyNormal;
            collision_flags_1b_ = 0;
            prev_1b_20_ = 0;
        } else if (collision_flags_1b_ != 0 && collision_flags_1b_ != prev_1b_20_) {
            prev_1b_20_ = collision_flags_1b_;
            if ((collision_flags_1b_ & 0x08) == 0) {
                ai_mode_ = AiMode::MeowkyWaitRise;
                // Notice $C2AA immediately runs on this frame ($C214 -> JSR $C2A0; BRA $C21C skips [$21,X]).
                if (arcade_state_ <= 2) {
                    check_catch_mappy();
                }
                return;
            }
            ai_mode_ = AiMode::MeowkyWaitCeilDip;
            return;
        }

        switch (ai_mode_) {
            case AiMode::MeowkyNormal: {
                if (arcade_state_ == 0) {
                    if (meowky_idx_ == 0) {
                        dir_byte_ = (mappy_ram_x < ram_x()) ? 0x08 : 0x02;
                    } else if (dir_byte_ == 0) {
                        const std::uint8_t mask = static_cast<std::uint8_t>(1u << meowky_idx_);
                        dir_byte_ = (lfsr_hi & mask) ? 0x08 : 0x02;
                    }
                    return;
                }
                if (arcade_state_ <= 2) {
                    check_catch_mappy();
                    return;
                }
                if (arcade_state_ == 7 && ram_y() <= mappy_ram_y) {
                    dir_byte_ = (mappy_ram_x < ram_x()) ? 0x08 : 0x02;
                }
                return;
            }

            case AiMode::MeowkyWaitRise: {
                if (arcade_state_ <= 2) {
                    check_catch_mappy();
                }
                if (arcade_state_ != 7) {
                    return;
                }
                // $C2B9-$C2C1: if Mappy is airborne/in a shaft (state 3..10), cancel floor target
                // and return to MeowkyNormal so Meowky rises to Mappy's height.
                if (mappy_in_air) {
                    collision_flags_1b_ = 0;
                    prev_1b_20_ = 0;
                    ai_mode_ = AiMode::MeowkyNormal;
                    return;
                }
                if (target_ram_y_1f_ <= 0x90) {
                    target_ram_y_1f_ += 0x20;
                } else {
                    target_ram_y_1f_ -= 0x20;
                }
                ai_mode_ = AiMode::MeowkyWaitTargetY;
                if (ram_y() <= target_ram_y_1f_) {
                    ai_mode_ = AiMode::MeowkyNormal;
                    dir_byte_ = (collision_flags_1b_ & 0x01) ? 0x08 : 0x02;
                }
                return;
            }

            case AiMode::MeowkyWaitTargetY:
                if (ram_y() <= target_ram_y_1f_) {
                    ai_mode_ = AiMode::MeowkyNormal;
                    dir_byte_ = (collision_flags_1b_ & 0x01) ? 0x08 : 0x02;
                }
                return;

            case AiMode::MeowkyWaitCeilDip:
                if (arcade_state_ == 6) {
                    ai_mode_ = AiMode::MeowkyWaitCeilRise;
                }
                return;

            case AiMode::MeowkyWaitCeilRise:
                if (arcade_state_ == 7) {
                    ai_mode_ = AiMode::MeowkyWaitCeilTarget;
                }
                return;

            case AiMode::MeowkyWaitCeilTarget:
                if (ram_y() <= target_ram_y_1f_) {
                    ai_mode_ = AiMode::MeowkyNormal;
                    dir_byte_ = (mappy_ram_x < ram_x()) ? 0x08 : 0x02;
                }
                return;

            default:
                return;
        }
    }

    // Goro AI ($C395-$C57A):
    if (collision_flags_1b_ == 0xFF) {
        ai_mode_ = AiMode::GoroWalk;
        collision_flags_1b_ = 0;
        prev_1b_20_ = 0;
        // $C3B1-$C3DC vertical patrol update (attracted on floor < 0x48 down, 0xE0 up)
        std::uint8_t vert = saved_dir_23_ & 0x05;
        if (ram_y() < 0x48) {
            vert = 0x04;
        } else if (ram_y() == 0xE0) {
            vert = 0x01;
        }
        saved_dir_23_ = vert | dir_byte_;
    } else if (collision_flags_1b_ != 0 && collision_flags_1b_ != prev_1b_20_) {
        prev_1b_20_ = collision_flags_1b_;
        ai_mode_ = AiMode::GoroWaitRise;
        return;
    }

    switch (ai_mode_) {
        case AiMode::GoroWalk: {
            if (arcade_state_ <= 2) {
                int item_x = 0;
                if (goro_scan_items(ram_x(), ram_y(), items, item_x) == 1) {
                    behind_items_ = true;
                    ai_mode_ = AiMode::GoroApproachItem;
                    return;
                }
                check_catch_mappy();
                return;
            }
            if (arcade_state_ == 7 && ram_y() <= target_ram_y_1f_) {
                dir_byte_ = saved_dir_23_ & 0x0A;
            }
            return;
        }

        case AiMode::GoroApproachItem: {
            int item_x = 0;
            if (goro_scan_items(ram_x(), ram_y(), items, item_x) == 2) {
                saved_dir_23_ = (saved_dir_23_ & 0x05) | (dir_byte_ & 0x0A);
                dir_byte_ = 0;
                ram_x_fp_ = item_x << 8;
                sync_world_pos();
                arcade_state_ = 0;
                sp_ = 8;  // 0x27 front sit
                facing_right_ = false;
                hide_timer_ = kGoroItemHideFrames;
                ai_mode_ = AiMode::GoroHiding;
                check_catch_mappy();
            }
            return;
        }

        case AiMode::GoroHiding: {
            check_catch_mappy();
            if (--hide_timer_ <= 0) {
                dir_byte_ = saved_dir_23_ & 0x0A;
                ai_mode_ = AiMode::GoroLeaveItem;
            }
            return;
        }

        case AiMode::GoroLeaveItem: {
            int item_x = 0;
            if (goro_scan_items(ram_x(), ram_y(), items, item_x) == 0) {
                behind_items_ = false;
                ai_mode_ = AiMode::GoroWalk;
                collision_flags_1b_ = 0;
                prev_1b_20_ = 0;
            }
            return;
        }

        case AiMode::GoroWaitRise: {
            if (arcade_state_ != 7) {
                return;
            }
            if ((collision_flags_1b_ & 0x32) != 0) {
                saved_dir_23_ ^= 0x0A;
            }
            ai_mode_ = AiMode::GoroChooseExit;
            int goal_y = target_ram_y_1f_;
            if ((collision_flags_1b_ & 0x08) != 0) {
                goal_y += 0x20;
            } else if ((saved_dir_23_ & 0x04) != 0) {
                goal_y = std::min(0xE0, goal_y + 0x20);
            } else {
                goal_y -= 0x20;
            }
            if (ram_y() <= goal_y) {
                dir_byte_ = saved_dir_23_ & 0x0A;
                ai_mode_ = AiMode::GoroWalk;
            }
            return;
        }

        case AiMode::GoroChooseExit: {
            int goal_y = target_ram_y_1f_;
            if ((collision_flags_1b_ & 0x08) != 0) {
                goal_y += 0x20;
            } else if ((saved_dir_23_ & 0x04) != 0) {
                goal_y = std::min(0xE0, goal_y + 0x20);
            } else {
                goal_y -= 0x20;
            }
            if (ram_y() <= goal_y) {
                dir_byte_ = saved_dir_23_ & 0x0A;
                ai_mode_ = AiMode::GoroWalk;
            }
            return;
        }

        default:
            return;
    }
}

void CatActor::start_door_knockback(int dir) {
    knock_dir_ = (dir >= 0) ? 1 : -1;
    arcade_state_ = (knock_dir_ < 0) ? 0x0B : 0x0C;
    facing_right_ = (knock_dir_ < 0);  // $EC6C: knock left sets flip=2, knock right sets flip=0
    dir_byte_ = (knock_dir_ < 0) ? 0x08 : 0x02;
    collision_flags_1b_ = (knock_dir_ < 0) ? 0x04 : 0x05;
    target_ram_y_1f_ = ram_y();
    sp_ = 6;
    cat_blink_pal15_ = false;
    behind_items_ = false;
    knock_origin_ram_x_ = ram_x();
    knock_step_ = 1;
    stun_timer_ = 0;
    blink_timer_ = 0;
    ram_x_fp_ = (knock_origin_ram_x_ + knock_dir_ * kArcadeDoorKnockbackDx[0]) << 8;
    sync_world_pos();
}

void CatActor::force_floor_knockback(int dir) {
    if (!arcade_mode_ || state_ == State::Inactive || arcade_state_ >= 0x10) {
        return;
    }
    start_door_knockback(dir);
}

void CatActor::start_wave_sweep(int wave_dir) {
    if (!arcade_mode_ || state_ == State::Inactive || is_swept()) {
        return;
    }
    arcade_state_ = 0x11;
    wave_dir_ = (wave_dir >= 0) ? 1 : -1;
    behind_items_ = false;
    cat_blink_pal15_ = false;
    waiting_door_idx_ = -1;
}

void CatActor::enter_chimney_wait(int slot_ticks) {
    if (!arcade_mode_ || state_ == State::Inactive) {
        return;
    }
    arcade_state_ = 0x12;
    chimney_ticks_ = std::max(1, slot_ticks);
    ram_x_fp_ = kChimneyRamX << 8;
    ram_y_fp_ = 0;
    sync_world_pos();
}

void CatActor::step_arcade_physics(const MansionLayout& layout,
                                   std::vector<Door>& doors,
                                   std::vector<Trampoline>& trampolines,
                                   std::uint8_t& vblank_timer_13b6,
                                   bool& timer_13b6_consumed) {
    if (!arcade_mode_ || state_ == State::Inactive) {
        return;
    }

    // 1. Cat door-opening check ($EFD5-$F00C) before movement while on floors/jumps (< 0x10).
    if (arcade_state_ < 0x10 && ram_y() >= 0x20) {
        if (waiting_door_idx_ >= 0) {
            if (static_cast<std::size_t>(waiting_door_idx_) < doors.size() &&
                !doors[static_cast<std::size_t>(waiting_door_idx_)].is_opening()) {
                waiting_door_idx_ = -1;
            }
        }
        if (waiting_door_idx_ < 0) {
            int probe_x = ram_x();
            if (arcade_state_ == 0) {
                probe_x = facing_right_ ? (ram_x() + 15) : ram_x();
            } else if (arcade_state_ == 1) {
                probe_x = ram_x();
            } else if (arcade_state_ == 2) {
                probe_x = ram_x() + 15;
            } else {
                probe_x = (arcade_state_ & 1) ? ram_x() : (ram_x() + 15);
            }
            const int probe_col = probe_x & ~7;
            for (std::size_t i = 0; i < doors.size(); ++i) {
                Door& d = doors[i];
                if (d.is_power() || !d.is_closed()) {
                    continue;
                }
                const int d_floor_ram_y = static_cast<int>(std::lround(d.floor_uy())) - 16;
                const int d_hinge = static_cast<int>(std::lround(d.hinge_wx()));
                if (d_floor_ram_y == ram_y() && d_hinge == probe_col) {
                    d.open();
                    waiting_door_idx_ = static_cast<int>(i);
                    break;
                }
            }
        }
    }

    // 2. Chimney wait ($ED83-$EDBE) -> drop out of chimney at x=220, y=0.
    if (arcade_state_ == 0x12) {
        if ((vblank_timer_13b6 & 0x20) == 0) {
            timer_13b6_consumed = true;
            if (--chimney_ticks_ <= 0) {
                collision_flags_1b_ = 0;
                prev_1b_20_ = 0;
                arcade_state_ = 5;
                sub_phase_ = SubPhase::None;
                dir_byte_ = 0;
                ram_x_fp_ = kChimneyRamX << 8;
                ram_y_fp_ = vy_fp_;
                facing_right_ = false;
                sp_ = 4;
                anim_counter_17_ = 0;
                sit_timer_ = 0;
                sync_world_pos();
            }
        }
        return;
    }

    // 3. Wave sweep ($ED58-$ED82): carried horizontally at 1.25 px/frame.
    if (arcade_state_ == 0x10 || arcade_state_ == 0x11) {
        ram_x_fp_ += wave_dir_ * 320;
        sync_world_pos();
        return;
    }

    // 4. Door knockback + stun + blink ($EC52-$ED38, only when not in trampoline WallRebound/CeilingBounce).
    if (sub_phase_ == SubPhase::None && (arcade_state_ == 0x0B || arcade_state_ == 0x0C)) {
        if (knock_step_ < static_cast<int>(kArcadeDoorKnockbackDx.size())) {
            ram_x_fp_ = (knock_origin_ram_x_ + knock_dir_ * kArcadeDoorKnockbackDx[static_cast<std::size_t>(knock_step_)]) << 8;
            ++knock_step_;
            if (knock_step_ >= static_cast<int>(kArcadeDoorKnockbackDx.size())) {
                stun_timer_ = kStunFrames;
            }
            sync_world_pos();
            return;
        }
        if (stun_timer_ > 0) {
            --stun_timer_;
            if (stun_timer_ == 0) {
                blink_timer_ = kBlinkFrames;
            }
            return;
        }
        if (blink_timer_ > 0) {
            --blink_timer_;
            if (blink_timer_ > 0) {
                cat_blink_pal15_ = ((blink_timer_ & 4) == 0);
                return;
            }
            cat_blink_pal15_ = false;
            arcade_state_ = (dir_byte_ & 0x08) ? 1 : 2;
            sp_ = 0;
            sync_world_pos();
            return;  // $ED38 JMP $E4DE yields 1 frame at $E4E5 before resuming floor walk
        }
    }

    // 5. HopOffLedge ($D0E6): trigger held ledge 1 tick; apply arc[0..20], on tick 21 ($2F) -> ShaftFall ($E82D).
    if (arcade_state_ == 3 || arcade_state_ == 4) {
        const Vec2i off = kArcadeHopArc[static_cast<std::size_t>(arc_step_)];
        ++arc_step_;
        const int x_frac = ram_x_fp_ & 0xFF;
        ram_x_fp_ = ((arc_origin_ram_x_ + arc_dir_ * off.x) << 8) | x_frac;
        ram_y_fp_ = (arc_origin_ram_y_ + off.y) << 8;
        if (arc_step_ >= static_cast<int>(kArcadeHopArc.size())) {
            arcade_state_ = 5;
            sub_phase_ = SubPhase::None;
            dir_byte_ = 0;
            const int start_ram_y = (ram_y() & ~1);
            ram_y_fp_ = (start_ram_y << 8) + vy_fp_;
            facing_right_ = false;
            sp_ = 4;
            anim_counter_17_ = 0;
            sit_timer_ = 0;
            sync_world_pos();
            return;
        }
        sp_ = 7;
        sync_world_pos();
        return;
    }

    // 6. BounceToFloor ($D111): 19 airborne frames + touchdown on frame 20.
    if (sub_phase_ == SubPhase::BounceToFloor && (arcade_state_ == 9 || arcade_state_ == 10)) {
        const int x_frac = ram_x_fp_ & 0xFF;
        if (arc_step_ >= static_cast<int>(kArcadeBounceArc.size())) {
            const int land_dir = (arcade_state_ == 10) ? 1 : -1;
            const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
            const int center_ram_x = static_cast<int>(std::lround(sh.actor_center_wx)) + 1;
            sub_phase_ = SubPhase::None;
            ram_x_fp_ = ((center_ram_x + land_dir * 18) << 8) | x_frac;
            ram_y_fp_ = catch_floor_ram_y_ << 8;
            arcade_state_ = 0;  // $EBED: CLR ,X 1-frame landing pause before $E4DE
            facing_right_ = (land_dir > 0);
            dir_byte_ = (land_dir < 0) ? 0x08 : 0x02;
            collision_flags_1b_ = 0xFF;
            sp_ = 0;
            anim_counter_17_ = 0;
            sync_world_pos();
            return;
        }
        const Vec2i off = kArcadeBounceArc[static_cast<std::size_t>(arc_step_)];
        ++arc_step_;
        ram_x_fp_ = ((arc_origin_ram_x_ + arc_dir_ * off.x) << 8) | x_frac;
        ram_y_fp_ = (arc_origin_ram_y_ + off.y) << 8;
        sp_ = 7;
        sync_world_pos();
        return;
    }

    // 7. CeilingBounce ($EAE0) / WallRebound ($D139) / AimedRise ($EAF3-$EB44):
    if (sub_phase_ == SubPhase::AimedRise) {
        if (rise_exit_ready_) {
            const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
            const int center_ram_x = static_cast<int>(std::lround(sh.actor_center_wx)) + 1;
            const int x_frac = ram_x_fp_ & 0xFF;
            if (shaft_has_floor_on_side(sh, rise_aim_dir_)) {
                sub_phase_ = SubPhase::BounceToFloor;
                arc_origin_ram_x_ = center_ram_x;
                arc_origin_ram_y_ = catch_floor_ram_y_ - 3;
                arc_dir_ = rise_aim_dir_;
                facing_right_ = (arc_dir_ > 0);
                sp_ = 7;
                arc_step_ = 0;
                ram_x_fp_ = ((arc_origin_ram_x_ + arc_dir_ * kArcadeBounceArc[0].x) << 8) | x_frac;
                ram_y_fp_ = (arc_origin_ram_y_ + kArcadeBounceArc[0].y) << 8;
                ++arc_step_;
            } else {
                // Blocked outer wall rebound ($EB78/$EB85) -> return to shaft fall and advance AI flags.
                wall_rebound_dir_ = -rise_aim_dir_;
                sub_phase_ = SubPhase::WallRebound;
                arc_origin_ram_x_ = center_ram_x;
                arc_origin_ram_y_ = catch_floor_ram_y_ - 3;
                arc_step_ = 0;
                target_ram_y_1f_ = catch_floor_ram_y_;
                collision_flags_1b_ = (rise_aim_dir_ > 0) ? 0x21 : 0x11;
                arcade_state_ ^= 1;
                sp_ = 7;
                facing_right_ = (wall_rebound_dir_ < 0);
                ram_x_fp_ = ((arc_origin_ram_x_ + wall_rebound_dir_ * kWallReboundArc[0].x) << 8) | x_frac;
                ram_y_fp_ = (arc_origin_ram_y_ + kWallReboundArc[0].y) << 8;
                ++arc_step_;
            }
            rise_exit_ready_ = false;
            sync_world_pos();
            return;
        }

        facing_right_ = (rise_aim_dir_ > 0);
        sp_ = 7;
        if (ram_y() < 61) {
            sub_phase_ = SubPhase::CeilingBounce;
            ceil_base_ram_y_ = ram_y();
            arc_step_ = 0;
            target_ram_y_1f_ = 64;
            collision_flags_1b_ = 0x08;
            ram_y_fp_ = (ceil_base_ram_y_ + kCeilingBounceDy[0]) << 8;
            ++arc_step_;
            sync_world_pos();
            return;
        }
        for (int f = 0; f < 6; ++f) {
            const int fl_ram_y = 224 - f * 32;
            if (ram_y() >= fl_ram_y - 3 && ram_y() <= fl_ram_y - 1) {
                ram_y_fp_ = (fl_ram_y - 3) << 8;
                catch_floor_ram_y_ = fl_ram_y;
                rise_exit_ready_ = true;
                sync_world_pos();
                return;
            }
        }
        ram_y_fp_ -= vy_fp_;
        sync_world_pos();
        return;
    }

    if (sub_phase_ == SubPhase::CeilingBounce) {
        if (arc_step_ >= static_cast<int>(kCeilingBounceDy.size())) {
            const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
            const int x_frac = ram_x_fp_ & 0xFF;
            sub_phase_ = SubPhase::None;
            arcade_state_ = 5;
            dir_byte_ = 0;
            ram_x_fp_ = ((static_cast<int>(std::lround(sh.actor_center_wx)) + 1) << 8) | x_frac;
            ram_y_fp_ = ((ram_y() & ~1) << 8) + vy_fp_;
            facing_right_ = false;
            sp_ = 4;
            anim_counter_17_ = 0;
            sit_timer_ = 0;
            sync_world_pos();
            return;
        }
        ram_y_fp_ = (ceil_base_ram_y_ + kCeilingBounceDy[static_cast<std::size_t>(arc_step_)]) << 8;
        ++arc_step_;
        sync_world_pos();
        return;
    }

    if (sub_phase_ == SubPhase::WallRebound) {
        const int x_frac = ram_x_fp_ & 0xFF;
        if (arc_step_ >= static_cast<int>(kWallReboundArc.size())) {
            const TrampolineShaftDef& sh = layout.shafts[shaft_idx_];
            sub_phase_ = SubPhase::None;
            arcade_state_ = 5;
            dir_byte_ = 0;
            ram_x_fp_ = ((static_cast<int>(std::lround(sh.actor_center_wx)) + 1) << 8) | x_frac;
            ram_y_fp_ = ((ram_y() & ~1) << 8) + vy_fp_;
            facing_right_ = false;
            sp_ = 4;
            anim_counter_17_ = 0;
            sit_timer_ = 0;
            sync_world_pos();
            return;
        }
        const Vec2i off = kWallReboundArc[static_cast<std::size_t>(arc_step_)];
        ++arc_step_;
        ram_x_fp_ = ((arc_origin_ram_x_ + wall_rebound_dir_ * off.x) << 8) | x_frac;
        ram_y_fp_ = (arc_origin_ram_y_ + off.y) << 8;
        sp_ = 7;
        sync_world_pos();
        return;
    }

    // 8. ShaftFall ($E82D-$E923):
    if (arcade_state_ == 5) {
        if (sit_timer_ > 0) {
            if (--sit_timer_ == 0) {
                arcade_state_ = 0;
                collision_flags_1b_ = 0xFF;
                dir_byte_ = 0x08;
                sp_ = 0;
                facing_right_ = false;
            }
            return;
        }

        ram_y_fp_ += vy_fp_;
        const int ry = ram_y();

        // Chimney column (ram_x == 220) drops onto Floor 5 (ram_y == 64):
        if (ram_x() == kChimneyRamX && ry >= 64) {
            ram_y_fp_ = 64 << 8;
            if (kind_ == Kind::Goro) {
                // $E905: Goro sits on floor (0x27) using buggy DEC <$25 (~256 frames)
                facing_right_ = false;
                sp_ = 8;
                sit_timer_ = kGoroFloorSitFrames;
            } else {
                arcade_state_ = 0;
                collision_flags_1b_ = 0xFF;
                sp_ = 0;
                facing_right_ = false;
            }
            sync_world_pos();
            return;
        }

        // Trampoline contact check in shaft (ram_y >= 224):
        if (ry >= 224) {
            const int tramp_phase = (shaft_idx_ < trampolines.size())
                                  ? trampolines[shaft_idx_].arcade_phase()
                                  : 0;
            const int y_frac = ram_y_fp_ & 0xFF;
            // $E950 12-entry dip phase table:
            //   0, >=10 -> 4 steps (ry | 1, or 229 from Floor 0), triggers tramp
            //   8, 9    -> 4 steps (ry + 2), triggers tramp
            //   1, 2    -> 3 steps (ry + 2)
            //   3       -> 2 steps (ry + 2), immediate $E9B0 trigger_cat_dip
            //   4       -> 2 steps (ry + 2)
            //   5, 6    -> 1 step  (ry + 2)
            //   7       -> 0 steps (skip dip, keep ram_y_fp_ unchanged -> TrampolineRise)
            int steps = 4;
            if (tramp_phase == 1 || tramp_phase == 2) {
                steps = 3;
            } else if (tramp_phase == 3 || tramp_phase == 4) {
                steps = 2;
            } else if (tramp_phase == 5 || tramp_phase == 6) {
                steps = 1;
            } else if (tramp_phase == 7) {
                steps = 0;
            }
            if (steps == 0) {
                arcade_state_ = 7;
                sub_phase_ = SubPhase::None;
                rise_aim_dir_ = 0;
                rise_exit_ready_ = false;
                arc_step_ = 0;
                sp_ = 4;
                facing_right_ = false;
                sync_world_pos();
                return;
            }
            arcade_state_ = 6;
            dip_step_ = 0;
            dip_total_steps_ = steps;
            dip_triggered_tramp_ = (tramp_phase == 0 || tramp_phase >= 8);
            dip_from_floor0_ = (arc_origin_ram_y_ >= 224);
            if (tramp_phase == 0 || tramp_phase >= 10) {
                const int ry_init = dip_from_floor0_ ? 229 : (ry | 1);
                ram_y_fp_ = (ry_init << 8) | y_frac;
            } else {
                ram_y_fp_ = ((ry + 2) << 8) | y_frac;
            }
            if (tramp_phase == 3 && shaft_idx_ < trampolines.size()) {
                trampolines[shaft_idx_].trigger_cat_dip();
            }
            sp_ = 4;
            facing_right_ = false;
            sync_world_pos();
            return;
        }

        // Fall animation ($E8E0):
        --anim_counter_17_;
        if (anim_counter_17_ & 2) {
            sp_ = 4 + ((anim_counter_17_ & 4) >> 2);
        }
        sync_world_pos();
        return;
    }

    // 9. TrampolineDip ($E924-$EA25): variable dip frames based on shared trampoline phase.
    if (arcade_state_ == 6) {
        if (dip_triggered_tramp_ && dip_step_ == 0 && shaft_idx_ < trampolines.size()
            && trampolines[shaft_idx_].arcade_phase() != 0) {
            // $E99C: another actor triggered the trampoline on the previous step -> shorten dip.
            dip_total_steps_ = 3;
            dip_triggered_tramp_ = false;
        }
        if (dip_triggered_tramp_ && dip_step_ == 1 && shaft_idx_ < trampolines.size()) {
            trampolines[shaft_idx_].trigger_cat_dip();
        }
        ++dip_step_;
        if (dip_step_ >= dip_total_steps_) {
            arcade_state_ = 7;
            sub_phase_ = SubPhase::None;
            rise_aim_dir_ = 0;
            rise_exit_ready_ = false;
            arc_step_ = 0;
            sp_ = 4;
            sync_world_pos();
            return;
        }
        const int y_frac = ram_y_fp_ & 0xFF;
        ram_y_fp_ = ((ram_y() + 2) << 8) | y_frac;
        sp_ = 4;
        sync_world_pos();
        return;
    }

    // 10. TrampolineRise ($EA25-$EAF0): neutral rise with aim latch yield ($EAF0).
    if (arcade_state_ == 7) {
        if (ram_y() <= 60) {
            sub_phase_ = SubPhase::CeilingBounce;
            ceil_base_ram_y_ = ram_y();
            arc_step_ = 0;
            target_ram_y_1f_ = 64;
            collision_flags_1b_ = 0x08;
            ram_y_fp_ = (ceil_base_ram_y_ + kCeilingBounceDy[0]) << 8;
            ++arc_step_;
            sync_world_pos();
            return;
        }
        if ((dir_byte_ & 0x0A) != 0) {
            rise_aim_dir_ = (dir_byte_ & 0x08) ? -1 : 1;
            arcade_state_ = (rise_aim_dir_ < 0) ? 9 : 10;
            sub_phase_ = SubPhase::AimedRise;
            facing_right_ = (rise_aim_dir_ > 0);
            sp_ = 7;
            rise_exit_ready_ = false;
            sync_world_pos();
            return;
        }
        facing_right_ = false;
        ram_y_fp_ -= vy_fp_;
        --anim_counter_17_;
        if (anim_counter_17_ & 2) {
            sp_ = 4 + ((anim_counter_17_ & 4) >> 2);
        }
        sync_world_pos();
        return;
    }

    // 11. Floor walk / idle ($E4DE-$E7DF):
    if ((dir_byte_ & 0x0A) == 0) {
        arcade_state_ = 0;
        if (kind_ == Kind::Goro && ai_mode_ == AiMode::GoroHiding) {
            sp_ = 8;  // 0x27
            facing_right_ = false;
        }
        return;
    }

    const bool walk_left = (dir_byte_ & 0x08) != 0;
    const bool first_walk_tick = (arcade_state_ == 0);
    arcade_state_ = walk_left ? 1 : 2;
    if (!first_walk_tick) {
        facing_right_ = !walk_left;
    }

    // Closed power-door rebound check ($E593 / $E6F9):
    const int f047_col = (walk_left ? ram_x() : (ram_x() + 15)) & ~7;
    for (const Door& d : doors) {
        if (!d.is_power() || !d.is_closed()) {
            continue;
        }
        const int d_floor_ram_y = static_cast<int>(std::lround(d.floor_uy())) - 16;
        const int d_hinge = static_cast<int>(std::lround(d.hinge_wx()));
        if (d_floor_ram_y == ram_y() && d_hinge == f047_col) {
            if (walk_left) {
                dir_byte_ = 0x02;
                collision_flags_1b_ = 0x03;
            } else {
                dir_byte_ = 0x08;
                collision_flags_1b_ = 0x02;
            }
            target_ram_y_1f_ = ram_y();
            ++anim_counter_17_;
            if (anim_counter_17_ & 2) {
                anim_counter_17_ += 4;
                sp_ = (anim_counter_17_ & 0x0C) >> 2;
                facing_right_ = !walk_left;
            }
            return;
        }
    }

    // Swinging door self-knockback ($F194 + $E5AC/$E712):
    const int f09a_col = (walk_left ? (ram_x() + 12) : (ram_x() + 3)) & ~7;
    const int col_step = walk_left ? -8 : 8;
    for (const Door& d : doors) {
        if (d.is_power() || !d.is_opening()) {
            continue;
        }
        const int d_floor_ram_y = static_cast<int>(std::lround(d.floor_uy())) - 16;
        if (d_floor_ram_y != ram_y()) {
            continue;
        }
        const int d_hinge = static_cast<int>(std::lround(d.hinge_wx()));
        bool matched = false;
        for (int k = 0; k < 3; ++k) {
            if (f09a_col + k * col_step == d_hinge) {
                matched = true;
                break;
            }
        }
        if (!matched) {
            continue;
        }
        if (walk_left && d.opens_right()) {
            start_door_knockback(1);
            return;
        }
        if (!walk_left && !d.opens_right()) {
            start_door_knockback(-1);
            return;
        }
    }

    // Advance X at fixed-point velocity ($E5F0 / $E75D):
    ram_x_fp_ += walk_left ? -vx_fp_ : vx_fp_;

    // Walk animation ($E63B / $E7A2): $C,X only updates on animation ticks.
    ++anim_counter_17_;
    if (anim_counter_17_ & 2) {
        anim_counter_17_ += 4;
        sp_ = (anim_counter_17_ & 0x0C) >> 2;
        facing_right_ = !walk_left;
    }

    // Check shaft ledge transition ($E628-$E670 / $E793-$E7CF):
    int dummy = 0;
    const int move_dir = walk_left ? -1 : 1;
    // Match exact room segment boundaries for interior & outer ledges:
    for (const FloorSegment& fl : layout.floors) {
        const int fl_ram_y = static_cast<int>(std::lround(fl.uy)) - 16;
        if (fl_ram_y != ram_y()) {
            continue;
        }
        const int rx = ram_x();
        const int min_rx = static_cast<int>(std::lround(fl.x_min)) + 1;
        const int max_rx = static_cast<int>(std::lround(fl.x_max)) + 1;
        if (rx < min_rx - 1 || rx > max_rx + 1) {
            continue;
        }
        if ((walk_left && rx <= min_rx) || (!walk_left && rx >= max_rx)) {
            const TrampolineShaftDef* sh = find_floor_exit_shaft(layout, rx, move_dir, dummy);
            if (sh != nullptr) {
                // Find nearest shaft matching this ledge
                for (const TrampolineShaftDef& s : layout.shafts) {
                    const int s_ledge = walk_left
                        ? static_cast<int>(std::lround(s.right_ledge_wx)) + 1
                        : static_cast<int>(std::lround(s.left_ledge_wx)) + 1;
                    if (((walk_left && s.has_right_floors) || (!walk_left && s.has_left_floors)) &&
                        std::abs(rx - s_ledge) <= 1) {
                        sh = &s;
                        break;
                    }
                }
                shaft_idx_ = static_cast<std::size_t>(sh->id);
                behind_items_ = false;
                if (kind_ == Kind::Goro) {
                    target_ram_y_1f_ = ram_y();
                }
                arcade_state_ = walk_left ? 3 : 4;
                arc_dir_ = move_dir;
                arc_origin_ram_x_ = rx;
                arc_origin_ram_y_ = ram_y();
                arc_step_ = 0;  // $E81D yields 1 frame at the ledge before $E820 steps arc[0]
                facing_right_ = !walk_left;
                sp_ = 7;
                sync_world_pos();
                return;
            }
        }
    }

    sync_world_pos();
}

void CatActor::hit_by_door(int dir) {
    if (state_ == State::Inactive || state_ == State::SweptByMicrowave) {
        return;
    }
    state_ = State::Knockback;
    dir_ = (dir >= 0) ? 1 : -1;
    state_frames_ = 0.0;
    sweep_start_wx_ = wx_;
    wx_ = sweep_start_wx_ + dir_;
}

void CatActor::sweep_by_microwave(int dir) {
    if (state_ == State::Inactive || state_ == State::SweptByMicrowave) {
        return;
    }
    state_ = State::SweptByMicrowave;
    dir_ = (dir >= 0) ? 1 : -1;
    state_frames_ = 0.0;
    sweep_start_wx_ = wx_ + dir_ * 2.0;  // aligns at 124.0 from stunned 126.0 when swept left
    wx_ = sweep_start_wx_;
}

void CatActor::nudge_x(double dx) {
    wx_ += dx;
}

void CatActor::update(double dt_frames) {
    if (arcade_mode_) {
        return;
    }
    switch (state_) {
        case State::Inactive:
        case State::Idle:
        case State::Stunned:
            break;

        case State::Walk:
            state_frames_ += dt_frames;
            wx_ += dir_ * dt_frames;
            break;

        case State::Knockback: {
            state_frames_ += dt_frames;
            const double max_idx = static_cast<double>(kDoorKnockbackDx.size() - 1);
            if (state_frames_ + 1e-6 >= max_idx) {
                wx_ = sweep_start_wx_ + dir_ * kDoorKnockbackDx.back() + dir_;
                state_ = State::Stunned;
                state_frames_ = 0.0;
            } else {
                const std::size_t i0 = static_cast<std::size_t>(std::floor(state_frames_));
                const double frac = state_frames_ - static_cast<double>(i0);
                const double dx = kDoorKnockbackDx[i0]
                                + (kDoorKnockbackDx[i0 + 1] - kDoorKnockbackDx[i0]) * frac;
                wx_ = sweep_start_wx_ + dir_ * dx + dir_;
            }
            break;
        }

        case State::SweptByMicrowave:
            state_frames_ += dt_frames;
            if (state_frames_ + 1e-6 >= kMicrowaveSweepFrames) {
                state_ = State::Inactive;
            } else {
                wx_ = sweep_start_wx_ + dir_ * std::floor((state_frames_ * 5.0) / 4.0 + 1e-6);
            }
            break;
    }
}

void CatActor::emit_draw(FrameDrawList& out, const Camera& cam) const {
    if (state_ == State::Inactive) {
        return;
    }
    if (arcade_mode_ && arcade_state_ == 0x12) {
        return;
    }
    const double sx = cam.world_to_screen_x(wx_);
    if (sx + 16.0 <= 0.0 || sx >= kRefW) {
        return;
    }

    int sp = 0;
    if (arcade_mode_) {
        sp = sp_;
        if (cat_blink_pal15_) {
            sp = 9;  // pal-15 blink frame in both goro.png (0x0E pal15) & meowky.png (0x16 pal15)
        }
    } else if (state_ == State::Knockback || state_ == State::Stunned || state_ == State::SweptByMicrowave) {
        sp = 6;
    } else {
        const int k = static_cast<int>(std::floor(state_frames_ + 1e-6));
        sp = (k == 2) ? 1 : (k < 3 ? 0 : (((k - 3) / 4) & 1));
    }

    ImageDrawCmd cmd;
    cmd.image = (kind_ == Kind::Goro) ? "sprites/goro" : "sprites/meowky";
    cmd.frame_index = sp;
    cmd.frame_w = 16;
    cmd.rel_x = sx / kRefW;
    cmd.rel_y = Camera::to_rel_y(uy_);
    cmd.flip_h = facing_right_;
    out.sprites.push_back(std::move(cmd));
}

}  // namespace mappy
