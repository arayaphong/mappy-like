#include "desktop.hpp"
#include "frame_output.hpp"
#include "machine.hpp"

#include <algorithm>
#include <array>
#include <charconv>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <sstream>
#include <stdexcept>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

namespace {

using mappy::InputState;
using mappy::Machine;
using mappy::Video;
namespace fs = std::filesystem;

using mappy::screen_height;
using mappy::screen_pixel;
using mappy::screen_width;

struct Options {
    fs::path assets;
    fs::path screenshot;
    fs::path replay;
    unsigned headless_frames = 0;
    unsigned scale = 3;
    bool mute = false;
    bool trace_vblank_ram = false;
    bool trace_frame_state = false;
    bool trace_av = false;
    bool trace_io = false;
    bool replay_in_ticks = false;
};

void usage(std::ostream& out) {
    out << "Usage: mappy [--assets FILE] [--scale 1-4] [--mute]\n"
        << "       mappy --headless FRAMES [--snapshot FRAME.ppm] [--assets FILE]\n"
        << "             [--replay FILE | --replay-ticks FILE] [--trace-io]\n"
        << "             [--trace-vblank-ram | --trace-frame-state | --trace-av]\n"
        << "       --replay reads zero-based FRAME BUTTON press|release events.\n"
        << "       --replay-ticks reads TICK BUTTON press|release events from cold boot.\n"
        << "       --trace-io logs sampled 58XX controls to stderr.\n"
        << "       --trace-vblank-ram streams binary RAM records to stdout.\n"
        << "       --trace-frame-state streams shared RAM, framebuffer and PCM to stdout.\n"
        << "       --trace-av streams MPNF version 2 frames (raster, 192 kHz 15XX steps).\n"
        << "Controls: 5/6 insert coin, 1/2 start, left/right move, Space opens door.\n"
        << "          A/D/W for player two, F1 service credit, F2 service switch, F3 reset, Esc quit.\n";
}

unsigned positive_number(std::string_view text, unsigned limit) {
    unsigned result = 0;
    const auto [end, error] = std::from_chars(text.data(), text.data() + text.size(), result);
    if (error != std::errc{} || end != text.data() + text.size() || result == 0 || result > limit) {
        throw std::runtime_error("Invalid number: " + std::string(text));
    }
    return result;
}

Options parse_options(int argc, char** argv) {
    Options options;
    for (int i = 1; i < argc; ++i) {
        const std::string_view argument(argv[i]);
        const auto value = [&]() -> std::string_view {
            if (++i == argc) throw std::runtime_error("Missing value for " + std::string(argument));
            return argv[i];
        };
        if (argument == "--assets") {
            options.assets = value();
        } else if (argument == "--headless") {
            options.headless_frames = positive_number(value(), 1'000'000);
        } else if (argument == "--snapshot") {
            options.screenshot = value();
        } else if (argument == "--replay" || argument == "--replay-ticks") {
            const bool in_ticks = argument == "--replay-ticks";
            if (!options.replay.empty() && options.replay_in_ticks != in_ticks) {
                throw std::runtime_error("Choose either --replay or --replay-ticks");
            }
            const auto path = value();
            if (path.empty()) throw std::runtime_error("Empty path for " + std::string(argument));
            options.replay = path;
            options.replay_in_ticks = in_ticks;
        } else if (argument == "--trace-vblank-ram") {
            options.trace_vblank_ram = true;
        } else if (argument == "--trace-frame-state") {
            options.trace_frame_state = true;
        } else if (argument == "--trace-av") {
            options.trace_av = true;
        } else if (argument == "--trace-io") {
            options.trace_io = true;
        } else if (argument == "--scale") {
            options.scale = positive_number(value(), 4);
        } else if (argument == "--mute") {
            options.mute = true;
        } else if (argument == "--help" || argument == "-h") {
            usage(std::cout);
            std::exit(0);
        } else {
            throw std::runtime_error("Unknown option: " + std::string(argument));
        }
    }
    if (!options.screenshot.empty() && !options.headless_frames) {
        throw std::runtime_error("--snapshot requires --headless FRAMES");
    }
    if (options.trace_vblank_ram && !options.headless_frames) {
        throw std::runtime_error("--trace-vblank-ram requires --headless FRAMES");
    }
    if (options.trace_frame_state && !options.headless_frames) {
        throw std::runtime_error("--trace-frame-state requires --headless FRAMES");
    }
    if (options.trace_av && !options.headless_frames) {
        throw std::runtime_error("--trace-av requires --headless FRAMES");
    }
    if (options.trace_frame_state + options.trace_vblank_ram + options.trace_av > 1) {
        throw std::runtime_error("Choose one binary trace for stdout");
    }
    if (!options.replay.empty() && !options.headless_frames) {
        throw std::runtime_error(options.replay_in_ticks ? "--replay-ticks requires --headless FRAMES"
                                                         : "--replay requires --headless FRAMES");
    }
    if (options.trace_io && !options.headless_frames) {
        throw std::runtime_error("--trace-io requires --headless FRAMES");
    }
    if (options.assets.empty()) {
        options.assets = fs::read_symlink("/proc/self/exe").parent_path() / "mappy.assets";
    }
    return options;
}

std::vector<Machine::InputChange> load_replay(const fs::path& path, unsigned frames, bool in_ticks) {
    if (path.empty()) return {};
    std::ifstream file(path);
    if (!file) throw std::runtime_error("Could not open replay: " + path.string());

    constexpr std::array<std::pair<std::string_view, bool InputState::*>, 12> buttons{{
        {"left", &InputState::left}, {"right", &InputState::right}, {"action", &InputState::action},
        {"start1", &InputState::start1}, {"start2", &InputState::start2},
        {"coin1", &InputState::coin1}, {"coin2", &InputState::coin2},
        {"service", &InputState::service}, {"service_mode", &InputState::service_mode},
        {"p2_left", &InputState::p2_left}, {"p2_right", &InputState::p2_right},
        {"p2_action", &InputState::p2_action},
    }};

    const auto end_tick = std::uint64_t{frames} * Machine::clocks_per_frame;
    const auto unit = in_ticks ? "TICK" : "FRAME";
    std::vector<Machine::InputChange> events;
    InputState state;
    std::size_t line_number = 0;
    for (std::string line; std::getline(file, line);) {
        ++line_number;
        std::istringstream fields(line.substr(0, line.find('#')));
        std::string position_text, name, action, extra;
        if (!(fields >> position_text)) continue;
        const auto invalid = [&](std::string_view message) {
            return std::runtime_error(path.string() + ":" + std::to_string(line_number) + ": " +
                                      std::string(message));
        };
        if (!(fields >> name >> action) || (fields >> extra) ||
            (action != "press" && action != "release")) {
            throw invalid(std::string("Expected ") + unit + " BUTTON press|release");
        }
        std::uint64_t position = 0;
        const auto end = position_text.data() + position_text.size();
        const auto [parsed, error] = std::from_chars(position_text.data(), end, position);
        if (error != std::errc{} || parsed != end || position >= (in_ticks ? end_tick : frames)) {
            throw invalid(std::string(unit) + " must be a zero-based index within the headless run");
        }
        const auto tick = in_ticks ? position : position * Machine::clocks_per_frame;
        if (!events.empty() && tick < events.back().tick) {
            throw invalid(std::string("Replay events must be ordered by ") + unit);
        }
        const auto button = std::find_if(buttons.begin(), buttons.end(),
                                         [&](const auto& entry) { return entry.first == name; });
        if (button == buttons.end()) throw invalid("Unknown replay button: " + name);
        state.*(button->second) = action == "press";
        events.push_back({tick, state});
    }
    if (file.bad()) throw std::runtime_error("Could not read replay: " + path.string());
    return events;
}

void snapshot(const fs::path& path, const Video::Frame& frame) {
    std::ofstream output(path, std::ios::binary);
    output << "P6\n" << screen_width << ' ' << screen_height << "\n255\n";
    for (int y = 0; y < screen_height; ++y) {
        for (int x = 0; x < screen_width; ++x) {
            const auto pixel = screen_pixel(frame, x, y);
            const char rgb[]{static_cast<char>(pixel >> 16), static_cast<char>(pixel >> 8), static_cast<char>(pixel)};
            output.write(rgb, sizeof(rgb));
        }
    }
    if (!output) throw std::runtime_error("Could not write snapshot: " + path.string());
}

void write_trace(std::span<const std::byte> bytes) {
    std::cout.write(reinterpret_cast<const char*>(bytes.data()), bytes.size());
    if (!std::cout) throw std::runtime_error("Could not write binary trace");
}

void write_vblank_ram(std::uint64_t tick, const mappy::Board& board) {
    // Each record contains a little-endian tick followed by Video RAM and Work RAM.
    std::array<std::uint8_t, 8> tick_bytes{};
    for (auto& byte : tick_bytes) {
        byte = static_cast<std::uint8_t>(tick);
        tick >>= 8;
    }
    write_trace(std::as_bytes(std::span(tick_bytes)));
    write_trace(std::as_bytes(board.video_ram()));
    write_trace(std::as_bytes(board.work_ram()));
}

void write_shared_ram(std::uint64_t, const mappy::Board& board) {
    write_trace(std::as_bytes(board.shared_ram()));
}

void write_io_sample(std::uint64_t tick, const mappy::NamcoIo::ControlSample& sample) {
    std::cerr << "58XX " << tick << ' ' << static_cast<unsigned>(sample.mode);
    for (const auto port : sample.ports) std::cerr << ' ' << port;
    std::cerr << '\n';
    if (!std::cerr) throw std::runtime_error("Could not write 58XX input trace");
}

} // namespace

