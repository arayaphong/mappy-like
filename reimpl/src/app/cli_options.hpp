#ifndef MAPPY_REIMPL_APP_CLI_OPTIONS_HPP
#define MAPPY_REIMPL_APP_CLI_OPTIONS_HPP

#include <cstdint>
#include <filesystem>
#include <iosfwd>
#include <string>

namespace mappy {

struct CliOptions {
    bool show_help = false;
    bool headless = false;
    uint64_t headless_frames = 0;
    bool dump_frames = false;
    int window_scale = 3;
    int fps_cap = 0;                     // 0 = VSync (unless no_vsync), >0 = explicit cap
    bool no_vsync = false;               // disable VSync (with fps_cap == 0 -> unlimited FPS)
    bool no_joystick = false;            // disable joystick support in windowed mode
    std::string start_scene;             // optional scene name to start directly at (e.g. "top5")
    int start_round = 1;                 // starting round for playable mode (1..99)
    std::filesystem::path input_path;
    std::filesystem::path record_input_path;  // windowed play from initial attract start only
    std::filesystem::path cat_choices_path;
    std::filesystem::path state_trace_path;
    std::filesystem::path intent_trace_path;
    std::filesystem::path joystick_config_path;
    std::filesystem::path assets_dir;
};

std::filesystem::path default_assets_dir(const char* argv0);
bool parse_cli_options(int argc, char** argv, CliOptions& opt, std::string& error);
void print_cli_usage(std::ostream& out, const char* argv0);

}  // namespace mappy

#endif  // MAPPY_REIMPL_APP_CLI_OPTIONS_HPP
