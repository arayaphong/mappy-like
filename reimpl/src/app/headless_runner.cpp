#include "app/headless_runner.hpp"

#include "app/input_script.hpp"
#include "app/input_recorder.hpp"
#include "core/constants.hpp"
#include "platform/sdl_renderer.hpp"

#include <SDL.h>
#include <SDL_ttf.h>

#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <memory>
#include <sstream>
#include <string>
#include <vector>

namespace mappy {

namespace {

constexpr uint32_t kTraceVersion = 2;
constexpr uint32_t kTraceSampleRate = 192000;
constexpr uint32_t kTraceSamples = 3168;
constexpr int kRawRasterW = 288;
constexpr int kRawRasterH = 224;
constexpr uint64_t kTraceTimestampStep = 25344;

void write_u32_le(uint8_t* dst, uint32_t v) {
    dst[0] = static_cast<uint8_t>(v & 0xFF);
    dst[1] = static_cast<uint8_t>((v >> 8) & 0xFF);
    dst[2] = static_cast<uint8_t>((v >> 16) & 0xFF);
    dst[3] = static_cast<uint8_t>((v >> 24) & 0xFF);
}

void write_u64_le(uint8_t* dst, uint64_t v) {
    for (int i = 0; i < 8; ++i) {
        dst[i] = static_cast<uint8_t>((v >> (8 * i)) & 0xFF);
    }
}

// Rotate 224x288 upright ARGB8888 surface 90 deg CCW to 288x224 binary trace raster.
void portrait_to_raw_raster(const SDL_Surface* portrait, std::vector<uint32_t>& raw_out) {
    const auto* pitch_bytes = static_cast<const uint8_t*>(portrait->pixels);
    for (int ry = 0; ry < kRawRasterH; ++ry) {
        const int ux = (kRefPortraitW - 1) - ry;
        uint32_t* dst_row = raw_out.data() + ry * kRawRasterW;
        for (int rx = 0; rx < kRawRasterW; ++rx) {
            const auto* src_row = reinterpret_cast<const uint32_t*>(pitch_bytes + rx * portrait->pitch);
            dst_row[rx] = (src_row[ux] | 0xFF000000u);
        }
    }
}

void write_json_str(std::ostream& out, const char* s) {
    out << '"';
    for (const char* p = s; p != nullptr && *p != '\0'; ++p) {
        if (*p == '"' || *p == '\\') {
            out << '\\' << *p;
        } else if (static_cast<unsigned char>(*p) < 0x20) {
            out << ' ';
        } else {
            out << *p;
        }
    }
    out << '"';
}

void write_json_num(std::ostream& out, double v) {
    if (!std::isfinite(v)) {
        out << "null";
        return;
    }
    out << std::fixed << std::setprecision(3) << v;
}

struct StateSnapshot {
    std::vector<std::string> top5;  // "SCORE ROUND NAME" per row
    std::string mode;
    std::string scene_phase;
    std::string bonus_phase;
    int demo_decisions_unused = -1;
    bool in_play = false;
    int round = 0;
    int score = 0;
    int high_score = 0;
    int lives = 0;
    int credits = 0;
    int hurry_stage = 0;
    bool caught = false;
    double scroll_px = 0.0;
    int items_remaining = 0;
    int item_pairs = 0;
    int item_blink_pair = -1;
    bool item_badge_showing = false;
    struct ItemEntry {
        double x = 0.0;
        double y = 0.0;
        int pair_id = 0;
        bool collected = false;
    };
    std::vector<ItemEntry> items;

    std::string mappy_state;
    double mappy_x = 0.0;
    double mappy_y = 0.0;
    bool mappy_facing_right = true;
    std::size_t mappy_shaft = 0;
    int mappy_aim_dir = 0;

    struct CatEntry {
        std::string kind;
        std::string state;
        double x = 0.0;
        double y = 0.0;
        bool active = false;
        bool swept = false;
        bool hiding = false;
        bool surprised = false;
        int dir = 0;
    };
    std::vector<CatEntry> cats;

    bool gosenzo_active = false;
    std::string gosenzo_state = "inactive";
    double gosenzo_x = 0.0;
    double gosenzo_y = 0.0;
    bool microwave_active = false;
    bool microwave_score = false;
    double microwave_x = 0.0;
    int microwave_dir = 0;

