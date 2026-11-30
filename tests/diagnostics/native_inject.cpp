// Native with faults injected while it runs, for testing the A/V comparator.
//
// Without fault options it produces the same frames as `mappy --headless N`.
// --trace-frame-state writes the frame-state trace (shared RAM, raster, PCM in host
// byte order, 48 kHz PCM); --trace-av writes MPNF version 2 through
// native::TraceWriter on the MAME master's timeline, with the 192 kHz 15XX steps,
// standing in for the Native game until it exists. --set-sample and
// --delay-audio act on whichever PCM the chosen trace carries. Faults act at three levels:
//   board:  bus writes at a tick and coin presses, so effects run through the game
//   output: changes to one frame's shared RAM, raster or PCM before it is written
//   stream: cut, repeated or swapped records, wrong ticks, failing exit

#include "native/machine.hpp"
#include "native/frame_output.hpp"
#include "shared/assets.hpp"

#include <algorithm>
#include <array>
#include <charconv>
#include <csignal>
#include <cstdint>
#include <cstring>
#include <filesystem>
#include <iostream>
#include <optional>
#include <span>
#include <sstream>
#include <stdexcept>
#include <string>
#include <string_view>
#include <vector>

namespace {

using mappy::Machine;
namespace native = mappy::native;

static_assert(mappy::Video::width == native::raster_width &&
              mappy::Video::height == native::raster_height &&
              Machine::steps_per_frame == native::samples_per_frame);

std::vector<std::uint64_t> numbers(std::string_view text, std::size_t count, int base = 10) {
    std::vector<std::uint64_t> values;
    for (std::size_t i = 0; i < count; ++i) {
        const auto end = text.find(':');
        if ((end == std::string_view::npos) != (i + 1 == count)) break;
        auto part = text.substr(0, end);
        const int part_base = base == 16 && i >= 2 ? 16 : 10;  // only address and value are hex
        if (part_base == 16 && part.starts_with("0x")) part.remove_prefix(2);
        std::uint64_t value = 0;
        const auto [rest, error] =
            std::from_chars(part.data(), part.data() + part.size(), value, part_base);
        if (error != std::errc{} || rest != part.data() + part.size() || part.empty()) break;
        values.push_back(value);
        if (end != std::string_view::npos) text.remove_prefix(end + 1);
    }
    if (values.size() != count) {
        throw std::invalid_argument("Expected " + std::to_string(count) +
                                    " numbers separated by ':' in " + std::string(text));
    }
    return values;
}

struct Options {
    std::filesystem::path assets = "build/mappy.assets";
    std::uint64_t frames = 0;
    bool frame_state_trace = false;
    bool native_trace = false;
    std::vector<Machine::BusWrite> writes;
    std::vector<std::array<std::uint64_t, 2>> coins;          // first frame, frame count
    std::optional<std::array<std::uint64_t, 2>> flip_ram;      // frame, byte (frame-state trace)
    std::optional<std::array<std::uint64_t, 3>> flip_pixel;    // frame, x, y
    std::optional<std::array<std::uint64_t, 3>> set_sample;    // frame, j, value
    bool delay_audio = false;
    std::optional<std::array<std::uint64_t, 2>> cut;           // frame, bytes kept
    bool extra_frame = false;
    std::optional<std::uint64_t> swap;                         // emit F + 1 before F
    std::optional<std::array<std::uint64_t, 2>> raster_tick;   // frame, offset
    std::optional<std::array<std::uint64_t, 2>> audio_tick;
    int exit_status = 0;
    int signal = 0;
};

template <std::size_t N>
std::array<std::uint64_t, N> take(std::string_view text) {
    const auto values = numbers(text, N);
    std::array<std::uint64_t, N> result{};
    std::copy(values.begin(), values.end(), result.begin());
    return result;
}

void usage(std::ostream& out) {
    out << "Usage: native-inject --assets FILE --headless N (--trace-frame-state | --trace-av)\n"
        << "  board:  --write TICK:main|sound:ADDRESS:VALUE (hex address and value)\n"
        << "          --coin FRAME:COUNT\n"
        << "  output: --flip-ram FRAME:BYTE  --flip-pixel FRAME:X:Y\n"
        << "          --set-sample FRAME:J:VALUE  --delay-audio\n"
        << "  stream: --cut FRAME:BYTES  --extra-frame  --swap-frames FRAME\n"
        << "          --raster-tick-offset FRAME:TICKS  --audio-tick-offset FRAME:TICKS\n"
        << "  exit:   --exit STATUS  --signal SEGV|ABRT\n";
}

Options parse(int argc, char** argv) {
    Options options;
    for (int i = 1; i < argc; ++i) {
        const std::string_view argument = argv[i];
        const auto value = [&]() -> std::string_view {
            if (++i == argc) throw std::invalid_argument("Missing value for " + std::string(argument));
            return argv[i];
        };
        if (argument == "--assets") {
            options.assets = value();
        } else if (argument == "--headless") {
            options.frames = numbers(value(), 1)[0];
        } else if (argument == "--trace-frame-state") {
            options.frame_state_trace = true;
        } else if (argument == "--trace-av") {
            options.native_trace = true;
        } else if (argument == "--write") {
            std::string text(value());
            const auto first = text.find(':'), second = text.find(':', first + 1);
            if (first == std::string::npos || second == std::string::npos) {
                throw std::invalid_argument("Expected TICK:BUS:ADDRESS:VALUE");
            }
            const auto bus_name = text.substr(first + 1, second - first - 1);
            if (bus_name != "main" && bus_name != "sound") {
                throw std::invalid_argument("Bus must be main or sound");
            }
            text.replace(first + 1, bus_name.size(), "0");
            const auto v = numbers(text, 4, 16);
            if (v[2] > 0xffff || v[3] > 0xff) throw std::invalid_argument("Address or value too large");
            options.writes.push_back({v[0], bus_name == "main" ? mappy::Board::Bus::main
                                                               : mappy::Board::Bus::sound,
                                      static_cast<std::uint16_t>(v[2]),
                                      static_cast<std::uint8_t>(v[3])});
        } else if (argument == "--coin") {
            options.coins.push_back(take<2>(value()));
        } else if (argument == "--flip-ram") {
            options.flip_ram = take<2>(value());
            if ((*options.flip_ram)[1] >= 1024) throw std::invalid_argument("Shared RAM has 1024 bytes");
        } else if (argument == "--flip-pixel") {
            options.flip_pixel = take<3>(value());
        } else if (argument == "--set-sample") {
            const auto text = std::string(value());
            const auto last = text.rfind(':');
            const auto head = take<2>(text.substr(0, last));
            const auto sample = std::stol(text.substr(last + 1));
            options.set_sample = {head[0], head[1], static_cast<std::uint64_t>(sample & 0xffff)};
        } else if (argument == "--delay-audio") {
            options.delay_audio = true;
        } else if (argument == "--cut") {
            options.cut = take<2>(value());
        } else if (argument == "--extra-frame") {
            options.extra_frame = true;
        } else if (argument == "--swap-frames") {
            options.swap = numbers(value(), 1)[0];
        } else if (argument == "--raster-tick-offset") {
            options.raster_tick = take<2>(value());
        } else if (argument == "--audio-tick-offset") {
            options.audio_tick = take<2>(value());
        } else if (argument == "--exit") {
            options.exit_status = static_cast<int>(numbers(value(), 1)[0]);
        } else if (argument == "--signal") {
            const auto name = value();
            if (name == "SEGV") options.signal = SIGSEGV;
            else if (name == "ABRT") options.signal = SIGABRT;
            else throw std::invalid_argument("Signal must be SEGV or ABRT");
        } else if (argument == "--help") {
            usage(std::cout);
            std::exit(0);
        } else {
            throw std::invalid_argument("Unknown option: " + std::string(argument));
        }
    }
    if (!options.frames || options.frame_state_trace == options.native_trace) {
        usage(std::cerr);
        throw std::invalid_argument("Choose --headless N and exactly one trace format");
    }
    return options;
}

class Output {
public:
    explicit Output(const Options& options) : options_(options) {}

