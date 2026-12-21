#include "platform/joystick_config.hpp"
#include "platform/joystick_input.hpp"
#include "tui/setup_app.hpp"
#include "tui/terminal.hpp"

#include <SDL.h>

#include <filesystem>
#include <iostream>
#include <string>

namespace {

void print_usage(std::ostream& out, const char* argv0) {
    const char* prog = (argv0 != nullptr && argv0[0] != '\0') ? argv0 : "control-setup";
    out << "Usage: " << prog << " [options]\n\n"
        << "Standalone terminal (TUI) keyboard and joystick setup tool for Mappy (reimpl).\n\n"
        << "Options:\n"
        << "  -h, --help                   Show this help message and exit\n"
        << "  --joystick-config <path>     Path to shared keyboard/joystick INI config file\n"
        << "                               (default: $XDG_CONFIG_HOME/mappy/joystick.ini)\n"
        << "  --list-devices               List joysticks detected by SDL2 and exit\n"
        << "  --show-config                Print resolved control config and exit\n"
        << "  --dump-screen                Render one plain-text TUI screen and exit\n\n"
        << "Interactive keys:\n"
        << "  Up/Down (k/j)      Select action or Deadzone row\n"
        << "  Left/Right (h/l)   Switch binding column, adjust Deadzone, or toggle Rumble\n"
        << "  Tab                Switch between Keyboard and Joystick pages\n"
        << "  Enter              Capture a keyboard key or joystick input (or toggle Rumble row)\n"
        << "  Delete/Backspace   Clear selected binding\n"
        << "  W                  Run Quick Setup Wizard for the 4 core joystick controls\n"
        << "  P                  Load the current page's preset/default bindings\n"
        << "  Ctrl+X             Cancel keyboard capture\n"
        << "  T                  Test controller rumble (Low 56% / High 70%, 115 ms)\n"
        << "  [ / ]              Cycle connected joysticks\n"
        << "  S                  Save configuration atomically\n"
        << "  Q / Esc            Quit (prompts if unsaved changes exist)\n";
}

struct CliArgs {
    bool show_help = false;
    bool list_devices = false;
    bool show_config = false;
    bool dump_screen = false;
    std::filesystem::path config_override;
};

bool parse_args(int argc, char** argv, CliArgs& args, std::string& error) {
    for (int i = 1; i < argc; ++i) {
        const std::string arg = argv[i];
        if (arg == "-h" || arg == "--help") {
            args.show_help = true;
            return true;
        } else if (arg == "--list-devices") {
            args.list_devices = true;
        } else if (arg == "--show-config") {
            args.show_config = true;
        } else if (arg == "--dump-screen") {
            args.dump_screen = true;
        } else if (arg == "--joystick-config") {
            if (i + 1 >= argc) {
                error = "missing value after --joystick-config";
                return false;
            }
            args.config_override = argv[++i];
        } else {
            error = "unknown argument: " + arg;
            return false;
        }
    }
    return true;
}

int run_list_devices() {
    mappy::JoystickManager mgr;
    mappy::JoystickConfig empty_cfg;
    std::string warn;
    if (!mgr.init(empty_cfg, warn)) {
        std::cerr << "control-setup: " << warn << "\n";
        return 2;
    }
    const auto snaps = mgr.capture_all_snapshots();
    if (snaps.empty()) {
        std::cout << "No joysticks detected.\n";
        return 0;
    }
    for (std::size_t i = 0; i < snaps.size(); ++i) {
        const auto& s = snaps[i];
        std::cout << "[" << i << "] " << s.name
                  << " guid=" << s.guid
                  << " game_controller=" << (s.is_game_controller ? "yes" : "no")
                  << " rumble=" << (s.has_rumble ? "yes" : "no")
                  << " axes=" << s.axes.size()
                  << " buttons=" << s.buttons.size()
                  << " hats=" << s.hats.size() << "\n";
    }
    return 0;
}

}  // namespace