    struct TrampEntry {
        double x = 0.0;
        int bounces = 0;
        bool broken = false;
        int frame = 0;
        int bouncer = 0;
    };
    std::vector<TrampEntry> trampolines;

    struct BellEntry {
        std::string state;
        double x = 0.0;
        double y = 0.0;
    };
    std::vector<BellEntry> bells;

    struct TrapEntry {
        std::string state;
        int column = 0;
        double y = 0.0;
        int marks = 0;
        int open_steps = 0;
    };
    std::vector<TrapEntry> trap_floors;

    struct DoorEntry {
        double x = 0.0;
        double y = 0.0;
        bool power = false;
        bool power_spent = false;
        bool opens_right = false;
        bool mappy_req = false;
        bool closed = false;
        bool opening = false;
        bool open = false;
        bool closing = false;
    };
    std::vector<DoorEntry> doors;
};

// Test pokes (MAPPY_TEST_POKE="STEP:mappy=WX,UY,DIR;STEP:catN=WX,UY,DIR;..."): put an actor
// somewhere before a step runs, to reach a state the inputs alone do not.
// "STEP:goro=0,0,0" pops Goro's balloon in the bonus round.
// "STEP:hud=SCORE,LIVES,HIGH" sets the score, the lives in reserve and (unless 0) the high score.
// "STEP:hudpoke=SCORE,LIVES,HIGH" sets them the way a write to the game's memory does: the old
// score and badges stay on the screen until the game next draws them (HudState::stale_*).
// "STEP:bonuslife=N,0,0" has N of the bonus-life scores counted as reached.
// "STEP:goroanim=N,0,0" sets Goro's walk animation counter in the name entry (the game leaves it
// as Goro's last walk in play, which a poked game does not reach the same way).
// "STEP:nametick=N,0,0" sets the name entry's free-running countdown (it runs from power-on).
// "STEP:clear=ROUND,0,0" sets the round number and has the house count as cleared (the next round
// comes after it, as when the last item is taken).
// "STEP:hurry=N,COUNT,0" has the Hurry-Up (or, once it has been, the coin) come after N more
// steps of play, the step itself the first; COUNT (unless negative) is the frame count the 1UP
// blink reads at this step.
// "STEP:pops=TOTAL,GORO,0" sets the bonus round's popped count (Goro's included when GORO is 1);
// the balloons stay as they are.
// "STEP:top5=SCORE,ROUND,ROW" sets row ROW (0-4) of the TOP 5 table; the initials stay.
// "STEP:course=ROUND,0,0" has the bonus round, before its play starts, take the course of round
// ROUND (and ROUND + 1 come after it); the round flags stay as drawn.
// "STEP:tramp=INDEX,BOUNCES,BOUNCER" sets a trampoline's fatigue count and owner (0 none, 1 Mappy, 2 cat).
// "STEP:fall=WX,UY,SHAFT" starts Mappy falling in a shaft.
// "STEP:stand=WX,UY,DIR" places Mappy on a floor.
// "STEP:catfall=INDEX,WX,UY,SHAFT" starts a cat falling in a shaft.
// "STEP:gos=WX,UY,DIR" places Gosenzo walking on a floor.
// "STEP:trapopen=INDEX,0,0" opens a trap floor as if Mappy had marked both tiles.
struct TestPoke {
    uint64_t step = 0;
    int cat = -1;  // -1 = Mappy, -2 = pop Goro's balloon (bonus round)
    double wx = 0.0;
    double uy = 0.0;
    int dir = 1;
};

std::vector<TestPoke> parse_test_pokes(const char* spec) {
    std::vector<TestPoke> out;
    if (spec == nullptr) {
        return out;
    }
    std::string s(spec);
    std::size_t pos = 0;
    while (pos < s.size()) {
        std::size_t end = s.find(';', pos);
        if (end == std::string::npos) {
            end = s.size();
        }
        const std::string item = s.substr(pos, end - pos);
        pos = end + 1;
        TestPoke p;
        char who[16] = {0};
        unsigned long long st = 0;
        if (std::sscanf(item.c_str(), "%llu:%15[a-z0-9]=%lf,%lf,%d", &st, who, &p.wx, &p.uy, &p.dir) == 5) {
            p.step = st;
            const std::string w(who);
            if (w.rfind("catfall", 0) == 0) {
                p.cat = -100 - std::atoi(w.c_str() + 7);  // wx/uy = start position, dir = shaft index
            } else if (w.rfind("cat", 0) == 0) {
                p.cat = std::atoi(w.c_str() + 3);
            } else if (w == "goro") {
                p.cat = -2;
            } else if (w == "reds") {
                p.cat = -3;  // wx = red balloons to pop, dir 1 = count Goro's too
            } else if (w == "hud") {
                p.cat = -4;  // wx = score, uy = lives in reserve
            } else if (w == "hudpoke") {
                p.cat = -14;  // as hud, the old values left on the screen
            } else if (w == "nametick") {
                p.cat = -6;  // wx = the name entry's countdown
            } else if (w == "goroanim") {
                p.cat = -5;  // wx = Goro's walk animation counter in the name entry
            } else if (w == "clear") {
                p.cat = -7;  // wx = round number; the house counts as cleared
            } else if (w == "pops") {
                p.cat = -9;  // wx = balloons popped in all, uy = 1 when Goro's is one of them
            } else if (w == "top5") {
                p.cat = -10;  // wx = score, uy = round, dir = row
            } else if (w == "hurry") {
                p.cat = -8;  // wx = steps until the Hurry-Up (or the coin)
            } else if (w == "bonuslife") {
                p.cat = -12;  // wx = bonus-life scores already reached
            } else if (w == "course") {
                p.cat = -11;  // wx = the round whose bonus course is played
            } else if (w == "tramp") {
                p.cat = -15;  // wx = trampoline index, uy = fatigue count
            } else if (w == "fall") {
                p.cat = -16;  // wx/uy = start position, dir = shaft index
            } else if (w == "stand") {
                p.cat = -17;  // wx/uy = floor position, dir = facing
            } else if (w == "gos") {
                p.cat = -19;  // wx/uy = floor position, dir = walking direction
            } else if (w == "trapopen") {
                p.cat = -20;  // wx = trap-floor index
            }
            out.push_back(p);
        }
    }
    return out;
}

// A clear poke acts before the step's picture is taken (the game reads its flag before the door
// work it shows); the others act just before the step itself.
void apply_test_pokes(GameSession& session, const std::vector<TestPoke>& pokes, uint64_t step, bool before_picture) {
    for (const TestPoke& p : pokes) {
        if (p.step != step || (p.cat == -7) != before_picture) {
            continue;
        }
        if (p.cat == -2) {
            session.test_play_scene().test_bonus_scene().test_pop_goro_balloon();
            continue;
        }
        if (p.cat == -3) {
            session.test_play_scene().test_bonus_scene().test_pop_red_balloons(static_cast<int>(p.wx), p.dir > 0);
            continue;
        }
        if (p.cat == -9) {
            session.test_play_scene().test_bonus_scene().test_set_pop_count(static_cast<int>(p.wx), p.uy > 0.5);
            continue;
        }
        if (p.cat == -12) {
            session.test_play_scene().test_world().hud().bonus_lives_given = static_cast<int>(p.wx);
            continue;
        }
        if (p.cat == -11) {
            session.test_play_scene().test_bonus_scene().test_set_course_round(static_cast<int>(p.wx));
            continue;
        }
        if (p.cat == -10) {
            session.test_set_top5_row(p.dir, static_cast<int>(p.wx), static_cast<int>(p.uy));
            continue;
        }
        if (p.cat == -15) {
            MansionWorld& world = session.test_play_scene().test_world();
            const std::size_t index = static_cast<std::size_t>(p.wx);
            if (index < world.trampolines().size()) {
                Trampoline& trampoline = world.trampolines()[index];
                trampoline.reset_bounce();
                for (int i = 0; i < static_cast<int>(p.uy); ++i) {
                    trampoline.increment_bounce();
                }
                if (p.dir > 0) {
                    trampoline.claim(p.dir == 1);
                }
            }
            continue;
        }
        if (p.cat == -16) {
            session.test_play_scene().test_world().mappy().test_start_shaft_fall(p.dir, p.wx, p.uy);
            continue;
        }
        if (p.cat == -17) {
            session.test_play_scene().test_world().mappy().test_place_on_floor(p.wx, p.uy, p.dir > 0);
            continue;
        }
        if (p.cat <= -100) {
            MansionWorld& world = session.test_play_scene().test_world();
            const int index = -p.cat - 100;
            if (index >= 0 && static_cast<std::size_t>(index) < world.cats().size()) {
                world.cats()[static_cast<std::size_t>(index)].test_start_shaft_fall(p.dir, p.wx, p.uy);
            }
            continue;
        }
        if (p.cat == -19) {
            session.test_play_scene().test_world().gosenzo().test_place_walking(p.wx, p.uy, p.dir);
            continue;
        }
        if (p.cat == -20) {
            MansionWorld& world = session.test_play_scene().test_world();
            const std::size_t index = static_cast<std::size_t>(p.wx);
            if (index < world.trap_floors().size()) {
                world.trap_floors()[index].open();
            }
            continue;
        }
        if (p.cat == -7) {
            session.test_play_scene().test_force_clear(static_cast<int>(p.wx));
            continue;
        }
        if (p.cat == -8) {
            session.test_play_scene().test_set_hurry_steps(static_cast<int>(p.wx), static_cast<int>(p.uy));
            continue;
        }
        if (p.cat == -6) {
            session.test_name_entry_scene().test_set_tick(static_cast<int>(p.wx));
            continue;
        }
        if (p.cat == -5) {
            session.test_name_entry_scene().test_set_goro_count(static_cast<int>(p.wx));
            continue;
        }
        if (p.cat == -4 || p.cat == -14) {
            HudState& hud = session.test_play_scene().test_world().hud();
            if (p.cat == -14 && hud.stale_score < 0 && hud.score_1up != static_cast<int>(p.wx)) {
                hud.stale_score = hud.score_1up;
            }
            if (p.cat == -14 && hud.stale_badges < 0 && hud.reserve_lives != static_cast<int>(p.uy)) {
                hud.stale_badges = hud.reserve_lives;
            }
            hud.score_1up = static_cast<int>(p.wx);
            hud.reserve_lives = static_cast<int>(p.uy);
            if (p.dir > 0) {
                hud.high_score = p.dir;
            }
            continue;
        }
        MansionWorld& world = session.test_play_scene().test_world();
        if (p.cat < 0) {
            world.mappy().set_position(p.wx, p.uy);
            world.mappy().set_facing_right(p.dir > 0);
        } else if (static_cast<std::size_t>(p.cat) < world.cats().size()) {
            world.cats()[static_cast<std::size_t>(p.cat)].test_place_walking(p.wx, p.uy, p.dir);
        }
    }
}

void append_cats(StateSnapshot& snap, const MansionWorld& world) {
    for (const CatActor& cat : world.cats()) {
        snap.cats.push_back({
            cat.kind_name(),
            cat.state_name(),
            cat.wx(),
            cat.uy(),
            cat.is_active(),
            cat.is_swept(),
            cat.is_hiding(),
            cat.is_surprised(),
            cat.move_dir(),
        });
    }
}

StateSnapshot capture_snapshot(const GameSession& session) {
    StateSnapshot snap;
    snap.mode = session.mode_name();
    for (const HighScoreEntry& e : session.top5()) {
        snap.top5.push_back(std::to_string(e.score) + " " + std::to_string(e.round) + " " + e.name);
    }
    snap.credits = session.credits();
    snap.high_score = session.high_score();

    if (!session.in_play_mode()) {
        if (const MansionWorld* demo = session.demo_world()) {
            snap.scene_phase = "demo";
            snap.demo_decisions_unused = session.demo_cat_unused_decisions();
            snap.caught = demo->is_mappy_caught();
            const MappyActor& m = demo->mappy();
            snap.mappy_state = m.state_name();
            snap.mappy_x = m.wx();
            snap.mappy_y = m.uy();
            snap.mappy_facing_right = m.facing_right();
            snap.mappy_shaft = m.shaft_idx();
            snap.mappy_aim_dir = m.rise_aim_dir();
            append_cats(snap, *demo);
        }
        return snap;
    }

    snap.in_play = true;
    const PlayScene& ps = session.play_scene();
    snap.scene_phase = ps.phase_name();

    if (ps.in_bonus_round()) {
        const BonusRoundScene& bs = ps.bonus_scene();
        snap.bonus_phase = bs.phase_name();
        snap.round = bs.round_number();
        snap.score = bs.score_1up();
        snap.high_score = bs.high_score();
        snap.lives = bs.reserve_lives();
        snap.credits = bs.credits();
        snap.scroll_px = bs.camera_scroll_px();
        snap.items_remaining = bs.balloons_remaining();

        snap.mappy_state = bs.mappy_state_name();
        snap.mappy_x = bs.mappy_wx();
        snap.mappy_y = bs.mappy_uy();
        snap.mappy_facing_right = bs.mappy_facing_right();
        snap.mappy_shaft = bs.shaft_idx();

        for (const Trampoline& tr : bs.trampolines()) {
            snap.trampolines.push_back({tr.wx(), tr.bounce_count(), tr.is_broken(), tr.frame(), tr.bouncer()});
        }
        return snap;
    }

    const MansionWorld& world = ps.world();
    const HudState& hud = world.hud();
    snap.round = hud.round_number;
    snap.score = hud.score_1up;
    snap.high_score = hud.high_score;
    snap.lives = hud.reserve_lives;
    snap.credits = hud.credits;
    snap.hurry_stage = ps.hurry_stage();
    snap.caught = world.is_mappy_caught();
    snap.scroll_px = world.camera().scroll_px();
    snap.items_remaining = world.items().remaining_count();
    snap.item_pairs = world.items().completed_pairs();
    snap.item_blink_pair = world.items().active_blink_pair();
    snap.item_badge_showing = world.items().any_badge_showing();
    for (const ItemSystem::Instance& inst : world.items().items()) {
        snap.items.push_back({inst.def.wx, inst.def.uy, inst.def.pair_id, inst.collected});
    }

    const MappyActor& mappy = world.mappy();
    snap.mappy_state = mappy.state_name();
    snap.mappy_x = mappy.wx();
    snap.mappy_y = mappy.uy();
    snap.mappy_facing_right = mappy.facing_right();
    snap.mappy_shaft = mappy.shaft_idx();
    snap.mappy_aim_dir = mappy.rise_aim_dir();

    append_cats(snap, world);

    const GosenzoActor& gz = world.gosenzo();
    snap.gosenzo_active = gz.is_active();
    snap.gosenzo_state = gz.state_name();
    snap.gosenzo_x = gz.wx();
    snap.gosenzo_y = gz.uy();
    snap.microwave_active = world.microwave().is_active();
    snap.microwave_score = world.microwave().is_score_active();
    snap.microwave_x = world.microwave().wx();
    snap.microwave_dir = world.microwave().dir();

    for (const Trampoline& tr : world.trampolines()) {
        snap.trampolines.push_back({tr.wx(), tr.bounce_count(), tr.is_broken(), tr.frame(), tr.bouncer()});
    }
    for (const Bell& bell : world.bells()) {
        snap.bells.push_back({bell.state_name(), bell.wx(), bell.uy()});
    }
    for (const TrapFloor& tf : world.trap_floors()) {
        snap.trap_floors.push_back({tf.state_name(), tf.column(), tf.floor_uy(), tf.marks(), tf.open_steps()});
    }

    for (const Door& door : world.doors()) {
        snap.doors.push_back({
            door.wx(),
            door.uy(),
            door.is_power(),
            door.power_spent(),
            door.opens_right(),
            door.mappy_request_pending(),
            door.is_closed(),
            door.is_opening(),
            door.is_open(),
            door.is_closing(),
        });
    }

    return snap;
}

void write_mappy_and_cats_json(std::ostream& out, const StateSnapshot& snap) {
    out << ",\"mappy\":{\"state\":";
    write_json_str(out, snap.mappy_state.c_str());
    out << ",\"x\":";
    write_json_num(out, snap.mappy_x);
    out << ",\"y\":";
    write_json_num(out, snap.mappy_y);
    out << ",\"facing_right\":" << (snap.mappy_facing_right ? "true" : "false")
        << ",\"shaft\":" << snap.mappy_shaft
        << ",\"aim_dir\":" << snap.mappy_aim_dir << "}";

    out << ",\"cats\":[";
    for (std::size_t i = 0; i < snap.cats.size(); ++i) {
        if (i > 0) out << ',';
        const auto& c = snap.cats[i];
        out << "{\"kind\":";
        write_json_str(out, c.kind.c_str());
        out << ",\"state\":";
        write_json_str(out, c.state.c_str());
        out << ",\"x\":";
        write_json_num(out, c.x);
        out << ",\"y\":";
        write_json_num(out, c.y);
        out << ",\"active\":" << (c.active ? "true" : "false")
            << ",\"swept\":" << (c.swept ? "true" : "false")
            << ",\"hiding\":" << (c.hiding ? "true" : "false")
            << ",\"surprised\":" << (c.surprised ? "true" : "false")
            << ",\"dir\":" << c.dir << "}";
    }
    out << "]";
}

void write_state_jsonl_line(std::ostream& out,
                            uint64_t step_idx,
                            const StateSnapshot& snap,
                            const std::vector<std::string>& sfx) {
    out << "{\"step\":" << step_idx << ",\"mode\":";
    write_json_str(out, snap.mode.c_str());
    out << ",\"scene_phase\":";
    write_json_str(out, snap.scene_phase.c_str());
    if (!snap.bonus_phase.empty()) {
        out << ",\"bonus_phase\":";
        write_json_str(out, snap.bonus_phase.c_str());
    }

    if (snap.in_play) {
        out << ",\"round\":" << snap.round
            << ",\"score\":" << snap.score
            << ",\"high_score\":" << snap.high_score
            << ",\"lives\":" << snap.lives
            << ",\"credits\":" << snap.credits
            << ",\"hurry_stage\":" << snap.hurry_stage
            << ",\"caught\":" << (snap.caught ? "true" : "false")
            << ",\"scroll_px\":";
        write_json_num(out, snap.scroll_px);
        out << ",\"items_remaining\":" << snap.items_remaining
            << ",\"item_pairs\":" << snap.item_pairs
            << ",\"item_blink_pair\":" << snap.item_blink_pair
            << ",\"item_badge_showing\":" << (snap.item_badge_showing ? "true" : "false")
            << ",\"items\":[";
        for (std::size_t i = 0; i < snap.items.size(); ++i) {
            if (i > 0) out << ',';
            const auto& it = snap.items[i];
            out << "{\"x\":";
            write_json_num(out, it.x);
            out << ",\"y\":";
            write_json_num(out, it.y);
            out << ",\"pair\":" << it.pair_id
                << ",\"collected\":" << (it.collected ? "true" : "false") << "}";
        }
        out << "]";

        write_mappy_and_cats_json(out, snap);

        out << ",\"gosenzo\":{\"active\":" << (snap.gosenzo_active ? "true" : "false")
            << ",\"state\":";
        write_json_str(out, snap.gosenzo_state.c_str());
        out << ",\"x\":";
        write_json_num(out, snap.gosenzo_x);
        out << ",\"y\":";
        write_json_num(out, snap.gosenzo_y);
        out << "}";

        out << ",\"microwave\":{\"active\":" << (snap.microwave_active ? "true" : "false")
            << ",\"score\":" << (snap.microwave_score ? "true" : "false") << ",\"x\":";
        write_json_num(out, snap.microwave_x);
        out << ",\"dir\":" << snap.microwave_dir << "}";

        out << ",\"trampolines\":[";
        for (std::size_t i = 0; i < snap.trampolines.size(); ++i) {
            if (i > 0) out << ',';
            const auto& tr = snap.trampolines[i];
            out << "{\"x\":";
            write_json_num(out, tr.x);
            out << ",\"bounces\":" << tr.bounces
                << ",\"broken\":" << (tr.broken ? "true" : "false")
                << ",\"frame\":" << tr.frame << ",\"bouncer\":" << tr.bouncer << "}";
        }
        out << "]";

        out << ",\"bells\":[";
        for (std::size_t i = 0; i < snap.bells.size(); ++i) {
            if (i > 0) out << ',';
            const auto& b = snap.bells[i];
            out << "{\"state\":";
            write_json_str(out, b.state.c_str());
            out << ",\"x\":";
            write_json_num(out, b.x);
            out << ",\"y\":";
            write_json_num(out, b.y);
            out << "}";
        }
        out << "]";

        out << ",\"trap_floors\":[";
        for (std::size_t i = 0; i < snap.trap_floors.size(); ++i) {
            if (i > 0) out << ',';
            const auto& tf = snap.trap_floors[i];
            out << "{\"state\":";
            write_json_str(out, tf.state.c_str());
            out << ",\"column\":" << tf.column << ",\"y\":";
            write_json_num(out, tf.y);
            out << ",\"marks\":" << tf.marks << ",\"open_steps\":" << tf.open_steps << "}";
        }
        out << "]";

        out << ",\"doors\":[";
        for (std::size_t i = 0; i < snap.doors.size(); ++i) {
            if (i > 0) out << ',';
            const auto& d = snap.doors[i];
            out << "{\"x\":";
            write_json_num(out, d.x);
            out << ",\"y\":";
            write_json_num(out, d.y);
            out << ",\"power\":" << (d.power ? "true" : "false")
                << ",\"power_spent\":" << (d.power_spent ? "true" : "false")
                << ",\"opens_right\":" << (d.opens_right ? "true" : "false")
                << ",\"mappy_req\":" << (d.mappy_req ? "true" : "false")
                << ",\"closed\":" << (d.closed ? "true" : "false")
                << ",\"opening\":" << (d.opening ? "true" : "false")
                << ",\"open\":" << (d.open ? "true" : "false")
                << ",\"closing\":" << (d.closing ? "true" : "false") << "}";
        }
        out << "]";
    } else {
        out << ",\"round\":null"
            << ",\"score\":null"
            << ",\"high_score\":" << snap.high_score
            << ",\"lives\":null"
            << ",\"credits\":" << snap.credits
            << ",\"hurry_stage\":0"
            << ",\"caught\":" << (snap.caught ? "true" : "false")
            << ",\"scroll_px\":null"
            << ",\"items_remaining\":null";
        if (snap.scene_phase == "demo") {
            out << ",\"demo_decisions_unused\":" << snap.demo_decisions_unused;
            write_mappy_and_cats_json(out, snap);  // the attract demo's actors
        } else {
            out << ",\"mappy\":null"
                << ",\"cats\":[]";
        }
        out
            << ",\"gosenzo\":null"
            << ",\"microwave\":null"
            << ",\"trampolines\":[]"
            << ",\"bells\":[]"
            << ",\"doors\":[]";
    }

    out << ",\"top5\":[";
    for (std::size_t i = 0; i < snap.top5.size(); ++i) {
        if (i > 0) out << ',';
        write_json_str(out, snap.top5[i].c_str());
    }
    out << "]";

    out << ",\"sfx\":[";
    for (std::size_t i = 0; i < sfx.size(); ++i) {
        if (i > 0) out << ',';
        write_json_str(out, sfx[i].c_str());
    }
    out << "]}\n";
}

}  // namespace

int run_headless(const CliOptions& opt, GameSession& session) {
    InputScript script;
    std::string script_err;
    if (!script.load(opt.input_path, script_err)) {
        std::cerr << "mappy-reimpl: " << script_err << "\n";
        return 2;
    }

    std::ofstream state_out;
    const bool write_state = !opt.state_trace_path.empty();
    if (write_state) {
        state_out.open(opt.state_trace_path, std::ios::out | std::ios::trunc);
        if (!state_out) {
            std::cerr << "mappy-reimpl: cannot open state trace output: " << opt.state_trace_path << "\n";
            return 2;
        }
    }

    SDL_Surface* target = nullptr;
    SDL_Renderer* renderer = nullptr;
    std::unique_ptr<SdlRenderer> sdl_renderer;
    bool sdl_active = false;

    if (opt.trace_av) {
        setenv("SDL_VIDEODRIVER", "dummy", 0);
        setenv("SDL_AUDIODRIVER", "dummy", 0);
        if (SDL_Init(0) != 0) {
            std::cerr << "SDL_Init failed: " << SDL_GetError() << "\n";
            return 2;
        }
        sdl_active = true;

        target = SDL_CreateRGBSurfaceWithFormat(
            0, kRefPortraitW, kRefPortraitH, 32, SDL_PIXELFORMAT_ARGB8888);
        if (!target) {
            std::cerr << "SDL_CreateRGBSurfaceWithFormat failed: " << SDL_GetError() << "\n";
            SDL_Quit();
            return 2;
        }

        renderer = SDL_CreateSoftwareRenderer(target);
        if (!renderer) {
            std::cerr << "SDL_CreateSoftwareRenderer failed: " << SDL_GetError() << "\n";
            SDL_FreeSurface(target);
            SDL_Quit();
            return 2;
        }

        sdl_renderer = std::make_unique<SdlRenderer>();
        std::string error;
        if (!sdl_renderer->init(renderer, opt.assets_dir, error)) {
            std::cerr << error << "\n";
            sdl_renderer.reset();
            SDL_DestroyRenderer(renderer);
            SDL_FreeSurface(target);
            if (TTF_WasInit()) {
                TTF_Quit();
            }
            SDL_Quit();
            return 2;
        }
    }

    int exit_code = 0;
    if (!opt.start_scene.empty()) {
        if (!session.seek_scene(opt.start_scene)) {
            std::cerr << "mappy-reimpl: unknown scene: " << opt.start_scene << "\n";
            exit_code = 2;
        }
    } else {
        session.reset();
    }
    script.reset();

    if (exit_code == 0) {
        const bool substep_test = (std::getenv("MAPPY_TEST_SUBSTEPS") != nullptr);
        const std::vector<TestPoke> test_pokes = parse_test_pokes(std::getenv("MAPPY_TEST_POKE"));
        const SDL_Rect viewport{0, 0, kRefPortraitW, kRefPortraitH};
        FrameDrawList draw_list;
        std::vector<uint32_t> raw_raster;
        std::vector<int16_t> silence_pcm;
        if (opt.trace_av) {
            raw_raster.assign(kRawRasterW * kRawRasterH, 0xFF000000u);
            silence_pcm.assign(kTraceSamples, 0);
        }
        uint8_t header[40];
        std::vector<std::string> step_sfx;

        FrameDrawList after_list;
        InputRecorder recorder;
        if (!opt.record_input_path.empty()) {
            std::string rec_err;
            if (!recorder.open(opt.record_input_path, InputRecorder::kDefaultFrameOffset, rec_err)) {
                std::cerr << "mappy-reimpl: " << rec_err << "\n";
                exit_code = 2;
            }
        }
        for (uint64_t step = 0; exit_code == 0 && step < opt.headless_frames; ++step) {
            apply_test_pokes(session, test_pokes, step, true);
            const int mode_before = session.mode_index();
            if (opt.trace_av) {
                session.collect_draw_commands(draw_list);
            }

            StateSnapshot snap;
            if (write_state) {
                snap = capture_snapshot(session);
            }

            apply_test_pokes(session, test_pokes, step, false);
            const ControlState held_before = script.held();
            const ControlStepEvents ev = script.step_events(step);
            recorder.record_step(step, held_before, script.held());
            if (substep_test) {
                ControlStepEvents hold_ev;
                hold_ev.p1_input.move_x = ev.p1_input.move_x;
                session.step(0.37 * kSimStepSec, ev);
                session.step(0.41 * kSimStepSec, hold_ev);
                session.step(0.22 * kSimStepSec, hold_ev);
            } else {
                session.step(kSimStepSec, ev);
            }

            if (opt.trace_av) {
                if (mode_before == session.mode_index()) {
                    after_list.clear();
                    session.collect_draw_commands(after_list);
                    take_same_frame_tiles(draw_list, after_list,
                                          session.in_play_mode() || session.in_credit_mode());
                }
                sdl_renderer->render_frame(viewport, draw_list);

                if (SDL_MUSTLOCK(target)) {
                    SDL_LockSurface(target);
                }
                portrait_to_raw_raster(target, raw_raster);
                if (SDL_MUSTLOCK(target)) {
                    SDL_UnlockSurface(target);
                }

                std::memcpy(header, "MPNF", 4);
                write_u32_le(header + 4, kTraceVersion);
                write_u64_le(header + 8, step);
                write_u64_le(header + 16, kTraceTimestampStep * (step + 1));
                write_u64_le(header + 24, kTraceTimestampStep * step);
                write_u32_le(header + 32, kTraceSampleRate);
                write_u32_le(header + 36, kTraceSamples);

                if (std::fwrite(header, 1, sizeof(header), stdout) != sizeof(header)
                    || std::fwrite(raw_raster.data(), sizeof(uint32_t), raw_raster.size(), stdout) != raw_raster.size()
                    || std::fwrite(silence_pcm.data(), sizeof(int16_t), silence_pcm.size(), stdout) != silence_pcm.size()) {
                    exit_code = 2;
                    break;
                }
            }

            if (write_state) {
                step_sfx.clear();
                session.drain_sfx(step_sfx);
                write_state_jsonl_line(state_out, step, snap, step_sfx);
            }
        }
        if (opt.trace_av) {
            std::fflush(stdout);
        }
        if (write_state) {
            state_out.flush();
            if (!state_out) {
                std::cerr << "mappy-reimpl: failed writing state trace: " << opt.state_trace_path << "\n";
                exit_code = 2;
            }
        }
    }

    sdl_renderer.reset();
    if (renderer != nullptr) {
        SDL_DestroyRenderer(renderer);
    }
    if (target != nullptr) {
        SDL_FreeSurface(target);
    }
    if (TTF_WasInit()) {
        TTF_Quit();
    }
    if (sdl_active) {
        SDL_Quit();
    }
    return exit_code;
}

}  // namespace mappy