int main(int argc, char** argv) {
    try {
        const auto options = parse_options(argc, argv);
        const auto assets = mappy::Assets::load(options.assets);
        Machine::VBlankObserver observe_vblank;
        if (options.trace_vblank_ram) observe_vblank = write_vblank_ram;
        if (options.trace_frame_state) observe_vblank = write_shared_ram;
        std::uint64_t vblank_tick = 0;
        if (options.trace_av) observe_vblank = [&](std::uint64_t tick, const mappy::Board&) { vblank_tick = tick; };
        const bool binary_trace = static_cast<bool>(observe_vblank);
        mappy::native::TraceWriter av_writer(std::cout);
        mappy::native::PcmAligner aligner(Machine::power_on_lead);
        Machine machine(assets, observe_vblank,
                        options.trace_io ? write_io_sample : nullptr);
        InputState input;
        if (options.headless_frames) {
            const auto events = load_replay(options.replay, options.headless_frames,
                                            options.replay_in_ticks);
            std::size_t next = 0;
            std::uint64_t end_tick = 0;
            for (unsigned frame = 0; frame < options.headless_frames; ++frame) {
                end_tick += Machine::clocks_per_frame;
                const auto first = next;
                while (next < events.size() && events[next].tick < end_tick) ++next;
                const auto changes = std::span(events).subspan(first, next - first);
                machine.advance_frame(input, changes);
                if (!changes.empty()) input = changes.back().state;
                if (options.trace_frame_state) {
                    write_trace(std::as_bytes(std::span(machine.frame())));
                    write_trace(std::as_bytes(machine.audio()));
                }
                if (options.trace_av) {
                    av_writer.present({frame, vblank_tick + Machine::power_on_lead,
                                       mappy::native::audio_tick(frame), machine.frame(),
                                       aligner.push(machine.audio_steps())});
                }
            }
            if (!options.screenshot.empty()) snapshot(options.screenshot, machine.frame());
            if (binary_trace && !std::cout.flush()) {
                throw std::runtime_error("Could not finish binary trace");
            }
            auto& status = binary_trace ? std::cerr : std::cout;
            status << "Completed " << options.headless_frames << " frames.\n";
            return 0;
        }
        mappy::run_desktop(machine, {"Mappy", "Mappy", "Game audio",
                                    static_cast<int>(options.scale), options.mute});
    } catch (const std::exception& error) {
        std::cerr << "Mappy: " << error.what() << '\n';
        return 1;
    }
}