    // Writes one encoded record, applying the stream faults.
    void record(std::uint64_t frame, const std::string& bytes) {
        if (options_.swap && frame == *options_.swap) {
            held_ = bytes;
            return;
        }
        emit(frame, bytes);
        if (options_.swap && frame == *options_.swap + 1) emit(frame - 1, held_);
    }

    void finish(const std::string& last) {
        if (stopped_) return;
        if (options_.swap && *options_.swap + 1 == options_.frames) emit(*options_.swap, held_);
        if (options_.extra_frame) write(last);
        if (!std::cout.flush()) throw std::runtime_error("Could not finish trace");
    }

    bool stopped() const { return stopped_; }

private:
    void emit(std::uint64_t frame, const std::string& bytes) {
        if (stopped_) return;
        if (options_.cut && (*options_.cut)[0] == frame) {
            write(bytes.substr(0, std::min<std::size_t>((*options_.cut)[1], bytes.size())));
            std::cout.flush();
            stopped_ = true;
            return;
        }
        write(bytes);
    }

    static void write(const std::string& bytes) {
        std::cout.write(bytes.data(), static_cast<std::streamsize>(bytes.size()));
        if (!std::cout) throw std::runtime_error("Could not write trace");
    }

    const Options& options_;
    std::string held_;
    bool stopped_ = false;
};

template <typename T>
void append(std::string& out, const T& values) {
    out.append(reinterpret_cast<const char*>(std::data(values)), std::size(values) * sizeof(values[0]));
}

} // namespace

