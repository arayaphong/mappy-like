#ifndef MAPPY_REIMPL_APP_CLI_OPTIONS_HPP
#define MAPPY_REIMPL_APP_CLI_OPTIONS_HPP

#include "core/arcade_constants.hpp"

#include <cstdint>
#include <filesystem>
#include <iosfwd>
#include <string>

namespace mappy {

struct CliOptions {
    bool show_help = false;
    bool headless = false;
    uint64_t headless_frames = 0;
    bool trace_av = false;
    int window_scale = 3;
    int fps_cap = 0;                     // 0 = VSync (unless no_vsync), >0 = explicit cap
    bool no_vsync = false;               // disable VSync (with fps_cap == 0 -> unlimited FPS)
    int start_frame = kMasterStartFrame; // master `idle` frame to start at in windowed mode
    std::string start_scene;             // optional scene name to start directly at (e.g. "top5")
    std::filesystem::path input_path;
    std::filesystem::path assets_dir;
};

std::filesystem::path default_assets_dir(const char* argv0);
bool parse_cli_options(int argc, char** argv, CliOptions& opt, std::string& error);
void print_cli_usage(std::ostream& out, const char* argv0);

}  // namespace mappy

#endif  // MAPPY_REIMPL_APP_CLI_OPTIONS_HPP
