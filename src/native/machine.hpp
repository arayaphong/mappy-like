#pragma once

#include "board.hpp"
#include "processor.hpp"

#include <array>
#include <cstdint>
#include <functional>
#include <limits>
#include <span>
#include <vector>

namespace mappy {

class Machine {
public:
    struct InputChange {
        std::uint64_t tick;
        InputState state;
    };
    // A bus write performed at a given tick, before other events at that tick.
    struct BusWrite {
        std::uint64_t tick;
        Board::Bus bus;
        std::uint16_t address;
        std::uint8_t value;
    };
    struct Programs {
        std::span<const std::uint8_t> main;
        std::span<const std::uint8_t> sound;
    };

    using VBlankObserver = std::function<void(std::uint64_t tick, const Board&)>;
    using IoObserver = std::function<void(std::uint64_t tick, const NamcoIo::ControlSample&)>;

    static constexpr unsigned clock = 1'536'000;
    static constexpr unsigned clocks_per_line = 96;
    static constexpr unsigned clocks_per_frame = clocks_per_line * 264;
    static constexpr unsigned sample_rate = 48'000;
    static constexpr unsigned samples_per_frame = sample_rate * clocks_per_frame / clock;
    static constexpr unsigned vblank_start = 224 * clocks_per_line;
    // Power-on is at line 0, this many ticks after the start of the previous VBlank
    // on the MAME master's timeline (native/frame_output.hpp).
    static constexpr unsigned power_on_lead = clocks_per_frame - vblank_start;  // 3,840
    static constexpr unsigned steps_per_sample = 4;  // 15XX internal steps at 192 kHz
    static constexpr unsigned steps_per_frame = samples_per_frame * steps_per_sample;
    static constexpr auto frame_nanoseconds = 16'500'000;

    explicit Machine(const Assets& assets, VBlankObserver observe_vblank = {},
                     IoObserver observe_io = {});
    // Nonempty program spans cover the complete ROM windows and outlive this machine.
    Machine(const Assets& assets, Programs programs, const Processor::Factory& main,
            const Processor::Factory& sound, VBlankObserver observe_vblank = {},
            IoObserver observe_io = {});
    Machine(const Machine&) = delete;
    Machine& operator=(const Machine&) = delete;
    void reset();
    void advance_frame(InputState input, std::span<const InputChange> changes = {});
    // Test hook: injects writes into the running board; replaces earlier writes.
    void schedule_writes(std::vector<BusWrite> writes);
    std::uint64_t time() const { return time_; }
    const Video::Frame& frame() const { return *frame_; }
    std::span<const std::int16_t> audio() const { return samples_; }
    // The frame's 15XX steps; step i of sample k is at tick 32 k + 8 i of the frame.
    std::span<const std::int16_t, steps_per_frame> audio_steps() const { return steps_; }

private:
    static std::uint8_t read_main(void* machine, std::uint16_t address);
    static std::uint8_t read_sound(void* machine, std::uint16_t address);
    static void write_main(void* machine, std::uint16_t address, std::uint8_t data);
    static void write_sound(void* machine, std::uint16_t address, std::uint8_t data);

    void write_board(Board::Bus bus, std::uint16_t address, std::uint8_t data);
    void reset_board();
    void vblank();
    void run_until(std::uint64_t end, const InputState& input);

    Board board_;
    Programs programs_;
    std::unique_ptr<Processor> main_cpu_;
    std::unique_ptr<Processor> sound_cpu_;
    VBlankObserver observe_vblank_;
    IoObserver observe_io_;
    std::array<std::int16_t, samples_per_frame> samples_{};
    std::array<std::int16_t, steps_per_frame> steps_{};
    const Video::Frame* frame_ = nullptr;
    unsigned sample_index_ = 0;
    std::uint64_t time_ = 0;
    std::uint64_t main_time_ = 0;
    std::uint64_t sound_time_ = 0;
    std::uint64_t io_time_ = 0;
    std::uint64_t sample_time_ = 0;
    std::uint64_t vblank_time_ = 0;
    std::vector<BusWrite> writes_;
    std::size_t next_write_ = 0;
    std::uint64_t write_time_ = std::numeric_limits<std::uint64_t>::max();
};

} // namespace mappy