int main(int argc, char** argv) {
    try {
        const auto options = parse(argc, argv);
        std::ios::sync_with_stdio(false);
        const auto assets = mappy::Assets::load(options.assets);

        std::array<std::uint8_t, 1024> shared_ram{};
        std::uint64_t vblank_tick = 0;
        Machine machine(assets, [&](std::uint64_t tick, const mappy::Board& board) {
            const auto ram = board.shared_ram();
            std::copy(ram.begin(), ram.end(), shared_ram.begin());
            vblank_tick = tick;
        });
        machine.schedule_writes(options.writes);

        Output output(options);
        mappy::Video::Frame raster{};
        std::array<std::int16_t, Machine::samples_per_frame> frame_state_pcm{};
        std::array<std::int16_t, native::samples_per_frame> av_pcm{};
        const std::span<std::int16_t> pcm = options.frame_state_trace
                                                ? std::span<std::int16_t>(frame_state_pcm)
                                                : std::span<std::int16_t>(av_pcm);
        native::PcmAligner aligner(Machine::power_on_lead);
        std::int16_t carried = 0;
        std::string bytes;
        std::ostringstream encoded;
        native::TraceWriter writer(encoded);

        for (std::uint64_t frame = 0; frame < options.frames && !output.stopped(); ++frame) {
            mappy::InputState input;
            for (const auto& [first, count] : options.coins) {
                input.coin1 = input.coin1 || (frame >= first && frame < first + count);
            }
            machine.advance_frame(input);
            raster = machine.frame();
            if (options.frame_state_trace) {
                std::ranges::copy(machine.audio(), frame_state_pcm.begin());
            } else {
                std::ranges::copy(aligner.push(machine.audio_steps()), av_pcm.begin());
            }

            if (const auto& f = options.flip_pixel; f && (*f)[0] == frame) {
                raster[(*f)[2] * native::raster_width + (*f)[1]] ^= 1;
            }
            if (const auto& s = options.set_sample; s && (*s)[0] == frame) {
                if ((*s)[1] >= pcm.size()) throw std::invalid_argument("Sample index out of range");
                pcm[(*s)[1]] = static_cast<std::int16_t>(static_cast<std::uint16_t>((*s)[2]));
            }
            if (options.delay_audio) {
                const auto last = pcm.back();
                std::move_backward(pcm.begin(), pcm.end() - 1, pcm.end());
                pcm.front() = carried;
                carried = last;
            }

            bytes.clear();
            if (options.frame_state_trace) {
                if (const auto& r = options.flip_ram; r && (*r)[0] == frame) shared_ram[(*r)[1]] ^= 0xff;
                append(bytes, shared_ram);
                append(bytes, raster);
                append(bytes, frame_state_pcm);
            } else {
                native::FrameOutput out{frame, vblank_tick + Machine::power_on_lead,
                                        native::audio_tick(frame), raster, av_pcm};
                if (const auto& r = options.raster_tick; r && (*r)[0] == frame) out.raster_tick += (*r)[1];
                if (const auto& a = options.audio_tick; a && (*a)[0] == frame) out.audio_tick += (*a)[1];
                encoded.str({});
                writer.present(out);
                bytes = std::move(encoded).str();
            }
            output.record(frame, bytes);
        }
        output.finish(bytes);
        if (!output.stopped()) std::cerr << "Completed " << options.frames << " frames.\n";
        if (options.signal) std::raise(options.signal);
        return options.exit_status;
    } catch (const std::exception& error) {
        std::cerr << "native-inject: " << error.what() << '\n';
        return 1;
    }
}
