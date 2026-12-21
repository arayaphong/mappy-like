#include "app/cli_options.hpp"

#include <algorithm>
#include <cstdlib>
#include <ostream>

namespace mappy {

std::filesystem::path default_assets_dir(const char* argv0) {
    std::error_code ec;
    auto exe = std::filesystem::canonical(argv0, ec);
    if (!ec) {
        // Expect binary at <root>/reimpl/mappy -> <root>/assets
        auto root = exe.parent_path().parent_path();
        if (std::filesystem::exists(root / "assets")) {
            return root / "assets";
        }
    }
    return std::filesystem::path("assets");
}

bool parse_cli_options(int argc, char** argv, CliOptions& opt, std::string& error) {
    opt.assets_dir = default_assets_dir(argv[0]);
    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        auto need_val = [&](const char* flag) -> const char* {
            if (i + 1 >= argc) {
                error = std::string("missing value after ") + flag;
                return nullptr;
            }
            return argv[++i];
        };

        if (arg == "-h" || arg == "--help") {
            opt.show_help = true;
            return true;
        } else if (arg == "--headless") {
            const char* v = need_val("--headless");
            if (!v) return false;
            char* end = nullptr;
            long long n = std::strtoll(v, &end, 10);
            if (*end != '\0' || n < 1) {
                error = "--headless requires a positive frame count";
                return false;
            }
            opt.headless = true;
            opt.headless_frames = static_cast<uint64_t>(n);
        } else if (arg == "--dump-frames") {
            opt.dump_frames = true;
        } else if (arg == "--trace-state") {
            const char* v = need_val("--trace-state");
            if (!v) return false;
            opt.state_trace_path = v;
        } else if (arg == "--trace-intent") {
            const char* v = need_val("--trace-intent");
            if (!v) return false;
            opt.intent_trace_path = v;
        } else if (arg == "--input") {
            const char* v = need_val("--input");
            if (!v) return false;
            opt.input_path = v;
        } else if (arg == "--record-input") {
            const char* v = need_val("--record-input");
            if (!v) return false;
            opt.record_input_path = v;
        } else if (arg == "--cat-choices") {
            const char* v = need_val("--cat-choices");
            if (!v) return false;
            opt.cat_choices_path = v;
        } else if (arg == "--assets") {
            const char* v = need_val("--assets");
            if (!v) return false;
            opt.assets_dir = v;
        } else if (arg == "--scale") {
            const char* v = need_val("--scale");
            if (!v) return false;
            opt.window_scale = std::max(1, std::atoi(v));
        } else if (arg == "--fps") {
            const char* v = need_val("--fps");
            if (!v) return false;
            opt.fps_cap = std::max(0, std::atoi(v));
        } else if (arg == "--no-vsync") {
            opt.no_vsync = true;
        } else if (arg == "--no-joystick") {
            opt.no_joystick = true;
        } else if (arg == "--joystick-config") {
            const char* v = need_val("--joystick-config");
            if (!v) return false;
            opt.joystick_config_path = v;
        } else if (arg == "--scene") {
            const char* v = need_val("--scene");
            if (!v) return false;
            opt.start_scene = v;
        } else if (arg == "--round") {
            const char* v = need_val("--round");
            if (!v) return false;
            char* end = nullptr;
            long r = std::strtol(v, &end, 10);
            if (*end != '\0' || r < 1 || r > 99) {
                error = "--round requires an integer in 1..99";
                return false;
            }
            opt.start_round = static_cast<int>(r);
        } else {
            error = "unknown argument: " + arg;
            return false;
        }
    }
    if (!opt.record_input_path.empty() && (!opt.start_scene.empty() || opt.start_round != 1)) {
        // Recorded replays start from the initial session sequence.
        error = "--record-input needs a game from the start (no --scene or --round)";
        return false;
    }
    if (opt.headless && !opt.dump_frames && opt.state_trace_path.empty() && opt.intent_trace_path.empty()) {
        error = "--headless requires --dump-frames, --trace-state, or --trace-intent";
        return false;
    }
    return true;
}

void print_cli_usage(std::ostream& out, const char* argv0) {
    const char* prog = (argv0 != nullptr && argv0[0] != '\0') ? argv0 : "mappy";
    out << "Usage: " << prog << " [options]\n\n"
        << "Options:\n"
        << "  -h, --help                   Show this help message and exit\n"
        << "  --scene <name>               Start directly at a named scene\n"
        << "  --round <N>                  Starting round in playable mode (1..99, default: 1)\n"
        << "  --scale <N>                  Window integer scale factor (1 = actual size, default: 3)\n"
        << "  --fps <N>                    Explicit FPS cap in windowed mode (0 = VSync, default: 0)\n"
        << "  --no-vsync                   Disable VSync (with --fps 0, runs uncapped)\n"
        << "  --joystick-config <path>     Path to shared keyboard/joystick INI config (windowed mode only)\n"
        << "  --no-joystick                Disable joystick input in windowed mode\n"
        << "  --assets <dir>               Path to assets directory (default: auto-detected assets/)\n"
        << "  --headless <N>               Run N simulation steps offscreen (requires --dump-frames, --trace-state, or --trace-intent)\n"
        << "  --dump-frames                Write upright 224x288 ARGB8888 frames to stdout (used with --headless)\n"
        << "  --trace-state <path>         Write per-step JSONL telemetry to path (used with --headless)\n"
        << "  --trace-intent <path>        Write per-step JSONL intent (state + draw + sfx) without renderer (used with --headless)\n"
        << "  --input <path>               Input event script file (optional)\n"
        << "  --record-input <path>        Write the switches pressed while playing as an input script\n"
        << "                               (frame = step + 410, as tests/masters/*.inputs; headless, the\n"
        << "                               switches --input drives, a check of the recorder)\n"
        << "  --cat-choices <path>         Scripted sides for the Meowkies' random picks, \"<slot> L|R\" per line (optional)\n\n"
        << "Valid --scene names:\n"
        << "  boot-sprite-test, boot-self-test, title, starring, howto, demo-play, top5,\n"
        << "  credit, story-intro, play, bonus\n\n"
        << "Windowed controls (defaults; customize with ./reimpl/control-setup):\n"
        << "  1 / Enter          Start (Attract -> Credit -> Play; reserved for Pause in play)\n"
        << "  Left / Right / A / D   Move Mappy\n"
        << "  Space / Z / LCtrl  Open door (also Start on Attract / Credit)\n"
        << "  R                  Reset to starting scene\n"
        << "  L                  Toggle auto-loop\n"
        << "  N / Tab            Skip to next scene\n"
        << "  Esc                Quit\n";
}

}  // namespace mappy
