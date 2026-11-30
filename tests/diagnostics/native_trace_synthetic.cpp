// Writes known frames through the Native TraceWriter so the comparator's
// Native reader can be checked before the Native game exists. The command line
// matches the Native game's headless trace mode; fault options alter one frame.

#include "native/frame_output.hpp"

#include <array>
#include <charconv>
#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <numeric>
#include <optional>
#include <stdexcept>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

namespace native = mappy::native;

namespace {

// The checker computes the same values: rows from y, columns from x, the frame
// in the blue channel, and a 120 Hz triangle tone continuous across frames.
std::uint32_t pixel(int x, int y, std::uint64_t frame) {
    return 0xFF00'0000u | static_cast<std::uint32_t>(y) << 16 |
           static_cast<std::uint32_t>(x & 0xFF) << 8 |
           static_cast<std::uint32_t>((frame & 0x7F) << 1 | (x >> 8 & 1));
}

std::int16_t tone(std::uint64_t sample) {
    const auto phase = static_cast<int>(sample % 400);
    return static_cast<std::int16_t>(200 * std::abs(phase - 200) - 20'000);
}

std::vector<std::uint64_t> numbers(std::string_view text, std::size_t count) {
    std::vector<std::uint64_t> values;
    while (values.size() < count) {
        const auto end = text.find(':');
        const auto part = text.substr(0, end);
        std::uint64_t value = 0;
        const auto [rest, error] = std::from_chars(part.data(), part.data() + part.size(), value);
        if (error != std::errc{} || rest != part.data() + part.size()) break;
        values.push_back(value);
        if (end == std::string_view::npos) break;
        text.remove_prefix(end + 1);
    }
    if (values.size() != count || text.find(':') != std::string_view::npos) {
        throw std::invalid_argument("Expected " + std::to_string(count) + " numbers separated by ':'");
    }
    return values;
}

struct Options {
    std::uint64_t frames = 0;
    bool trace = false;
    std::optional<std::uint64_t> swap;                       // emit F + 1 before F
    std::optional<std::pair<std::uint64_t, std::uint64_t>> raster_tick;  // frame, offset
    std::optional<std::pair<std::uint64_t, std::uint64_t>> audio_tick;
    std::optional<std::vector<std::uint64_t>> flip_pixel;    // frame, x, y
    std::optional<std::vector<std::uint64_t>> bump_sample;   // frame, j
};

Options parse(int argc, char** argv) {
    Options options;
    for (int i = 1; i < argc; ++i) {
        const std::string_view argument = argv[i];
        const auto value = [&]() -> std::string_view {
            if (++i == argc) throw std::invalid_argument("Missing value for " + std::string(argument));
            return argv[i];
        };
        if (argument == "--assets") {
            value();  // Accepted for command-line compatibility; no assets are needed.
        } else if (argument == "--headless") {
            options.frames = numbers(value(), 1)[0];
        } else if (argument == "--trace-av") {
            options.trace = true;
        } else if (argument == "--swap-frames") {
            options.swap = numbers(value(), 1)[0];
        } else if (argument == "--raster-tick-offset" || argument == "--audio-tick-offset") {
            const auto v = numbers(value(), 2);
            (argument == "--raster-tick-offset" ? options.raster_tick : options.audio_tick) =
                std::pair{v[0], v[1]};
        } else if (argument == "--flip-pixel") {
            options.flip_pixel = numbers(value(), 3);
        } else if (argument == "--bump-sample") {
            options.bump_sample = numbers(value(), 2);
        } else {
            throw std::invalid_argument("Unknown option: " + std::string(argument));
        }
    }
    if (!options.frames || !options.trace) {
        throw std::invalid_argument("Usage: native-trace-synthetic [--assets FILE] --headless N "
                                    "--trace-av [fault options]");
    }
    return options;
}

} // namespace

int main(int argc, char** argv) {
    try {
        const auto options = parse(argc, argv);
        std::ios::sync_with_stdio(false);
        native::TraceWriter writer(std::cout);
        std::vector<std::uint64_t> order(options.frames);
        std::iota(order.begin(), order.end(), 0);
        if (options.swap && *options.swap + 1 < options.frames) {
            std::swap(order[*options.swap], order[*options.swap + 1]);
        }

        std::array<std::uint32_t, native::raster_pixels> raster{};
        std::array<std::int16_t, native::samples_per_frame> pcm{};
        for (const auto frame : order) {
            for (int y = 0; y < native::raster_height; ++y) {
                for (int x = 0; x < native::raster_width; ++x) {
                    raster[y * native::raster_width + x] = pixel(x, y, frame);
                }
            }
            for (int j = 0; j < native::samples_per_frame; ++j) {
                pcm[j] = tone(frame * native::samples_per_frame + j);
            }
            native::FrameOutput output{frame, native::vblank_tick(frame), native::audio_tick(frame),
                                       raster, pcm};
            if (options.raster_tick && options.raster_tick->first == frame) {
                output.raster_tick += options.raster_tick->second;
            }
            if (options.audio_tick && options.audio_tick->first == frame) {
                output.audio_tick += options.audio_tick->second;
            }
            if (const auto& f = options.flip_pixel; f && (*f)[0] == frame) {
                raster[(*f)[2] * native::raster_width + (*f)[1]] ^= 1;
            }
            if (const auto& b = options.bump_sample; b && (*b)[0] == frame) {
                ++pcm[(*b)[1]];
            }
            writer.present(output);
        }
        writer.finish();
        std::cerr << "Completed " << options.frames << " frames.\n";
        return 0;
    } catch (const std::exception& error) {
        std::cerr << "native-trace-synthetic: " << error.what() << '\n';
        return 1;
    }
}
