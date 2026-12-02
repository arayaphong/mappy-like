#include "app/cli_options.hpp"

#include <algorithm>
#include <cstdlib>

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

        if (arg == "--headless") {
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
        } else if (arg == "--trace-av") {
            opt.trace_av = true;
        } else if (arg == "--input") {
            const char* v = need_val("--input");
            if (!v) return false;
            opt.input_path = v;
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
        } else if (arg == "--start-frame" || arg == "--from") {
            const char* v = need_val(arg.c_str());
            if (!v) return false;
            char* end = nullptr;
            long long n = std::strtoll(v, &end, 10);
            if (*end != '\0' || n < 0) {
                error = arg + " requires a non-negative integer master frame (e.g. 410, 802, 1017, 1975)";
                return false;
            }
            opt.start_frame = std::max(kMasterStartFrame, static_cast<int>(n));
        } else if (arg == "--scene") {
            const char* v = need_val("--scene");
            if (!v) return false;
            opt.start_scene = v;
        } else {
            error = "unknown argument: " + arg;
            return false;
        }
    }
    if (opt.headless && !opt.trace_av) {
        error = "--headless requires --trace-av";
        return false;
    }
    return true;
}

}  // namespace mappy