int main(int argc, char** argv) {
    CliArgs args;
    std::string error;
    if (!parse_args(argc, argv, args, error)) {
        std::cerr << "control-setup: " << error << "\n"
                  << "Try '" << argv[0] << " --help' for usage.\n";
        return 2;
    }
    if (args.show_help) {
        print_usage(std::cout, argv[0]);
        return 0;
    }
    if (args.list_devices) {
        return run_list_devices();
    }

    const std::filesystem::path cfg_path = mappy::resolve_joystick_config_path(args.config_override);
    mappy::JoystickConfig cfg;
    bool file_existed = false;
    if (!mappy::load_joystick_config_file(cfg_path, cfg, file_existed, error)) {
        std::cerr << "control-setup: " << error << "\n";
        return 2;
    }

    if (args.show_config) {
        std::cout << "path = " << cfg_path.string() << "\n"
                  << "exists = " << (file_existed ? "yes" : "no") << "\n"
                  << mappy::serialize_joystick_config(cfg);
        return 0;
    }

    mappy::JoystickManager mgr;
    std::string joy_warn;
    if (!mgr.init(cfg, joy_warn)) {
        std::cerr << "control-setup: " << joy_warn << "\n";
        return 2;
    }

    mappy::SetupApp app(cfg_path, cfg, file_existed);
    app.set_device_state(mgr.device_count(),
                         mgr.active_device_index(),
                         mgr.capture_raw_snapshot(),
                         mgr.active_hints(),
                         mgr.build_default_profile_for_device(),
                         mgr.active_auto_dpad_left(),
                         mgr.active_auto_dpad_right());

    if (args.dump_screen) {
        std::cout << app.render(92, 32, false);
        return 0;
    }

    if (!mappy::TerminalSession::is_interactive_tty()) {
        std::cerr << "control-setup: interactive TUI requires a terminal (TTY).\n"
                  << "Use --help, --list-devices, --show-config, or --dump-screen in non-interactive shells.\n";
        return 2;
    }

    mappy::TerminalSession term;
    if (!term.enter(error)) {
        std::cerr << "control-setup: " << error << "\n";
        return 2;
    }

    bool need_redraw = true;
    std::string last_screen;
    while (!app.should_quit() && !term.terminate_requested()) {
        const mappy::TuiKeyEvent key = term.poll_key(16);
        if (key.kind != mappy::TuiKeyKind::None) {
            app.handle_key(key);
            need_redraw = true;
        }

        SDL_Event ev;
        bool device_changed = false;
        while (SDL_PollEvent(&ev)) {
            if (mgr.handle_sdl_event(ev)) {
                device_changed = true;
                need_redraw = true;
            }
        }

        int cycle_delta = 0;
        if (app.consume_device_cycle_delta(cycle_delta) && mgr.device_count() > 0) {
            const int n = mgr.device_count();
            int next_idx = (mgr.active_device_index() + cycle_delta) % n;
            if (next_idx < 0) next_idx += n;
            if (mgr.select_device_index(next_idx)) {
                device_changed = true;
                need_redraw = true;
            }
        }

        if (device_changed) {
            app.set_device_state(mgr.device_count(),
                                 mgr.active_device_index(),
                                 mgr.capture_raw_snapshot(),
                                 mgr.active_hints(),
                                 mgr.build_default_profile_for_device(),
                                 mgr.active_auto_dpad_left(),
                                 mgr.active_auto_dpad_right());
        } else {
            app.update_joystick(mgr.capture_raw_snapshot());
        }

        mappy::RumbleEvent test_ev = mappy::RumbleEvent::TrampolineBounce1;
        if (app.consume_test_rumble_request(test_ev)) {
            (void)mgr.trigger_rumble(test_ev, false);
            need_redraw = true;
        }

        mappy::JoystickConfig to_save;
        if (app.consume_save_request(to_save)) {
            std::string save_err;
            const bool saved = mappy::save_joystick_config_atomic(cfg_path, to_save, save_err);
            app.notify_save_result(saved, save_err);
            if (saved) {
                mgr.set_config(to_save);
            }
            need_redraw = true;
        }

        if (term.consume_resize_flag()) {
            need_redraw = true;
        }

        const mappy::TerminalSize sz = term.size();
        const std::string screen = app.render(sz.cols, sz.rows, true);
        if (need_redraw || screen != last_screen) {
            term.present(screen);
            last_screen = screen;
            need_redraw = false;
        }
    }

    mgr.stop_rumble();
    term.leave();
    return 0;
}
