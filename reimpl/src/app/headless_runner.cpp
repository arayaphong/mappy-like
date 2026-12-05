#include "app/headless_runner.hpp"

#include "app/input_script.hpp"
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
    std::string mode;
    std::string scene_phase;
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

    std::string mappy_state;
    double mappy_x = 0.0;
    double mappy_y = 0.0;
    bool mappy_facing_right = true;
    std::size_t mappy_shaft = 0;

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

    struct TrampEntry {
        double x = 0.0;
        int bounces = 0;
        bool broken = false;
    };
    std::vector<TrampEntry> trampolines;

    struct BellEntry {
        std::string state;
        double x = 0.0;
        double y = 0.0;
    };
    std::vector<BellEntry> bells;

    struct DoorEntry {
        double x = 0.0;
        double y = 0.0;
        bool power = false;
        bool closed = false;
        bool opening = false;
        bool open = false;
        bool closing = false;
    };
    std::vector<DoorEntry> doors;
};

StateSnapshot capture_snapshot(const GameSession& session) {
    StateSnapshot snap;
    snap.mode = session.mode_name();
    snap.credits = session.credits();
    snap.high_score = session.high_score();

    if (!session.in_play_mode()) {
        return snap;
    }

    snap.in_play = true;
    const PlayScene& ps = session.play_scene();
    snap.scene_phase = ps.phase_name();

    if (ps.in_bonus_round()) {
        const BonusRoundScene& bs = ps.bonus_scene();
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
            snap.trampolines.push_back({tr.wx(), tr.bounce_count(), tr.is_broken()});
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

    const MappyActor& mappy = world.mappy();
    snap.mappy_state = mappy.state_name();
    snap.mappy_x = mappy.wx();
    snap.mappy_y = mappy.uy();
    snap.mappy_facing_right = mappy.facing_right();
    snap.mappy_shaft = mappy.shaft_idx();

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

    const GosenzoActor& gz = world.gosenzo();
    snap.gosenzo_active = gz.is_active();
    snap.gosenzo_state = gz.state_name();
    snap.gosenzo_x = gz.wx();
    snap.gosenzo_y = gz.uy();
    snap.microwave_active = world.microwave().is_active();
    snap.microwave_score = world.microwave().is_score_active();
    snap.microwave_x = world.microwave().wx();

    for (const Trampoline& tr : world.trampolines()) {
        snap.trampolines.push_back({tr.wx(), tr.bounce_count(), tr.is_broken()});
    }
    for (const Bell& bell : world.bells()) {
        snap.bells.push_back({bell.state_name(), bell.wx(), bell.uy()});
    }

    for (const Door& door : world.doors()) {
        snap.doors.push_back({
            door.wx(),
            door.uy(),
            door.is_power(),
            door.is_closed(),
            door.is_opening(),
            door.is_open(),
            door.is_closing(),
        });
    }

    return snap;
}

void write_state_jsonl_line(std::ostream& out,
                            uint64_t step_idx,
                            const StateSnapshot& snap,
                            const std::vector<std::string>& sfx) {
    out << "{\"step\":" << step_idx << ",\"mode\":";
    write_json_str(out, snap.mode.c_str());
    out << ",\"scene_phase\":";
    write_json_str(out, snap.scene_phase.c_str());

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
        out << ",\"items_remaining\":" << snap.items_remaining;

        out << ",\"mappy\":{\"state\":";
        write_json_str(out, snap.mappy_state.c_str());
        out << ",\"x\":";
        write_json_num(out, snap.mappy_x);
        out << ",\"y\":";
        write_json_num(out, snap.mappy_y);
        out << ",\"facing_right\":" << (snap.mappy_facing_right ? "true" : "false")
            << ",\"shaft\":" << snap.mappy_shaft << "}";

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
        out << "}";

        out << ",\"trampolines\":[";
        for (std::size_t i = 0; i < snap.trampolines.size(); ++i) {
            if (i > 0) out << ',';
            const auto& tr = snap.trampolines[i];
            out << "{\"x\":";
            write_json_num(out, tr.x);
            out << ",\"bounces\":" << tr.bounces
                << ",\"broken\":" << (tr.broken ? "true" : "false") << "}";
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

        out << ",\"doors\":[";
        for (std::size_t i = 0; i < snap.doors.size(); ++i) {
            if (i > 0) out << ',';
            const auto& d = snap.doors[i];
            out << "{\"x\":";
            write_json_num(out, d.x);
            out << ",\"y\":";
            write_json_num(out, d.y);
            out << ",\"power\":" << (d.power ? "true" : "false")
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
            << ",\"caught\":false"
            << ",\"scroll_px\":null"
            << ",\"items_remaining\":null"
            << ",\"mappy\":null"
            << ",\"cats\":[]"
            << ",\"gosenzo\":null"
            << ",\"microwave\":null"
            << ",\"trampolines\":[]"
            << ",\"bells\":[]"
            << ",\"doors\":[]";
    }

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

        for (uint64_t step = 0; step < opt.headless_frames; ++step) {
            if (opt.trace_av) {
                session.collect_draw_commands(draw_list);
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

            StateSnapshot snap;
            if (write_state) {
                snap = capture_snapshot(session);
            }

            const ControlStepEvents ev = script.step_events(step);
            if (substep_test) {
                ControlStepEvents hold_ev;
                hold_ev.p1_input.move_x = ev.p1_input.move_x;
                session.step(0.37 * kSimStepSec, ev);
                session.step(0.41 * kSimStepSec, hold_ev);
                session.step(0.22 * kSimStepSec, hold_ev);
            } else {
                session.step(kSimStepSec, ev);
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
